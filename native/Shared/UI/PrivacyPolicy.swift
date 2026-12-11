// Vektur VJ: DMT CYMATICS branding, contact details and the Dream Music Temple privacy policy (the contact details and
// policy text are the ones Vektur Drum and Vektur Modular use: Vektur Drum app/Shared/PrivacyPolicy.swift, 0.9.5).
// The policy is readable in the app with no network; the live copy is at DMTContact.privacyPolicyURL.
//
// What Vektur VJ itself does with data (checked against the code, Dec 2026): no accounts, analytics, advertising,
// tracking or third-party SDKs, and no internet connections. The microphone (when chosen as the audio input) is
// analysed on the device to drive the visuals and is only recorded when you press REC; the camera is used only as a
// live video source; the local network only receives OSC control messages when you switch OSC on; Photos is used only
// through the system photo picker (only items the user picks are received) and
// to save a recording when you choose Save Video. Sets, banks, presets and recordings stay on the device (and in the
// app's App Group) unless you export or share them.
import Foundation

enum DMTContact {
    static let email = "dmtcymatics@humanoid.net"
    static let website = "dreammusictemple.github.io"
    static let websiteURL = URL(string: "https://dreammusictemple.github.io/")!
    static let enquiriesURL = URL(string: "mailto:dmtcymatics@humanoid.net?subject=Vektur%20VJ")!
    static let privacyPolicyURL = URL(string: "https://dreammusictemple.github.io/privacy")!
    static let policyEffective = "4 December 2026"
    /// What Vektur VJ itself does with data (the product-specific notice the policy refers to).
    static let vjSummary = "Vektur VJ works entirely on your device. It has no accounts, no analytics, no advertising and no tracking, and it does not connect to the internet. The microphone, when you choose it as the audio input, is analysed on your device to drive the visuals and is only recorded when you press REC. The camera is used only as a live video source, the local network only to receive OSC control messages when you switch OSC on, and Photos only to save a recording when you choose Save Video. When you import from Photos, Apple's photo picker shows your library and Vektur VJ receives only the photos or videos you choose — it never sees the rest of your library and asks for no Photos permission; a chosen item is copied into the app to use as a source and stays on your device. Bluetooth is used only when you open Settings → Bluetooth MIDI, to connect MIDI keyboards and pad controllers you choose; nothing is sent anywhere else. Your sets, banks, presets and recordings stay on your device unless you export or share them."
}

enum PrivacyPolicyText {
    struct Section { let title: String; let paragraphs: [String] }
    static let email = DMTContact.email
    static let sections: [Section] = [
        Section(title: "1. Introduction", paragraphs: [
            "Dream Music Temple, operating under the creative brand DMT CYMATICS (“we”, “us”, or “our”), develops music production applications, audio instruments, sound-design tools, synthesizers, and related digital products.",
            "We respect your privacy and are committed to protecting personal information. This Privacy Policy explains how information may be handled when you use our websites, iOS and iPadOS applications, and related services.",
            "This policy applies to our Vektur applications and other products published by Dream Music Temple, subject to any additional product-specific privacy notices.",
        ]),
        Section(title: "2. Information We Collect", paragraphs: [
            "Our music applications are designed primarily to provide music creation and sound-design functionality.",
            "Depending on the specific application and its features, information may include:",
            "• Information you voluntarily provide, such as your name, email address, app details, device information, screenshots, or other information when contacting technical support.",
            "• User-created content, including presets, projects, MIDI data, samples, audio recordings, and other content created or imported into an application.",
            "• Technical and diagnostic information, including device or app information, crash reports, performance diagnostics, or usage information, if these features are enabled in the application or its integrated services.",
            "• Purchase information processed by Apple or other authorized storefronts. We do not receive or store your complete payment card details.",
            "We do not intentionally request personal information that is unnecessary for the operation or support of our products.",
        ]),
        Section(title: "3. Audio, Projects, Presets, and Files", paragraphs: [
            "User-created music, audio recordings, presets, MIDI data, and project files are used to provide the functionality of our music applications.",
            "Where an application operates locally on your device, this content remains on your device unless you choose to export, share, transfer, or otherwise transmit it.",
            "If an application includes cloud-based features, online sharing, or other network functionality, the handling of content will depend on that feature and will be explained in the relevant product-specific notice.",
        ]),
        Section(title: "4. How Information Is Used", paragraphs: [
            "Information may be used to:",
            "• Provide and maintain our applications and services.",
            "• Respond to technical support enquiries.",
            "• Investigate crashes, errors, and performance problems where diagnostic information is available.",
            "• Process or verify purchases through authorized storefronts.",
            "• Improve application stability, usability, and functionality.",
            "• Comply with applicable legal obligations.",
            "We do not sell personal information to third parties.",
        ]),
        Section(title: "5. Third-Party Services", paragraphs: [
            "Our applications and website may rely on third-party services, including:",
            "• Apple App Store and related Apple services.",
            "• Website hosting providers.",
            "• Payment and digital product storefronts.",
            "• Diagnostic, analytics, or technical services where incorporated into a particular product.",
            "These providers may process information under their own privacy policies and terms.",
            "We do not authorize third parties to use personal information for purposes inconsistent with this Privacy Policy.",
        ]),
        Section(title: "6. Data Retention and Deletion", paragraphs: [
            "We retain personal information only for as long as reasonably necessary for the purpose for which it was provided, including technical support, security, legal, or accounting requirements.",
            "Support emails may be retained for the period needed to resolve an issue and maintain relevant support records.",
            "User-created files stored locally within an application can generally be removed by deleting the relevant files or uninstalling the application, subject to the operating system’s storage and backup behavior.",
            "Where personal information is held by us, you may request its deletion by contacting: \(email)",
            "Some information may need to be retained where required by law or legitimate record-keeping obligations. Information held by Apple or another third-party provider may need to be managed directly through that provider.",
        ]),
        Section(title: "7. Your Privacy Choices and Rights", paragraphs: [
            "Depending on your location and applicable law, you may have rights to:",
            "• Request access to personal information we hold about you.",
            "• Request correction of inaccurate information.",
            "• Request deletion of personal information.",
            "• Object to or restrict certain processing.",
            "• Withdraw consent where processing is based on consent.",
            "To exercise these rights, contact \(email).",
            "You may also manage device permissions through your Apple device’s Settings. Where an application uses optional data collection or tracking, appropriate controls will be provided as required.",
        ]),
        Section(title: "8. Children’s Privacy", paragraphs: [
            "Our applications are not specifically designed to collect personal information from children.",
            "We do not knowingly collect personal information from children without appropriate authorization where required by applicable law. If you believe a child has provided personal information to us, please contact us so that we can review the matter and take appropriate action.",
        ]),
        Section(title: "9. Security", paragraphs: [
            "We take reasonable technical and organizational measures to protect information under our control.",
            "However, no electronic transmission or storage system can be guaranteed to be completely secure.",
        ]),
        Section(title: "10. International Processing", paragraphs: [
            "Depending on the services used, information may be processed in countries other than the country in which you reside. Third-party providers are responsible for their own processing practices, subject to applicable legal requirements.",
        ]),
        Section(title: "11. Changes to This Privacy Policy", paragraphs: [
            "We may update this Privacy Policy when our applications, services, or legal obligations change.",
            "The latest version will be published on our official website, with the revised effective date shown above.",
        ]),
        Section(title: "12. Contact", paragraphs: [
            "Dream Music Temple / DMT CYMATICS",
            "Email: \(email)",
            "Website: https://dreammusictemple.github.io/",
        ]),
    ]
}
