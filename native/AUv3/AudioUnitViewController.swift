import CoreAudioKit
import SwiftUI
import VectaVJKit

/// Principal class of the AUv3 extension: creates the audio unit and hosts the full
/// Vektur VJ interface inside the host app (AUM, Loopy Pro, Cubasis, Logic Pro…).
public final class AudioUnitViewController: AUViewController, AUAudioUnitFactory {
    private var audioUnit: VectaVJAudioUnit?
    private var store: VJStore?
    private var hosting: UIHostingController<RootView>?

    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        let au = try VectaVJAudioUnit(componentDescription: componentDescription, options: [])
        audioUnit = au
        // The engine runs even if the host never opens the plug-in window, so
        // analysis keeps feeding the standalone app through the audio bridge.
        DispatchQueue.main.async { [weak self] in self?.connect() }
        return au
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        preferredContentSize = CGSize(width: 1180, height: 760)
        connect()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        store?.engine.setRenderingEnabled(true)
    }

    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        store?.engine.setRenderingEnabled(false)
    }

    @MainActor private func connect() {
        guard let au = audioUnit else { return }
        if store == nil {
            let s = VJStore(mode: .plugin)
            s.comp.sync = .host
            s.connect(feed: .pluginKernel(au.kernel))
            if let d = au.consumePendingState() { s.restoreState(d) }
            au.onStateRestored = { [weak s] d in s?.restoreState(d) }
            s.onStateChange = { [weak au] d in au?.setLatestState(d) }
            au.currentState = { [weak s] in
                guard let s else { return nil }
                return MainActor.assumeIsolated { s.flushState() }
            }
            au.setLatestState(s.comp.encoded())
            s.engine.hostParamSink = { [weak au] addr, v in
                au?.parameterTree?.parameter(withAddress: AUParameterAddress(addr))?.setValue(v, originator: nil)
            }
            store = s
            s.engine.setRenderingEnabled(isViewLoaded && view.window != nil)
        }
        guard isViewLoaded, hosting == nil, let s = store else { return }
        let hc = UIHostingController(rootView: RootView(store: s))
        hc.view.backgroundColor = .black
        addChild(hc)
        hc.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hc.view)
        NSLayoutConstraint.activate([
            hc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hc.view.topAnchor.constraint(equalTo: view.topAnchor),
            hc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        hc.didMove(toParent: self)
        hosting = hc
        if view.window != nil { s.engine.setRenderingEnabled(true) }
    }
}
