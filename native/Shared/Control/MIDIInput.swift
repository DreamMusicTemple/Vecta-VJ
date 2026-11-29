import CoreMIDI
import Foundation

/// CoreMIDI input for the standalone app: listens to every source (USB, Bluetooth,
/// network sessions and virtual ports from other apps) and forwards channel messages
/// (CC / notes, for MIDI learn and mappings) and MIDI clock (for MIDI-clock tempo sync) to the store.
public final class MIDIInput {
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private let handler: (UInt8, UInt8, UInt8, Double) -> Void
    private let fastPath: ((UInt8, UInt8, UInt8) -> Bool)?

    /// `fastPath` runs on the CoreMIDI thread for every channel message before anything else: it plays the synth and
    /// drum machine straight from there (lock-free, no allocation) and returns true for a message it fully handled,
    /// which then never goes to the main thread. `handler` gets everything else, on the main thread, in order, with the
    /// time the message arrived at the device (seconds on the `systemUptime` clock) — MIDI clock measures tempo from
    /// those, not from when the main thread got round to it.
    public init(fastPath: ((UInt8, UInt8, UInt8) -> Bool)? = nil, handler: @escaping (UInt8, UInt8, UInt8, Double) -> Void) {
        self.handler = handler
        self.fastPath = fastPath
        let status = MIDIClientCreateWithBlock("Vektur VJ" as CFString, &client) { [weak self] _ in self?.connectAll() }
        guard status == noErr else { return }
        MIDIInputPortCreateWithProtocol(client, "Vektur VJ In" as CFString, ._1_0, &port) { [weak self] list, _ in
            self?.receive(list)
        }
        connectAll()
    }

    deinit {
        MIDIPortDispose(port)
        MIDIClientDispose(client)
    }

    private func connectAll() {
        for i in 0..<MIDIGetNumberOfSources() {
            MIDIPortConnectSource(port, MIDIGetSource(i), nil)
        }
    }

    private func receive(_ list: UnsafePointer<MIDIEventList>) {
        var msgs: [(UInt8, UInt8, UInt8, Double)] = []
        let now = ProcessInfo.processInfo.systemUptime, nowHost = mach_absolute_time()
        list.unsafeSequence().forEach { packetPtr in
            let ts = packetPtr.pointee.timeStamp   // host time; 0 = "now"
            let time = ts == 0 || ts > nowHost ? now : now - Self.seconds(nowHost - ts)
            let words = packetPtr.words()
            for w in words {
                // Universal MIDI Packet: type 1 = system real-time / common (clock, start, stop, song position),
                // type 2 = MIDI 1.0 channel voice
                let mt = w >> 28
                guard mt == 0x1 || mt == 0x2 else { continue }
                let status = UInt8((w >> 16) & 0xFF), d1 = UInt8((w >> 8) & 0x7F), d2 = UInt8(w & 0x7F)
                if mt == 0x2, let fast = fastPath, fast(status, d1, d2) { continue }   // played by the synth / drums already
                msgs.append((status, d1, d2, time))
            }
        }
        guard !msgs.isEmpty else { return }
        DispatchQueue.main.async { [handler] in for m in msgs { handler(m.0, m.1, m.2, m.3) } }   // one hop, in order
    }

    private static let timebase: mach_timebase_info_data_t = { var t = mach_timebase_info_data_t(); mach_timebase_info(&t); return t }()
    private static func seconds(_ hostTicks: UInt64) -> Double {
        Double(hostTicks) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000_000
    }
}
