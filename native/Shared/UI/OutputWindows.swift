import SwiftUI

// Output windows (same idea as the web build's floating output and pop-out window):
// - Floating output: a resizable, movable picture of the mixed output over the app, with a Full screen button.
// - Output window: a separate iPad window (Stage Manager / Split View) showing only the output; resize it like any
//   window or make it full screen. Audio keeps playing — it is the app's own sound, not tied to a window.

/// Movable, resizable output monitor drawn over the interface. Drag the title bar to move, the corner to resize.
struct FloatingOutput: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.supportsMultipleWindows) private var multiWindow
    @Environment(\.openWindow) private var openWindow
    @State private var origin = CGPoint(x: 80, y: 120)
    @State private var size = CGSize(width: 480, height: 270)
    @State private var dragStart: CGPoint?
    @State private var sizeStart: CGSize?
    @State private var showControls = true

    var body: some View {
        GeometryReader { g in
            if store.outputFullscreen {
                fullscreen
            } else {
                window(in: g.size)
                    .frame(width: size.width, height: size.height + 36)
                    .position(x: clampX(origin.x + size.width / 2, g.size.width), y: clampY(origin.y + (size.height + 36) / 2, g.size.height))
            }
        }
        .ignoresSafeArea(store.outputFullscreen ? .all : [])
    }

    private func clampX(_ x: CGFloat, _ w: CGFloat) -> CGFloat { min(max(x, size.width / 2), max(size.width / 2, w - size.width / 2)) }
    private func clampY(_ y: CGFloat, _ h: CGFloat) -> CGFloat { min(max(y, (size.height + 36) / 2), max((size.height + 36) / 2, h - (size.height + 36) / 2)) }

    private func window(in bounds: CGSize) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "rectangle.on.rectangle").foregroundStyle(theme.muted)
                Text("Output").font(.system(size: 13, weight: .bold)).foregroundStyle(theme.text)
                Spacer()
                headerButton("arrow.up.left.and.arrow.down.right", "Full screen") { store.outputFullscreen = true }
                if multiWindow {
                    headerButton("macwindow.badge.plus", "Open in its own window") { openWindow(id: "output") }
                }
                headerButton("xmark", "Close output window") { store.floatingOutput = false }
            }
            .padding(.horizontal, 8).frame(height: 36)
            .background(theme.panel)
            .contentShape(Rectangle())
            .gesture(DragGesture()
                .onChanged { v in
                    if dragStart == nil { dragStart = origin }
                    origin = CGPoint(x: dragStart!.x + v.translation.width, y: dragStart!.y + v.translation.height)
                }
                .onEnded { _ in dragStart = nil })
            MetalMonitor(kind: .output)
                .frame(width: size.width, height: size.height)
                .onTapGesture(count: 2) { store.outputFullscreen = true }
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left").rotationEffect(.degrees(90))
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(theme.accentText)
                        .frame(width: 34, height: 34).background(Circle().fill(theme.accent.opacity(0.9))).padding(4)
                        .contentShape(Rectangle())
                        .gesture(DragGesture()
                            .onChanged { v in
                                if sizeStart == nil { sizeStart = size }
                                let w = min(max(200, sizeStart!.width + v.translation.width), bounds.width)
                                size = CGSize(width: w, height: w * 9 / 16)
                            }
                            .onEnded { _ in sizeStart = nil })
                        .accessibilityLabel("Resize output window")
                        .accessibilityAdjustableAction { d in
                            let w = min(max(200, size.width + (d == .increment ? 80 : -80)), bounds.width)
                            size = CGSize(width: w, height: w * 9 / 16)
                        }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.accent, lineWidth: 1.5))
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black).shadow(color: .black.opacity(0.5), radius: 16, y: 6))   // (not on the live picture itself)
    }

    private var fullscreen: some View {
        ZStack(alignment: .topTrailing) {
            Color.black
            MetalMonitor(kind: .output)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if showControls {
                HStack(spacing: 8) {
                    headerButton("arrow.down.right.and.arrow.up.left", "Exit full screen") { store.outputFullscreen = false }
                    headerButton("xmark", "Close output") { store.outputFullscreen = false; store.floatingOutput = false }
                }
                .padding(16)
                .transition(.opacity)
                // a tap anywhere shows a large X in the middle: one more tap closes the full-screen output
                BigCloseButton { store.outputFullscreen = false; store.floatingOutput = false }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation { showControls.toggle() } }
        .task(id: showControls) {
            guard showControls else { return }
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            withAnimation { showControls = false }
        }
        .statusBarHidden()
        .accessibilityLabel("Full-screen output. Tap to show the close button.")
    }

    private func headerButton(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .foregroundStyle(theme.text)
                .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2.opacity(0.9)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Content of the separate "Output" window (iPad multitasking). Shows only the mixed output, letterboxed;
/// tap for a hint; resize or full-screen it with the system window controls.
public struct OutputWindowView: View {
    @ObservedObject var store: VJStore
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var hint = true
    public init(store: VJStore) { self.store = store }
    public var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            MetalMonitor(kind: .output)
                .aspectRatio(16 / 9, contentMode: .fit)
                .environmentObject(store)
            if hint {
                Text("Vektur VJ · Output — resize this window, or use the window menu ( ••• ) for full screen")
                    .font(.system(size: 13)).foregroundStyle(.white.opacity(0.8))
                    .padding(8).background(Capsule().fill(.black.opacity(0.6))).padding(16)
                    .transition(.opacity)
                BigCloseButton { dismissWindow(id: "output") }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation { hint.toggle() } }
        .task(id: hint) {
            guard hint else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            withAnimation { hint = false }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

/// The large X shown in the middle of a full-screen output after a tap: closes the output.
struct BigCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 54, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 128, height: 128)
                .background(Circle().fill(.black.opacity(0.55)))
                .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 3))
                .shadow(color: .black.opacity(0.6), radius: 12)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close the output")
    }
}
