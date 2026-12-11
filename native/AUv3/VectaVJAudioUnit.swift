import AudioToolbox
import AVFoundation
import CoreAudioKit
import VectaVJKit

/// Vektur VJ as an AUv3 music effect ('aumf'): audio passes through untouched, and
/// is analysed to drive the visuals. Accepts MIDI from the host and exposes
/// automatable parameters (crossfader, master, scene, layer opacities…).
public final class VectaVJAudioUnit: AUAudioUnit {
    public let kernel: PluginKernel
    private let factory: VDRenderBlockFactory
    private var renderBlockCache: AUInternalRenderBlock!
    private var inputBus: AUAudioUnitBus!
    private var outputBus: AUAudioUnitBus!
    private var inputArray: AUAudioUnitBusArray!
    private var outputArray: AUAudioUnitBusArray!

    private let stateLock = NSLock()
    private var latestState: Data?
    private var pendingState: Data?
    /// Called on the main thread when the host restores a saved project.
    public var onStateRestored: ((Data) -> Void)?
    /// Encodes the set as it is right now (main thread only). Used when the host asks for the state, so edits made in
    /// the last moment before saving are included.
    public var currentState: (() -> Data?)?
    private static let stateKey = "vectavj.composition"

    public override init(componentDescription: AudioComponentDescription, options: AudioComponentInstantiationOptions = []) throws {
        let k = PluginKernel()
        kernel = k
        factory = VDRenderBlockFactory(kernel: k.raw)
        try super.init(componentDescription: componentDescription, options: options)
        let fmt = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        inputBus = try AUAudioUnitBus(format: fmt)
        outputBus = try AUAudioUnitBus(format: fmt)
        inputBus.maximumChannelCount = 8
        outputBus.maximumChannelCount = 8
        inputArray = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [inputBus])
        outputArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [outputBus])
        maximumFramesToRender = 4096
        parameterTree = VectaVJAudioUnit.makeParameterTree(kernel: kernel)
        renderBlockCache = factory.makeRenderBlock()
    }

    public override var inputBusses: AUAudioUnitBusArray { inputArray }
    public override var outputBusses: AUAudioUnitBusArray { outputArray }
    public override var canProcessInPlace: Bool { true }
    public override var channelCapabilities: [NSNumber]? { [-1, -1] } // any channel count, in == out
    public override var latency: TimeInterval { 0 }
    public override var tailTime: TimeInterval { 0 }
    /// The MPC pads and drum sequencer can play other instruments in the host (drum machine → MIDI out).
    public override var midiOutputNames: [String] { ["Vektur VJ Pads"] }
    public override var supportsUserPresets: Bool { false }
    public override var internalRenderBlock: AUInternalRenderBlock { renderBlockCache }

    public override func allocateRenderResources() throws {
        guard inputBus.format.channelCount == outputBus.format.channelCount else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(kAudioUnitErr_FailedInitialization))
        }
        try super.allocateRenderResources()
        kernel.prepare(sampleRate: outputBus.format.sampleRate, channels: inputBus.format.channelCount, maxFrames: maximumFramesToRender)
        factory.musicalContext = musicalContextBlock
        factory.midiOut = midiOutputEventBlock
    }

    public override func deallocateRenderResources() {
        factory.musicalContext = nil
        factory.midiOut = nil
        super.deallocateRenderResources()
    }

    // MARK: state saved inside the host project

    public func setLatestState(_ d: Data) { stateLock.lock(); latestState = d; stateLock.unlock() }

    public func consumePendingState() -> Data? {
        stateLock.lock(); defer { stateLock.unlock() }
        let d = pendingState; pendingState = nil
        return d
    }

    public override var fullState: [String: Any]? {
        get {
            var s = super.fullState ?? [:]
            if Thread.isMainThread, let now = currentState?() { setLatestState(now) }
            stateLock.lock(); let d = latestState; stateLock.unlock()
            if let d { s[VectaVJAudioUnit.stateKey] = d }
            return s
        }
        set {
            super.fullState = newValue
            guard let d = newValue?[VectaVJAudioUnit.stateKey] as? Data else { return }
            stateLock.lock(); pendingState = d; latestState = d; stateLock.unlock()
            DispatchQueue.main.async { [weak self] in
                guard let self, let cb = self.onStateRestored, let pending = self.consumePendingState() else { return }
                cb(pending)
            }
        }
    }

    // MARK: parameters

    private static func makeParameterTree(kernel: PluginKernel) -> AUParameterTree {
        typealias P = PluginKernel.Param
        func param(_ id: String, _ name: String, _ addr: UInt32, _ min: AUValue, _ max: AUValue, _ unit: AudioUnitParameterUnit,
                   _ value: AUValue, _ strings: [String]? = nil) -> AUParameter {
            let p = AUParameterTree.createParameter(withIdentifier: id, name: name, address: AUParameterAddress(addr), min: min, max: max,
                                                    unit: unit, unitName: nil, flags: [.flag_IsReadable, .flag_IsWritable, .flag_CanRamp],
                                                    valueStrings: strings, dependentParameters: nil)
            p.value = value
            return p
        }
        var params: [AUParameter] = [
            param("crossfader", "Crossfader", P.crossfader, 0, 1, .generic, 0.5),
            param("master", "Master", P.master, 0, 1, .generic, 1),
            param("scene", "Scene", P.scene, 0, 32, .indexed, 0, ["None"] + (1...32).map { "Scene \($0)" }),
            param("blackout", "Blackout", P.blackout, 0, 1, .boolean, 0),
            param("strobe", "Strobe", P.strobe, 0, 1, .boolean, 0),
            param("wet", "Audio Level", P.wet, 0, 1, .linearGain, 1),
        ]
        for i in 0..<8 { params.append(param("layer\(i + 1)", "Layer \(i + 1) Opacity", P.layer(i), 0, 1, .generic, 1)) }
        for i in 0..<8 { params.append(param("macro\(i + 1)", "Macro \(i + 1)", P.macro(i), 0, 1, .generic, 0)) }
        // Added in 1.1 (new addresses only, so automation saved with older versions still lands on the same controls)
        params.append(param("masterSpeed", "Master Speed", P.masterSpeed, 0, 4, .rate, 1))
        params.append(param("hue", "Hue Shift", P.hue, 0, 1, .generic, 0))
        params.append(param("saturation", "Saturation", P.saturation, 0, 2, .generic, 1))
        for i in 0..<8 { params.append(param("layerSpeed\(i + 1)", "Layer \(i + 1) Speed", P.layerSpeed(i), 0, 4, .rate, 1)) }
        for i in 0..<8 { params.append(param("layerFX\(i + 1)", "Layer \(i + 1) Effects", P.layerFX(i), 0, 1, .boolean, 1)) }
        for i in 8..<16 { params.append(param("macro\(i + 1)", "Macro \(i + 1)", P.macro(i), 0, 1, .generic, 0)) }
        // Added with Vektur Spectra: the synth's XY pad and its four performance macros (record pad moves as automation)
        params.append(param("synthX", "Synth XY X", P.synth(0), 0, 1, .generic, 0.5))
        params.append(param("synthY", "Synth XY Y", P.synth(1), 0, 1, .generic, 0.5))
        for (i, n) in SpectraParams.macroNames.enumerated() { params.append(param("synthMacro\(i + 1)", "Synth \(n)", P.synth(2 + i), 0, 1, .generic, 0)) }
        // Stage 4: the A/B/C/D morph pad position
        params.append(param("synthMorphX", "Synth Morph X", P.synth(6), 0, 1, .generic, 0.5))
        params.append(param("synthMorphY", "Synth Morph Y", P.synth(7), 0, 1, .generic, 0.5))
        let tree = AUParameterTree.createTree(withChildren: params)
        tree.implementorValueObserver = { [kernel] p, v in kernel.setParam(UInt32(p.address), v) }
        tree.implementorValueProvider = { [kernel] p in kernel.param(UInt32(p.address)) }
        tree.implementorStringFromValueCallback = { p, v in
            let value = v?.pointee ?? p.value
            if let s = p.valueStrings, p.unit == .indexed { return s[Int(max(0, min(Float(s.count - 1), value.rounded())))] }
            if p.unit == .boolean { return value > 0.5 ? "On" : "Off" }
            return String(format: "%.2f", value)
        }
        return tree
    }
}
