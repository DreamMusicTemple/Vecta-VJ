import SwiftUI

/// The drum machine / MPC as a floating window over the interface: drag its top bar to move it anywhere, drag the
/// bottom-right corner to resize it in both directions. It opens large (most of the screen) and remembers where you
/// left it. The interface behind stays live, so clips can be dragged from the grid onto the MPC pads.
struct FloatingDrums: View {
    @EnvironmentObject var store: VJStore
    var body: some View { FloatingWindow(key: "drums", title: "drum machine") { DrumPanel(live: store.drumLive) } }
}

/// The synth as the same kind of floating, resizable window.
struct FloatingSynth: View {
    var body: some View { FloatingWindow(key: "synth", title: "synth", defaultHeight: 0.8) { SynthPanel() } }
}

/// A floating window over the interface: drag its top bar to move it, drag the round handle at the bottom-right to
/// resize it; it remembers its place and size under `key`.
struct FloatingWindow<Content: View>: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    let key: String
    let title: String
    var defaultHeight: CGFloat = 0.86
    @ViewBuilder let content: Content
    @AppStorage private var sx: Double
    @AppStorage private var sy: Double
    @AppStorage private var sw: Double
    @AppStorage private var sh: Double

    init(key: String, title: String, defaultHeight: CGFloat = 0.86, @ViewBuilder content: () -> Content) {
        self.key = key; self.title = title; self.defaultHeight = defaultHeight; self.content = content()
        _sx = AppStorage(wrappedValue: -1, "\(key).window.x"); _sy = AppStorage(wrappedValue: -1, "\(key).window.y")
        _sw = AppStorage(wrappedValue: -1, "\(key).window.w"); _sh = AppStorage(wrappedValue: -1, "\(key).window.h")
    }
    @State private var moveStart: CGPoint?
    @State private var sizeStart: CGSize?
    @State private var live: (origin: CGPoint, size: CGSize)?

    private static var minSize: CGSize { CGSize(width: 560, height: 420) }
    private static var bar: CGFloat { 26 }

    var body: some View {
        GeometryReader { g in
            let f = frame(in: g.size)
            VStack(spacing: 0) {
                // grip bar: drag to move
                ZStack {
                    theme.panel
                    Capsule().fill(theme.muted.opacity(0.6)).frame(width: 64, height: 5)
                }
                .frame(height: Self.bar)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 1)
                    .onChanged { v in
                        if moveStart == nil { moveStart = f.origin }
                        let o = CGPoint(x: moveStart!.x + v.translation.width, y: moveStart!.y + v.translation.height)
                        live = (clamp(o, f.size, g.size), f.size)
                    }
                    .onEnded { _ in commit(); moveStart = nil })
                .accessibilityLabel("Move the \(title) window")
                content
            }
            .frame(width: f.size.width, height: f.size.height)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.line, lineWidth: 1))
            .overlay(alignment: .bottomTrailing) { resizeHandle(f, g.size) }
            // no blurred shadow: over the live output the system re-renders a shadow off screen on every displayed
            // frame (60 a second), which halved the visuals' frame rate while the window was open. Two flat, offset
            // translucent shapes give the lift for free.
            .background(WindowLift(radius: 14))
            .position(x: f.origin.x + f.size.width / 2, y: f.origin.y + f.size.height / 2)
        }
        .transition(.opacity)
    }

    /// The window's frame: the saved one (kept on screen), or large and centred the first time.
    private func frame(in b: CGSize) -> (origin: CGPoint, size: CGSize) {
        if let l = live { return l }
        var size = sw > 0 ? CGSize(width: sw, height: sh) : CGSize(width: b.width * 0.94, height: b.height * defaultHeight)
        size.width = min(max(size.width, min(Self.minSize.width, b.width)), b.width)
        size.height = min(max(size.height, min(Self.minSize.height, b.height)), b.height)
        let o = sx >= 0 ? CGPoint(x: sx, y: sy) : CGPoint(x: (b.width - size.width) / 2, y: (b.height - size.height) / 2)
        return (clamp(o, size, b), size)
    }
    private func clamp(_ o: CGPoint, _ s: CGSize, _ b: CGSize) -> CGPoint {
        CGPoint(x: min(max(o.x, 0), max(0, b.width - s.width)), y: min(max(o.y, 0), max(0, b.height - s.height)))
    }
    private func commit() {
        guard let l = live else { return }
        sx = l.origin.x; sy = l.origin.y; sw = l.size.width; sh = l.size.height
        live = nil
    }

    private func resizeHandle(_ f: (origin: CGPoint, size: CGSize), _ b: CGSize) -> some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 14, weight: .bold)).foregroundStyle(theme.accentText)
            .frame(width: 34, height: 34).background(Circle().fill(theme.accent.opacity(0.92)))
            .padding(6)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if sizeStart == nil { sizeStart = f.size }
                    let w = min(max(sizeStart!.width + v.translation.width, min(Self.minSize.width, b.width)), b.width - f.origin.x)
                    let h = min(max(sizeStart!.height + v.translation.height, min(Self.minSize.height, b.height)), b.height - f.origin.y)
                    live = (f.origin, CGSize(width: w, height: h))
                }
                .onEnded { _ in commit(); sizeStart = nil })
            .accessibilityLabel("Resize the \(title) window").accessibilityAddTraits(.isButton)
            .accessibilityHint("Drag to make it wider or narrower, taller or shorter")
    }
}


/// A floating window's lift off the page without a blurred shadow (those are re-rendered off screen on every frame
/// while the output underneath moves): an opaque base and two flat translucent rims, offset downwards.
struct WindowLift: View {
    let radius: CGFloat
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius + 6).fill(Color.black.opacity(0.18)).padding(-8).offset(y: 6)
            RoundedRectangle(cornerRadius: radius + 3).fill(Color.black.opacity(0.3)).padding(-3).offset(y: 3)
            RoundedRectangle(cornerRadius: radius).fill(Color.black)
        }
        .allowsHitTesting(false)
    }
}
