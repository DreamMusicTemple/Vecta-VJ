import SwiftUI

public struct VJTheme: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let bg, panel, panel2, line, text, muted, accent, accentText, accent2: Color

    init(_ id: String, _ name: String, _ hex: [UInt32]) {
        self.id = id; self.name = name
        let c = hex.map { Color(hex: $0) }
        bg = c[0]; panel = c[1]; panel2 = c[2]; line = c[3]; text = c[4]; muted = c[5]; accent = c[6]; accentText = c[7]; accent2 = c[8]
    }

    /// Same eight schemes as the web build. "Console" is the default.
    public static let all: [VJTheme] = [
        VJTheme("console", "Console", [0x121410, 0x1F221A, 0x161812, 0x2C3024, 0xE9E8DF, 0xA9AC9A, 0xFF7A1A, 0x161812, 0xB8C26A]),
        VJTheme("temple", "Temple", [0x0E0B1A, 0x17132A, 0x130F24, 0x2A2445, 0xECE8F7, 0xA39DC0, 0xF2B33D, 0x1A1300, 0x8B6CFF]),
        VJTheme("cymatic", "Cymatic", [0x05141A, 0x0A2129, 0x071A21, 0x12333B, 0xE2F6F3, 0x8FB8B2, 0x3DF5D2, 0x03241E, 0xFF6FB5]),
        VJTheme("phosphor", "Phosphor", [0x0B0904, 0x140F06, 0x100C05, 0x3A2A10, 0xFFD08A, 0xC8913A, 0xFFB547, 0x0B0904, 0xFF7A3D]),
        VJTheme("rose", "Rose", [0x1A0710, 0x2A0F1C, 0x220A16, 0x3D1A28, 0xF6E9E3, 0xC7A3A8, 0xE8A87C, 0x1A0710, 0xE0608C]),
        VJTheme("ice", "Midnight Ice", [0x0A1020, 0x0E1730, 0x0B1328, 0x24345C, 0xEAF3FF, 0x9FB0CC, 0x9FD8FF, 0x06223A, 0x7C93FF]),
        VJTheme("lime", "Pad Lime", [0x141414, 0x1F1F1F, 0x191919, 0x2E2E2E, 0xF1F1EC, 0xA8A8A0, 0xC6F432, 0x141414, 0xFF8A3D]),
        VJTheme("daylight", "Daylight", [0xE9E6DF, 0xFFFFFF, 0xF6F4EF, 0xD3CEC3, 0x1B1B1F, 0x5E5C57, 0xC2321D, 0xFFFFFF, 0x2A5BE5]),
    ]

    public static func named(_ id: String) -> VJTheme { all.first { $0.id == id } ?? all[0] }
    public var isLight: Bool { id == "daylight" }
}

public extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

/// Layout numbers derived from the iPad's current window size. Covers iPad mini
/// (744 × 1133 pt), 11″ (834 × 1194 pt), 13″ (1032 × 1376 pt), Split View and Stage Manager windows.
public struct VJMetrics: Equatable, Sendable {
    public var size: CGSize = .init(width: 1194, height: 834)
    public var scale: CGFloat = 1

    public var portrait: Bool { size.height > size.width }
    public var narrow: Bool { size.width < 820 }
    public var wide: Bool { !portrait && size.width >= 1300 }
    public var dockLibrary: Bool { wide }
    public var showCue: Bool { !(portrait && narrow) }

    public func s(_ v: CGFloat) -> CGFloat { (v * scale).rounded() }
    public var railW: CGFloat { s(narrow ? 58 : 64) }
    public var topH: CGFloat { s(54) }
    public var monitorW: CGFloat { s(size.width >= 1300 ? 360 : (size.width >= 1150 ? 300 : 270)) }
    public var inspectorH: CGFloat { max(s(220), min(s(320), size.height * (portrait ? 0.26 : 0.32))) }
    public var cellW: CGFloat { s(narrow ? 72 : (size.width >= 1300 ? 92 : 80)) }
    public var cellH: CGFloat { s(narrow ? 78 : 88) }
    public var stripW: CGFloat { s(narrow ? 140 : 176) }
    public var libraryW: CGFloat { s(280) }
    public var cardW: CGFloat { s(narrow ? 250 : 290) }
    public var control: CGFloat { s(44) } // minimum touch target
    public var font: CGFloat { s(13) }

    /// Zoom applied to the whole interface: the user's choice (100 / 75 / 50 %), lowered further when the window is
    /// too small for the layout (a plug-in window, Split View, Stage Manager), so every control stays on screen.
    public static func zoom(user: Double, for size: CGSize) -> CGFloat {
        guard size.width > 1, size.height > 1 else { return 1 }
        let portrait = size.height > size.width
        let minW: CGFloat = portrait ? 620 : 960, minH: CGFloat = portrait ? 860 : 660
        let fit = min(1, size.width / minW, size.height / minH)
        return max(0.4, min(CGFloat(user > 0 ? user : 1), fit))
    }

    /// Interface size used when the user picks "Automatic".
    public static func autoScale(for size: CGSize) -> CGFloat {
        let shortSide = min(size.width, size.height), longSide = max(size.width, size.height)
        if shortSide < 760 { return 0.9 }       // iPad mini
        if longSide >= 1366 { return 1.08 }     // 13-inch
        return 1.0
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = VJTheme.all[0] }
private struct MetricsKey: EnvironmentKey { static let defaultValue = VJMetrics() }
private struct ZoomKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
private struct StoreRefKey: EnvironmentKey { static let defaultValue = WeakStore() }
/// A reference to the store that views can act on without observing it.
public struct WeakStore { weak var store: VJStore? }

public extension EnvironmentValues {
    var vjTheme: VJTheme { get { self[ThemeKey.self] } set { self[ThemeKey.self] = newValue } }
    var vjMetrics: VJMetrics { get { self[MetricsKey.self] } set { self[MetricsKey.self] = newValue } }
    /// Zoom the interface is drawn at (see VJMetrics.zoom); Metal monitors match their pixel size to it.
    var vjZoom: CGFloat { get { self[ZoomKey.self] } set { self[ZoomKey.self] = newValue } }
    var vjStoreRef: WeakStore { get { self[StoreRefKey.self] } set { self[StoreRefKey.self] = newValue } }
}
