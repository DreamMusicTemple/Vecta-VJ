import SwiftUI

/// A drop-in for SwiftUI's `Menu` (same shape: `PopMenu { buttons } label: { … }`), shown as a popover with a plain
/// scrolling list. System menus were rebuilt by every small update in the app while open (they flickered, lost their
/// scroll position and stalled the frame loop) and iPadOS blurred the whole screen — the live output included —
/// behind them, which cost the GPU every frame. Tapping an item runs it and closes the list.
struct PopMenu<Content: View, Label: View>: View {
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> Label
    @Environment(\.vjTheme) var theme
    @State private var open = false
    @State private var contentH: CGFloat = 300

    init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: @escaping () -> Label) {
        self.content = content; self.label = label
    }

    var body: some View {
        Button { open = true } label: { label() }
            .buttonStyle(.plain)
            .popover(isPresented: $open) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { content() }
                        .padding(.vertical, 6)
                        .background(GeometryReader { g in Color.clear.preference(key: PopMenuHeight.self, value: g.size.height) })
                }
                .onPreferenceChange(PopMenuHeight.self) { h in contentH = h }
                .frame(width: 310, height: min(max(contentH, 60), 640))   // as tall as the list, scrolling beyond 640 pt
                .buttonStyle(PopMenuItemStyle(theme: theme) { open = false })
                .background(theme.panel)
                .environment(\.vjTheme, theme)
            }
    }
}

extension PopMenu where Label == Text {
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.content = content; self.label = { Text(title) }
    }
}

/// A heading inside a PopMenu (in place of `Section`).
struct PopSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.vjTheme) var theme
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        Text(title.uppercased()).font(.system(size: 11, weight: .bold)).kerning(1).foregroundStyle(theme.muted)
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
        content()
    }
}

/// Each item: a full-width row; a tap runs the item's action and then closes the list.
struct PopMenuItemStyle: ButtonStyle {
    let theme: VJTheme
    let close: () -> Void
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) { configuration.label }
            .labelStyle(PopMenuLabelStyle())
            .foregroundStyle(configuration.role == .destructive ? Color.red : theme.text)
            .font(.system(size: 16))
            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(configuration.isPressed ? theme.panel2 : Color.clear)
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded { close() })
    }
}

/// "Label(title, systemImage:)" as title on the left, icon on the right (like the system menus).
struct PopMenuLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack { configuration.title; Spacer(minLength: 8); configuration.icon.foregroundStyle(.secondary) }
    }
}

struct PopMenuHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
