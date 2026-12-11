import CoreAudioKit
import SwiftUI

/// Settings → Bluetooth MIDI (standalone app): Apple's own panels to find and connect Bluetooth LE MIDI devices
/// (keyboards, pad controllers, foot switches), and to let this iPad appear as a Bluetooth MIDI device to a Mac or
/// another iPad. Connected devices then show up as ordinary MIDI ports: Vektur VJ listens to them like any other, and
/// the MPC pads' MIDI out reaches them too.
struct BluetoothMIDISheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("Connect a device").tag(0)
                    Text("Use this iPad as a device").tag(1)
                }
                .pickerStyle(.segmented).padding(12)
                if tab == 0 { BTCentral() } else { BTPeripheral() }
            }
            .navigationTitle("Bluetooth MIDI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct BTCentral: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> CABTMIDICentralViewController { CABTMIDICentralViewController() }
    func updateUIViewController(_ vc: CABTMIDICentralViewController, context: Context) {}
}
private struct BTPeripheral: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> CABTMIDILocalPeripheralViewController { CABTMIDILocalPeripheralViewController() }
    func updateUIViewController(_ vc: CABTMIDILocalPeripheralViewController, context: Context) {}
}
