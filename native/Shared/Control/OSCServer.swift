import Foundation
import Network

/// Minimal OSC 1.0 receiver over UDP (standalone app).
///
/// Addresses:
///   /vj/xf f                 crossfader 0…1
///   /vj/master f             master opacity 0…1
///   /vj/bpm f                tempo in BPM
///   /vj/tap                  tap tempo
///   /vj/scene/<n>            trigger scene n (1-based)
///   /vj/clip/<layer>/<n>     trigger a clip (1-based)
///   /vj/layer/<n>/opacity f  layer opacity
///   /vj/path/<control path> f  any MIDI-learnable path, e.g. /vj/path/L1.fx0.Amount
public final class OSCServer {
    public struct Message { public let address: String; public let args: [Float] }

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "vectavj.osc")
    private let handler: (Message) -> Void

    public init(handler: @escaping (Message) -> Void) { self.handler = handler }

    public func start(port: UInt16) {
        stop()
        guard let p = NWEndpoint.Port(rawValue: port), let l = try? NWListener(using: .udp, on: p) else { return }
        l.newConnectionHandler = { [weak self] conn in
            conn.start(queue: self?.queue ?? .main)
            self?.receive(on: conn)
        }
        l.start(queue: queue)
        listener = l
    }

    public func stop() { listener?.cancel(); listener = nil }

    private func receive(on conn: NWConnection) {
        conn.receiveMessage { [weak self] data, _, _, error in
            if let d = data { for m in OSCServer.parse(d) { DispatchQueue.main.async { self?.handler(m) } } }
            if error == nil { self?.receive(on: conn) }
        }
    }

    /// Parses a message or bundle.
    public static func parse(_ d: Data) -> [Message] {
        let b = [UInt8](d)
        var i = 0
        func str() -> String? {
            guard let end = b[i...].firstIndex(of: 0) else { return nil }
            let s = String(decoding: b[i..<end], as: UTF8.self)
            i = (end + 4) & ~3
            return s
        }
        func u32(_ at: Int) -> UInt32 { (UInt32(b[at]) << 24) | (UInt32(b[at + 1]) << 16) | (UInt32(b[at + 2]) << 8) | UInt32(b[at + 3]) }
        guard let first = str() else { return [] }
        if first == "#bundle" {
            var out: [Message] = []
            i += 8 // time tag
            while i + 4 <= b.count {
                let size = Int(u32(i)); i += 4
                guard size > 0, i + size <= b.count else { break }
                out += parse(Data(b[i..<(i + size)]))
                i += size
            }
            return out
        }
        guard first.hasPrefix("/") else { return [] }
        var args: [Float] = []
        if i < b.count, let tags = str(), tags.hasPrefix(",") {
            for t in tags.dropFirst() {
                switch t {
                case "f": guard i + 4 <= b.count else { break }; args.append(Float(bitPattern: u32(i))); i += 4
                case "i": guard i + 4 <= b.count else { break }; args.append(Float(Int32(bitPattern: u32(i)))); i += 4
                case "T": args.append(1)
                case "F": args.append(0)
                case "s": _ = str()
                default: break
                }
            }
        }
        return [Message(address: first, args: args)]
    }
}

@MainActor
public extension VJStore {
    func handleOSC(_ m: OSCServer.Message) {
        let parts = m.address.split(separator: "/").map(String.init)
        guard parts.first == "vj" else { return }
        let v = m.args.first ?? 1
        switch parts.count {
        case 2:
            switch parts[1] {
            case "xf": comp.xf = min(max(v, 0), 1)
            case "master": comp.master.opacity = min(max(v, 0), 1)
            case "bpm": comp.bpm = min(max(v, 40), 220)
            case "tap": tapTempo()
            case "play": if v > 0.5 { seqPlay() } else { seqStop() }
            case "loop": comp.seq.loop = v > 0.5
            case "track": trackToggle()
            default: break
            }
        case 3 where parts[1] == "scene":
            if let n = Int(parts[2]) { sceneTapped(n - 1) }
        case 3 where parts[1] == "path":
            applyPath(parts[2], v)
        case 4 where parts[1] == "clip":
            if let l = Int(parts[2]), let c = Int(parts[3]) { trigger(l - 1, c - 1) }
        case 4 where parts[1] == "layer" && parts[3] == "opacity":
            if let l = Int(parts[2]), comp.layers.indices.contains(l - 1) { comp.layers[l - 1].opacity = min(max(v, 0), 1) }
        default: break
        }
    }
}
