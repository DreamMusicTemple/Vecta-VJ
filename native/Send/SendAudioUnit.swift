import AudioToolbox
import AVFoundation
import CoreAudioKit

/// Vektur VJ Send: an AUv3 effect ('aufx') for any other channel of the host. Audio passes through untouched; a mono
/// copy goes to Vektur VJ under the chosen Send number (1…8), so a layer of Vektur VJ can react to this channel.
/// The number is an automatable parameter, saved with the host project.
public final class SendAudioUnit: AUAudioUnit {
    let render = VJSendRender()
    private var renderBlockCache: AUInternalRenderBlock!
    private var inputBus: AUAudioUnitBus!
    private var outputBus: AUAudioUnitBus!
    private var inputArray: AUAudioUnitBusArray!
    private var outputArray: AUAudioUnitBusArray!
    private static let stateKey = "vjsend.number"
    static let paramAddress: AUParameterAddress = 0

    public override init(componentDescription: AudioComponentDescription, options: AudioComponentInstantiationOptions = []) throws {
        try super.init(componentDescription: componentDescription, options: options)
        let fmt = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        inputBus = try AUAudioUnitBus(format: fmt)
        outputBus = try AUAudioUnitBus(format: fmt)
        inputBus.maximumChannelCount = 8
        outputBus.maximumChannelCount = 8
        inputArray = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [inputBus])
        outputArray = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [outputBus])
        maximumFramesToRender = 4096

        // a new Send takes the lowest number no other Send is using
        render.sendNumber = render.firstFreeNumber()
        let p = AUParameterTree.createParameter(withIdentifier: "send", name: "Send", address: SendAudioUnit.paramAddress,
                                                min: 1, max: 8, unit: .indexed, unitName: nil,
                                                flags: [.flag_IsReadable, .flag_IsWritable], valueStrings: nil, dependentParameters: nil)
        p.value = AUValue(render.sendNumber)
        let tree = AUParameterTree.createTree(withChildren: [p])
        tree.implementorValueObserver = { [weak self] _, v in self?.render.sendNumber = Int32(min(max(v.rounded(), 1), 8)) }
        tree.implementorValueProvider = { [weak self] _ in AUValue(self?.render.sendNumber ?? 1) }
        tree.implementorStringFromValueCallback = { _, v in "Send \(Int((v?.pointee ?? 1).rounded()))" }
        parameterTree = tree
        renderBlockCache = render.makeRenderBlock()
    }

    public override var inputBusses: AUAudioUnitBusArray { inputArray }
    public override var outputBusses: AUAudioUnitBusArray { outputArray }
    public override var canProcessInPlace: Bool { true }
    public override var channelCapabilities: [NSNumber]? { [-1, -1] }   // any channel count, in == out
    public override var latency: TimeInterval { 0 }
    public override var tailTime: TimeInterval { 0 }
    public override var supportsUserPresets: Bool { false }
    public override var internalRenderBlock: AUInternalRenderBlock { renderBlockCache }

    public override func allocateRenderResources() throws {
        guard inputBus.format.channelCount == outputBus.format.channelCount else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(kAudioUnitErr_FailedInitialization))
        }
        try super.allocateRenderResources()
        guard render.allocate(withMaxFrames: maximumFramesToRender, channels: outputBus.format.channelCount,
                              sampleRate: outputBus.format.sampleRate) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(kAudioUnitErr_FailedInitialization))
        }
    }

    public override func deallocateRenderResources() {
        render.deallocate()
        super.deallocateRenderResources()
    }

    /// The Send number travels with the host project.
    public override var fullState: [String: Any]? {
        get {
            var s = super.fullState ?? [:]
            s[SendAudioUnit.stateKey] = Int(render.sendNumber)
            return s
        }
        set {
            super.fullState = newValue
            if let n = newValue?[SendAudioUnit.stateKey] as? Int {
                render.sendNumber = Int32(min(max(n, 1), 8))
                parameterTree?.parameter(withAddress: SendAudioUnit.paramAddress)?.value = AUValue(render.sendNumber)
            }
        }
    }

    /// Sets the number from the plug-in's own screen (the host sees the change too).
    func setSendNumber(_ n: Int) {
        let v = Int32(min(max(n, 1), 8))
        render.sendNumber = v
        parameterTree?.parameter(withAddress: SendAudioUnit.paramAddress)?.setValue(AUValue(v), originator: nil)
    }
}
