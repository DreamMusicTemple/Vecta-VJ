import Foundation

/// MIDI clock follower (24 ticks per quarter note, Start / Continue / Stop / Song Position).
/// Same behaviour as the web build's `midiRealtime` / `midiClockBeat`. Tempo is measured over the last
/// 48 ticks rather than tick-to-tick, so messages that arrive in bursts (one batch per render callback
/// in the plug-in) still give a steady BPM.
@MainActor
public final class MIDIClock {
    private var stamps: [Double] = []
    private var ticks: Double = 0
    private var lastTick: Double = 0
    public private(set) var running = false
    public private(set) var seen: Double = -10

    /// Seconds per tick, averaged.
    private var interval: Double {
        guard stamps.count >= 4, let a = stamps.first, let b = stamps.last, b > a else { return 0 }
        return (b - a) / Double(stamps.count - 1)
    }
    public var bpm: Double { interval > 0 ? (600 / (interval * 24)).rounded() / 10 : 0 }

    /// Handles a system real-time / common message. Returns true if it was a clock message.
    @discardableResult
    public func receive(status: UInt8, data1: UInt8, data2: UInt8, time t: Double = ProcessInfo.processInfo.systemUptime) -> Bool {
        switch status {
        case 0xF8:
            if let l = stamps.last, t - l > 0.5 { stamps.removeAll() }   // clock stopped and restarted
            stamps.append(t); if stamps.count > 48 { stamps.removeFirst(stamps.count - 48) }
            seen = t; lastTick = t
            if running { ticks += 1 }
            return true
        case 0xFA: ticks = 0; running = true; return true
        case 0xFB: running = true; return true
        case 0xFC: running = false; return true
        case 0xF2: ticks = Double((Int(data2) << 7) | Int(data1)) * 6; return true   // song position is in 16ths
        default: return false
        }
    }

    /// Beat position (interpolated between ticks) and tempo, or nil when no running clock is arriving.
    public func beat(now: Double = ProcessInfo.processInfo.systemUptime) -> (beat: Double, tempo: Double)? {
        let iv = interval
        guard running, now - seen < 0.5, iv > 0 else { return nil }
        let frac = min(1, (now - lastTick) / iv)
        return ((ticks + frac) / 24, 60 / (iv * 24))
    }
}
