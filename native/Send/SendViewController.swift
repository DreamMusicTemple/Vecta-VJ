import CoreAudioKit
import SwiftUI

/// Principal class of the Vektur VJ Send extension: creates the audio unit and its small screen.
public final class SendViewController: AUViewController, AUAudioUnitFactory {
    private var audioUnit: SendAudioUnit?
    private var hosting: UIHostingController<SendView>?
    private let model = SendModel()

    public func createAudioUnit(with componentDescription: AudioComponentDescription) throws -> AUAudioUnit {
        let au = try SendAudioUnit(componentDescription: componentDescription, options: [])
        audioUnit = au
        DispatchQueue.main.async { [weak self] in self?.attach() }
        return au
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.05, green: 0.05, blue: 0.08, alpha: 1)
        preferredContentSize = CGSize(width: 440, height: 330)
        let h = UIHostingController(rootView: SendView(model: model))
        h.view.backgroundColor = .clear
        addChild(h)
        h.view.frame = view.bounds
        h.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(h.view)
        h.didMove(toParent: self)
        hosting = h
        attach()
    }

    public override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); model.start() }
    public override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); model.stop() }

    private func attach() { if let au = audioUnit { model.attach(au) } }
}

/// The screen's state: the Send number, and a meter refreshed 20 times a second only while the screen is visible.
final class SendModel: ObservableObject {
    @Published var number = 1
    @Published var peak: Float = 0
    @Published var connected = true
    @Published var shared = false
    private weak var au: SendAudioUnit?
    private var timer: Timer?

    func attach(_ a: SendAudioUnit) {
        au = a
        number = Int(a.render.sendNumber)
        connected = a.render.connected
    }
    func choose(_ n: Int) { au?.setSendNumber(n); number = n }
    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in self?.poll() }
    }
    func stop() { timer?.invalidate(); timer = nil }
    private func poll() {
        guard let a = au else { return }
        let p = a.render.peak
        if abs(p - peak) > 0.01 { peak = p }
        let n = Int(a.render.sendNumber); if n != number { number = n }   // automation or a restored project
        let s = a.render.sharedWithAnother; if s != shared { shared = s }
    }
    deinit { timer?.invalidate() }
}

struct SendView: View {
    @ObservedObject var model: SendModel
    private let accent = Color(red: 0.24, green: 0.96, blue: 0.82)
    private let accent2 = Color(red: 1.0, green: 0.31, blue: 0.85)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 14, height: 14)
                VStack(alignment: .leading, spacing: 0) {
                    Text("VEKTUR VJ SEND").font(.system(size: 17, weight: .black)).kerning(3).foregroundStyle(.white)
                    Text("DMT CYMATICS").font(.system(size: 9, weight: .semibold)).kerning(2).foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                meter
            }
            Text("SEND NUMBER").font(.system(size: 10, weight: .heavy)).kerning(1.5).foregroundStyle(.white.opacity(0.55))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(1...8, id: \.self) { n in
                    Button { model.choose(n) } label: {
                        Text("\(n)").font(.system(size: 22, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(model.number == n ? Color.black : .white)
                            .background(RoundedRectangle(cornerRadius: 10).fill(model.number == n ? accent : Color.white.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Send \(n)")
                    .accessibilityAddTraits(model.number == n ? .isSelected : [])
                }
            }
            Group {
                if !model.connected {
                    Text("Vektur VJ can't be reached: open the Vektur VJ app once, then reload this plug-in.")
                        .foregroundStyle(Color(red: 1, green: 0.6, blue: 0.4))
                } else if model.shared {
                    Text("Another Vektur VJ Send also uses \(model.number): give each Send its own number.")
                        .foregroundStyle(Color(red: 1, green: 0.8, blue: 0.4))
                } else {
                    Text("This channel's sound goes to Vektur VJ as Send \(model.number). In Vektur VJ, select a layer and set Layer → Audio from → Send \(model.number). The audio itself passes through unchanged.")
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .font(.system(size: 12))
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var meter: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule().fill(LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(4, g.size.width * CGFloat(min(1, sqrt(model.peak)))))
            }
        }
        .frame(width: 90, height: 8)
        .accessibilityLabel("Level")
        .accessibilityValue("\(Int(min(1, model.peak) * 100)) percent")
    }
}
