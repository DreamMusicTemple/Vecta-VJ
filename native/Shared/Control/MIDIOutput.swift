import CoreMIDI
import Foundation

/// MIDI out for the standalone app: the MPC pads and the drum sequencer's hits (when the drum machine's MIDI out is on)
/// appear as a virtual source, "Vektur VJ Pads", that DAWs and other apps can record from, and also go to every
/// connected MIDI destination (USB, Bluetooth, network). The plug-in sends to its host instead (its render block).
public final class MIDIOutput {
    private var client = MIDIClientRef()
    private var port = MIDIPortRef()
    private var source = MIDIEndpointRef()
    private var ok = false

    public init() {
        guard MIDIClientCreateWithBlock("Vektur VJ Out" as CFString, &client, nil) == noErr else { return }
        MIDIOutputPortCreate(client, "Vektur VJ Out" as CFString, &port)
        ok = MIDISourceCreateWithProtocol(client, "Vektur VJ Pads" as CFString, ._1_0, &source) == noErr
    }
    deinit {
        if ok { MIDIEndpointDispose(source) }
        MIDIPortDispose(port); MIDIClientDispose(client)
    }

    /// One MIDI 1.0 channel message.
    public func send(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        guard ok else { return }
        var list = MIDIEventList()
        var word: UInt32 = 0x2000_0000 | (UInt32(status) << 16) | (UInt32(d1 & 0x7F) << 8) | UInt32(d2 & 0x7F)
        let pkt = MIDIEventListInit(&list, ._1_0)
        _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, pkt, 0, 1, &word)
        MIDIReceivedEventList(source, &list)
        for i in 0..<MIDIGetNumberOfDestinations() { MIDISendEventList(port, MIDIGetDestination(i), &list) }
    }
}
