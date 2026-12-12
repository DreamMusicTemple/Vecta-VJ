import SwiftUI
import UIKit

/// Code Lab: write Shadertoy-style GLSL or ISF shaders as sources and effects, live, without stopping the show.
/// Opens docked (half height, the monitors and clip grid stay usable) and can be dragged to full screen.
/// Same features as the web build's Code Lab (web/codelab.js).
struct CodeLabView: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    @Environment(\.dismiss) var dismiss
    let target: ShaderEditorTarget

    @State private var id: String?
    @State private var draft = ShaderEntry(name: "", src: "")
    @State private var log = ""
    @State private var isError = false
    @State private var errLines: Set<Int> = []
    @State private var controls = ""
    @State private var live = true
    @State private var pending: Task<Void, Never>?
    @State private var confirmRemove = false
    @State private var shareURL: URL?
    @State private var showHelp = false

    private var isST: Bool { draft.isShadertoy }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    TextField("Name", text: $draft.name, onCommit: rename)
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 260).typingField()
                        .accessibilityLabel("Shader name")
                    seg([("shadertoy", "GLSL (Shadertoy)"), ("isf", "ISF")], isST ? "shadertoy" : "isf") { k in switchLanguage(k) }
                    if isST { seg([("generator", "Source"), ("filter", "Effect")], draft.kind ?? "generator") { k in switchKind(k) } }
                    Spacer(minLength: 0)
                }
                if isST {
                    HStack(spacing: 10) {
                        ForEach(0..<4, id: \.self) { i in
                            PopMenu {
                                ForEach(ISFShader.channelKinds, id: \.key) { k in
                                    Button(k.name) { setChannel(i, k.key) }
                                }
                            } label: {
                                Text("iChannel\(i): \(ISFShader.channelKinds.first { $0.key == channel(i) }?.name ?? "None")")
                                    .font(.system(size: m.s(12), design: .monospaced))
                                    .padding(.horizontal, 8).frame(minHeight: m.s(34))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(theme.line))
                            }
                            .accessibilityLabel("Channel \(i)")
                        }
                    }
                }
                CodeEditorView(text: $draft.src, errorLines: errLines, theme: theme, fontSize: m.s(13), onRun: { compile(now: true) })
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
                    .onChange(of: draft.src) { _, _ in schedule() }
                Text(log)
                    .font(.system(size: m.s(12), design: .monospaced))
                    .foregroundStyle(isError ? Color.red : theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(5).textSelection(.enabled)
                if !controls.isEmpty {
                    Text(controls).font(.system(size: m.s(11))).foregroundStyle(theme.muted).lineLimit(2)
                }
                toolbarRow
            }
            .padding(12)
            .background(theme.bg)
            .navigationTitle("Code Lab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { showHelp = true } label: { Label("Uniforms & channels", systemImage: "questionmark.circle") }
                }
            }
            .sheet(isPresented: $showHelp) { CodeLabHelp().environment(\.vjTheme, theme) }
            .confirmationDialog("Remove this shader and any clips / effects using it?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { if let i = id { store.removeShader(i) }; dismiss() }
            }
            .onAppear(perform: load)
            .onDisappear { pending?.cancel() }
        }
        .tint(theme.accent)
    }

    private var toolbarRow: some View {
        FlowChips {
            Chip(title: "Live", on: live) { live.toggle() }
                .accessibilityHint("Recompile while typing; errors keep the last working version on screen")
            Chip(title: "Compile") { compile(now: true) }
            if id == nil {
                Chip(title: isFilterDraft ? "Add effect" : "Add source", on: true) { addToSet() }
            } else if let i = id {
                Chip(title: store.shaderKind(i) == "filter" ? "Add to selected" : "Load into slot") { store.useShader(i) }
            }
            PopMenu {
                ForEach(CodeTemplates.all) { t in
                    Button("\(t.name) (\(t.lang == "isf" ? "ISF" : "GLSL") \(t.kind == "filter" ? "effect" : "source"))") { applyTemplate(t) }
                }
                PopSection("ISF examples") {
                    ForEach(ISFExamples.all.indices, id: \.self) { i in
                        Button(ISFExamples.all[i].name) { applyTemplate(CodeTemplate(key: ISFExamples.all[i].id, name: ISFExamples.all[i].name, lang: "isf", kind: (try? ISFShader.parse(ISFExamples.all[i].src))?.kind ?? "generator", src: ISFExamples.all[i].src)) }
                    }
                }
            } label: { chipLabel("Templates…") }
            if let i = id {
                Button { shareURL = store.exportShaderFile(i) } label: { chipLabel("Export " + (isST ? ".glsl" : ".fs")) }
                Button { shareURL = store.exportFFGL(i) } label: { chipLabel("Export FFGL…") }
                Chip(title: "Remove") { confirmRemove = true }
            }
        }
        .sheet(item: Binding(get: { shareURL.map(ShareItem.init) }, set: { shareURL = $0?.url })) { item in
            ShareSheet(items: [item.url])
        }
    }

    private func chipLabel(_ t: String) -> some View {
        Text(t).font(.system(size: m.s(12)))
            .padding(.horizontal, m.s(12)).frame(minHeight: m.s(38))
            .foregroundStyle(theme.text)
            .overlay(Capsule().stroke(theme.line))
    }

    private func seg(_ opts: [(String, String)], _ cur: String, _ pick: @escaping (String) -> Void) -> some View {
        HStack(spacing: 4) { ForEach(opts, id: \.0) { o in Chip(title: o.1, on: cur == o.0) { pick(o.0) } } }
    }

    private var isFilterDraft: Bool {
        isST ? draft.kind == "filter" : draft.src.contains("\"inputImage\"")
    }

    private func channel(_ i: Int) -> String { (draft.channels ?? ISFShader.defaultChannels)[safe: i] ?? "none" }
    private func setChannel(_ i: Int, _ k: String) {
        var ch = draft.channels ?? ISFShader.defaultChannels
        while ch.count < 4 { ch.append("none") }
        ch[i] = k; draft.channels = ch
        compile(now: true)
    }

    // MARK: actions

    private func load() {
        switch target {
        case .existing(let i):
            if let e = store.comp.shaders[i] {
                id = i; draft = VJStore.normalised(e)
                if let err = store.shaderErrors[i] { show(err) } else { show(nil, ISFRegistry.shared.shader(i)) }
            }
        case .new(let key):
            let t = CodeTemplates.all.first { $0.key == key } ?? CodeTemplates.all[0]
            draft = VJStore.entry(from: t)
            compile(now: true)
        }
    }

    private func rename() {
        guard let i = id, store.comp.shaders[i] != nil else { return }
        store.comp.shaders[i]?.name = draft.name
        store.refreshShaders()
    }

    private func switchLanguage(_ k: String) {
        if (k == "shadertoy") == isST { return }
        if id != nil { store.flash("Language is fixed once a shader is in the set — start a new one"); return }
        let kind = isFilterDraft ? "filter" : "generator"
        let t = CodeTemplates.all.first { $0.lang == k && $0.kind == kind } ?? CodeTemplates.all.first { $0.lang == k }
        if let t { let n = draft.name; draft = VJStore.entry(from: t); draft.name = n }
        compile(now: true)
    }

    private func switchKind(_ k: String) {
        if id != nil { store.flash("Source / effect is fixed once used — start a new one"); return }
        draft.kind = k
        compile(now: true)
    }

    private func applyTemplate(_ t: CodeTemplate) {
        if id != nil {
            let st = t.lang == "shadertoy"
            if st != isST || (st && t.kind != (draft.kind ?? "generator")) { store.flash("That template is a different type — start a new shader for it"); return }
            draft.src = t.src
        } else {
            draft = VJStore.entry(from: t)
        }
        compile(now: true)
    }

    private func addToSet() {
        if draft.name.trimmingCharacters(in: .whitespaces).isEmpty { draft.name = "Shader" }
        let (sid, err) = store.saveShaderFromEditor(id: nil, entry: draft)
        if let e = err { store.removeShader(sid); show(e); return }
        id = sid
        store.useShader(sid)
        show(nil, ISFRegistry.shared.shader(sid))
    }

    private func schedule() {
        pending?.cancel()
        guard live else { return }
        pending = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            if !Task.isCancelled { compile(now: true) }
        }
    }

    private func compile(now: Bool) {
        let e = draft
        if let i = id {
            store.liveUpdateShader(id: i, entry: e) { err in show(err, err == nil ? ISFRegistry.shared.shader(i) : nil) }
        } else if let host = store.engine.renderer?.codeHost {
            host.check(e) { err, sh in show(err, sh) }
        } else {
            show("Metal is unavailable on this device.")
        }
    }

    private func show(_ err: String?, _ sh: ISFShader? = nil) {
        let off = ISFShader.headerLines(draft)
        if let err {
            isError = true
            var lines = Set<Int>()
            var text: [String] = []
            for l in err.components(separatedBy: "\n") {
                if l.hasPrefix("line "), let r = l.dropFirst(5).split(separator: ":").first, let n = Int(r) {
                    lines.insert(n + off)
                    text.append("line \(n + off):" + l.dropFirst(5 + r.count + 1))
                } else { text.append(l) }
            }
            errLines = lines
            log = text.joined(separator: "\n") + (id != nil ? "\n(the last working version keeps running)" : "")
        } else if let sh {
            isError = false; errLines = []
            let defs = sh.paramDefs
            log = "Compiled ✓  \(sh.isFilter ? "effect" : "source") · \(defs.count) control\(defs.count == 1 ? "" : "s")"
                + (sh.passes.count > 1 ? " · \(sh.passes.count) passes" : "") + (live && id != nil ? " · live" : "")
            controls = defs.isEmpty ? "No controls — declare `uniform float name; // min, max, default`"
                : "Controls: " + defs.map { "\($0.name) \(fmt($0.min))–\(fmt($0.max))" }.joined(separator: " · ")
        }
    }
    private func fmt(_ v: Float) -> String { String(format: "%g", v) }
}

/// Plain code editor (UITextView) with a line-number gutter that marks error lines. No autocorrect,
/// no smart quotes, tab inserts two spaces, ⌘↩ compiles.
struct CodeEditorView: UIViewRepresentable {
    @Binding var text: String
    var errorLines: Set<Int>
    var theme: VJTheme
    var fontSize: CGFloat
    var onRun: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> CodeEditorContainer {
        let v = CodeEditorContainer()
        v.code.delegate = context.coordinator
        v.code.text = text
        v.onRun = onRun
        v.configure(theme: theme, fontSize: fontSize)
        v.updateGutter(errors: errorLines)
        return v
    }

    func updateUIView(_ v: CodeEditorContainer, context: Context) {
        context.coordinator.parent = self
        v.onRun = onRun
        if v.code.text != text { v.code.text = text }
        v.configure(theme: theme, fontSize: fontSize)
        v.updateGutter(errors: errorLines)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: CodeEditorView
        init(_ p: CodeEditorView) { parent = p }
        func textViewDidChange(_ tv: UITextView) {
            parent.text = tv.text
            (tv.superview as? CodeEditorContainer)?.updateGutter(errors: parent.errorLines)
        }
        func textView(_ tv: UITextView, shouldChangeTextIn range: NSRange, replacementText t: String) -> Bool {
            if t == "\t" { tv.insertText("  "); return false }
            return true
        }
        func scrollViewDidScroll(_ s: UIScrollView) { (s.superview as? CodeEditorContainer)?.syncGutter() }
    }
}

final class CodeEditorContainer: UIView {
    let code = CodeTextView()
    let gutter = UITextView()
    var onRun: (() -> Void)? { didSet { code.onRun = onRun } }
    private var lastKey = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        for t in [code, gutter] { t.translatesAutoresizingMaskIntoConstraints = false; addSubview(t) }
        code.autocorrectionType = .no; code.autocapitalizationType = .none; code.spellCheckingType = .no
        code.smartQuotesType = .no; code.smartDashesType = .no; code.smartInsertDeleteType = .no
        code.keyboardType = .asciiCapable
        code.textContainer.widthTracksTextView = false
        code.textContainer.size = CGSize(width: 4000, height: CGFloat.greatestFiniteMagnitude)
        code.alwaysBounceHorizontal = true
        code.accessibilityLabel = "Shader code"
        gutter.isEditable = false; gutter.isSelectable = false; gutter.isScrollEnabled = false
        gutter.textAlignment = .right
        gutter.isAccessibilityElement = false
        NSLayoutConstraint.activate([
            gutter.leadingAnchor.constraint(equalTo: leadingAnchor), gutter.topAnchor.constraint(equalTo: topAnchor),
            gutter.bottomAnchor.constraint(equalTo: bottomAnchor), gutter.widthAnchor.constraint(equalToConstant: 52),
            code.leadingAnchor.constraint(equalTo: gutter.trailingAnchor), code.trailingAnchor.constraint(equalTo: trailingAnchor),
            code.topAnchor.constraint(equalTo: topAnchor), code.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(theme: VJTheme, fontSize: CGFloat) {
        let f = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        if code.font != f { code.font = f; gutter.font = f }
        code.backgroundColor = UIColor(theme.panel2); code.textColor = UIColor(theme.text); code.tintColor = UIColor(theme.accent)
        gutter.backgroundColor = UIColor(theme.panel); gutter.textColor = UIColor(theme.muted)
        let inset = UIEdgeInsets(top: 8, left: 6, bottom: 8, right: 6)
        code.textContainerInset = inset; gutter.textContainerInset = inset
    }

    func updateGutter(errors: Set<Int>) {
        let n = max(1, code.text.reduce(1) { $1 == "\n" ? $0 + 1 : $0 })
        let key = "\(n)|\(errors.sorted())"
        guard key != lastKey else { syncGutter(); return }
        lastKey = key
        let s = NSMutableAttributedString()
        let font = code.font ?? UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let para = NSMutableParagraphStyle(); para.alignment = .right
        for i in 1...n {
            let err = errors.contains(i)
            s.append(NSAttributedString(string: (err ? "● " : "") + "\(i)\n", attributes: [
                .font: font, .paragraphStyle: para,
                .foregroundColor: err ? UIColor.systemRed : (gutter.textColor ?? .gray),
            ]))
        }
        gutter.attributedText = s
        syncGutter()
    }

    /// The gutter doesn't scroll by itself; it follows the code view's vertical offset.
    func syncGutter() {
        gutter.bounds.origin.y = code.contentOffset.y
    }
}

/// UITextView with ⌘↩ (compile) for hardware keyboards.
final class CodeTextView: UITextView {
    var onRun: (() -> Void)?
    override var keyCommands: [UIKeyCommand]? {
        [UIKeyCommand(title: "Compile", action: #selector(run), input: "\r", modifierFlags: .command)]
    }
    @objc private func run() { onRun?() }
}

private struct ShareItem: Identifiable { let url: URL; var id: String { url.path } }

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Quick reference for Code Lab (the full explanation is in the User Guide).
struct CodeLabHelp: View {
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Shadertoy-style GLSL") {
                    Text("Write `void mainImage(out vec4 fragColor, in vec2 fragCoord)`. Built-ins: iResolution, iTime, iTimeDelta, iFrame, iFrameRate, iDate, iMouse, iChannel0–3, iChannelResolution.")
                }
                Section("Transport & audio (all shaders)") {
                    Text("iBPM, iBeat (beats since start), iBar, iBeatPhase and iBarPhase (0–1), iLow, iMid, iHigh, iLevel, iKick (beat pulse), iPitch (0–1).")
                }
                Section("Channels") {
                    Text("Input = incoming video (effects) · Audio = 256×2 sound texture (y 0.25 spectrum, y 0.75 waveform) · Feedback = this shader's previous frame · Noise = 256×256 RGBA noise.")
                }
                Section("Controls") {
                    Text("`uniform float uAmount; // 0, 1, 0.5` makes a slider (min, max, default). int, bool, vec2, vec3 and vec4 work too; put \"color\" in the comment for a colour control. Every control can be audio-modulated, MIDI/OSC-mapped and put on a macro.")
                }
                Section("ISF") {
                    Text("GLSL with a JSON header (Drambo, VDMX, isf.video, Synesthesia, Resolume Wire). INPUTS become controls; inputImage makes an effect; audio / audioFFT inputs read the sound; PASSES with TARGET / PERSISTENT give multi-pass and feedback.")
                }
                Section("How it runs") {
                    Text("Vektur VJ translates your GLSL to Metal and builds it with Apple's Metal shader compiler, on the GPU only. While Live is on, a version with errors never replaces the one on screen.")
                }
            }
            .navigationTitle("Uniforms & channels")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(theme.accent)
    }
}

/// Inspector card: the shader's code, edited live in place; Expand opens Code Lab.
struct CodeBlockCard: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    let id: String
    @State private var src = ""
    @State private var status = ""
    @State private var isError = false
    @State private var pending: Task<Void, Never>?

    var body: some View {
        if let e = store.comp.shaders[id] {
            Card(title: "Code · " + e.name, width: m.cardW * 1.3,
                 trailing: AnyView(SmallButton(title: "Expand") { store.shaderEditor = .existing(id) })) {
                TextEditor(text: $src)
                    .font(.system(size: m.s(11), design: .monospaced))
                    .autocorrectionDisabled().textInputAutocapitalization(.never).typingField()
                    .scrollContentBackground(.hidden).background(theme.panel2)
                    .frame(minHeight: m.s(150))
                    .accessibilityLabel("Shader code (live)")
                    .onChange(of: src) { _, v in schedule(v) }
                Text(status).font(.system(size: m.s(11))).foregroundStyle(isError ? Color.red : theme.muted).lineLimit(2)
            }
            .onAppear {
                src = e.src
                status = store.shaderErrors[id] != nil ? "Error — tap Expand for details" : "Live: edits apply as you type"
                isError = store.shaderErrors[id] != nil
            }
        }
    }

    private func schedule(_ v: String) {
        guard let e = store.comp.shaders[id], v != e.src else { return }
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            var n = e; n.src = v
            store.liveUpdateShader(id: id, entry: n) { err in
                isError = err != nil
                if let err {
                    let first = err.components(separatedBy: "\n").first ?? err
                    var msg = first
                    if first.hasPrefix("line "), let r = first.dropFirst(5).split(separator: ":").first, let k = Int(r) {
                        msg = "line \(k + ISFShader.headerLines(n)):" + first.dropFirst(5 + r.count + 1)
                    }
                    status = "✕ " + msg.prefix(120) + " — last working version still running"
                } else { status = "Compiled ✓ live" }
            }
        }
    }
}
