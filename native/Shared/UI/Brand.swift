import SwiftUI
import UIKit

/// The DMT CYMATICS logo (Resources/DMTLogo.png, the same artwork as Vektur Drum), decoded once and shared.
enum DMTBrand {
    // a loose PNG in the framework: loaded directly (UIImage(named:in:) first searches for an asset catalog and logs a miss)
    static let logo: UIImage? = Bundle(for: VJStore.self).path(forResource: "DMTLogo", ofType: "png").flatMap { UIImage(contentsOfFile: $0) }
}

/// Top-left of the top bar: the DMT CYMATICS logo. Tapping it opens About.
struct DMTLogoButton: View {
    let size: CGFloat
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Group {
                if let img = DMTBrand.logo { Image(uiImage: img).resizable().interpolation(.high).scaledToFit() }
                else { Circle().fill(Color.purple.opacity(0.6)) }
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("DMT CYMATICS — About Vektur VJ")
    }
}

/// About: logo, version, who makes it, contact, website and the privacy policy (live link and the full text).
struct AboutView: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return b.isEmpty ? v : "\(v) (\(b))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Spacer()
                    if let img = DMTBrand.logo {
                        Image(uiImage: img).resizable().interpolation(.high).scaledToFit().frame(width: 150, height: 150)
                            .accessibilityLabel("DMT CYMATICS logo")
                    }
                    Spacer()
                }
                Text("VEKTUR VJ").font(.system(size: 20, weight: .bold)).kerning(5).foregroundStyle(theme.text)
                Text("Audio-reactive visual synthesiser · Version \(version)\(store.mode == .plugin ? " · AUv3 plug-in" : "")")
                    .font(.system(size: 14)).foregroundStyle(theme.muted)
                (Text("Vektur VJ is created by ") + Text("DMT CYMATICS — Dream Music Temple").bold() + Text("."))
                    .font(.system(size: 14)).foregroundStyle(theme.text)
                row("Bug reports or questions:", DMTContact.email, DMTContact.enquiriesURL, hint: "Writes an email to Vektur VJ support")
                row("Website:", DMTContact.website, DMTContact.websiteURL, hint: "Opens the Dream Music Temple website")
                row("Privacy policy:", "dreammusictemple.github.io/privacy", DMTContact.privacyPolicyURL, hint: "Opens the privacy policy online")
                Text(DMTContact.vjSummary).font(.system(size: 13)).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
                NavigationLink { PrivacyPolicyView() } label: {
                    Label("Read the full privacy policy in the app", systemImage: "hand.raised")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.text)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 12)
                        .background(RoundedRectangle(cornerRadius: 8).fill(theme.panel2))
                }
                .buttonStyle(.plain)
                Text("© 2026 DMT CYMATICS / Dream Music Temple. All rights reserved.")
                    .font(.system(size: 12)).foregroundStyle(theme.muted).textSelection(.enabled)
            }
            .padding(22)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(theme.panel)
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }

    private func row(_ label: String, _ text: String, _ url: URL, hint: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                Text(label).font(.system(size: 14)).foregroundStyle(theme.muted)
                Link(text, destination: url).font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.accent).accessibilityHint(hint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.system(size: 14)).foregroundStyle(theme.muted)
                Link(text, destination: url).font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.accent).accessibilityHint(hint)
            }
        }
    }
}

/// The Dream Music Temple privacy policy, readable offline (same text as the live page).
struct PrivacyPolicyView: View {
    @Environment(\.vjTheme) var theme
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Text("Effective \(DMTContact.policyEffective)").font(.system(size: 12)).foregroundStyle(theme.muted)
                Link("Open the live policy: dreammusictemple.github.io/privacy", destination: DMTContact.privacyPolicyURL)
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.accent)
                ForEach(PrivacyPolicyText.sections, id: \.title) { s in
                    Text(s.title).font(.system(size: 15, weight: .bold)).foregroundStyle(theme.text).padding(.top, 6)
                    ForEach(s.paragraphs, id: \.self) { p in
                        Text(p).font(.system(size: 13)).foregroundStyle(theme.text).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(theme.panel)
        .navigationTitle("Privacy policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A small isometric die (top, left and right faces with pips), drawn rather than an SF Symbol so it reads as a cube.
struct DiceCubeIcon: View {
    var color: Color
    var pips: Color
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let top = CGPoint(x: w * 0.5, y: h * 0.06), l = CGPoint(x: w * 0.08, y: h * 0.28), r = CGPoint(x: w * 0.92, y: h * 0.28)
            let c = CGPoint(x: w * 0.5, y: h * 0.5), bl = CGPoint(x: w * 0.08, y: h * 0.74), br = CGPoint(x: w * 0.92, y: h * 0.74)
            let bottom = CGPoint(x: w * 0.5, y: h * 0.96)
            func face(_ pts: [CGPoint]) -> Path { var p = Path(); p.addLines(pts); p.closeSubpath(); return p }
            let lw = max(1, w * 0.06)
            ctx.fill(face([top, r, c, l]), with: .color(color.opacity(0.28)))
            ctx.fill(face([l, c, bottom, bl]), with: .color(color.opacity(0.14)))
            ctx.fill(face([c, r, br, bottom]), with: .color(color.opacity(0.06)))
            for f in [[top, r, c, l], [l, c, bottom, bl], [c, r, br, bottom]] {
                ctx.stroke(face(f), with: .color(color), style: StrokeStyle(lineWidth: lw, lineJoin: .round))
            }
            func dot(_ p: CGPoint) { let d = w * 0.12; ctx.fill(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(pips)) }
            dot(CGPoint(x: w * 0.5, y: h * 0.28))                                    // top: 1
            dot(CGPoint(x: w * 0.2, y: h * 0.45)); dot(CGPoint(x: w * 0.38, y: h * 0.76))   // left: 2
            dot(CGPoint(x: w * 0.62, y: h * 0.45)); dot(CGPoint(x: w * 0.71, y: h * 0.62)); dot(CGPoint(x: w * 0.8, y: h * 0.79))   // right: 3
        }
        .accessibilityHidden(true)
    }
}

/// Interface zoom (bottom of the rail): a menu that opens upwards with 100 %, 75 % and 50 %.
struct ZoomDropUp: View {
    @EnvironmentObject var store: VJStore
    @Environment(\.vjTheme) var theme
    @Environment(\.vjMetrics) var m
    var body: some View {
        PopMenu {
            // listed bottom-up, so 100 % sits next to the button when the menu opens upwards
            ForEach([0.5, 0.75, 1.0], id: \.self) { z in
                Button { store.prefs.uiZoom = z } label: {
                    if store.prefs.uiZoom == z { Label("\(Int(z * 100)) %", systemImage: "checkmark") } else { Text("\(Int(z * 100)) %") }
                }
            }
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "plus.magnifyingglass").font(.system(size: m.s(14)))
                Text("\(Int(store.prefs.uiZoom * 100))%").font(.system(size: m.s(10), weight: .semibold, design: .monospaced))
            }
            .frame(maxWidth: .infinity, minHeight: m.s(44))
            .foregroundStyle(store.prefs.uiZoom < 1 ? theme.accent : theme.muted)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(theme.line))
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Interface zoom")
        .accessibilityValue("\(Int(store.prefs.uiZoom * 100)) percent")
    }
}
