# Vektur VJ — App Review notes

Notes for the App Store submission. Paste the short version into **App Review Information → Notes**.

## Short version (for the Notes field)

> Vektur VJ is a live video-mixing app for iPad with an AUv3 Audio Unit extension. The AUv3 analyses audio from the
> host to drive the visuals.
>
> Code Lab lets users write GPU fragment shaders (GLSL / ISF, a text format for visual effects). The shader text is user
> content. The app translates it to Metal Shading Language and builds it with Apple's public
> `MTLDevice.makeLibrary(source:)` API. It runs only on the GPU, inside the app's sandbox. The app never downloads,
> generates or runs executable CPU code. Custom audio "modifiers" are evaluated by a small built-in expression
> interpreter. "Export FFGL" writes C++ source text that the user can build on a desktop computer. Nothing is compiled
> or loaded on the iPad.
>
> To test: open the Code button on the left rail → New source (GLSL) → edit a number in the code. The output
> updates live.

## Guideline by guideline

| Guideline | How Vektur VJ complies |
|---|---|
| **2.5.2** Software must be self-contained; no downloading or executing code that changes functionality | All app functionality ships in the binary. Shaders are user-authored content, built by Apple's Metal API for the GPU (the documented runtime-compilation path). They cannot call system APIs, access files or the network, or change app features. Modifier expressions are interpreted (a fixed grammar of maths operators and functions). SVG files and VekturOutputMap XML are read as data by the app's own parser (shapes, colours and points only: scripts, links and embedded content in an SVG are ignored, and nothing is fetched). The FFGL exporter runs a script bundled in the app with JavaScriptCore, Apple's interpreter. Nothing is fetched from the network |
| **2.5.1** Public APIs only | Metal, MetalKit, AVFoundation, CoreMIDI, AudioToolbox / AUv3, CoreText, JavaScriptCore, Network (OSC). No private API |
| **2.5.4** Background audio | `UIBackgroundModes: audio`. Used while the app plays or analyses audio (standalone audio input and track playback) |
| **2.5.16 / 4.4** Extensions | The AUv3 (`aumf`) works as described: audio passes through, analysis drives the visuals, and the full interface runs in the plug-in view |
| **4.2** Minimum functionality | A full VJ application: clip grid, 131 generators, 99 effects, scenes, sequencer, SVG animation, projection mapping (Advanced Output), external display output, MIDI / OSC control |
| **5.1.1** Data collection and storage | No accounts, analytics, ads or tracking. Nothing leaves the device except what the user exports or shares. Recordings (● REC) are written to the app's own Documents/Recordings folder and only leave it through the share sheet the user opens |
| **5.1.1 (iv)** Permission strings | Camera (live video sources), microphone (audio reactivity), local network (OSC control), Photos add-only (saving a recording with Save Video) — each explains its use and is requested only when that feature is chosen |
| **Privacy manifest** | `PrivacyInfo.xcprivacy` in the app, the extension and the framework: no tracking, no collected data. Required-reason APIs: UserDefaults (CA92.1, 1C8F.1 — App Group shared settings) and system boot time (35F9.1 — elapsed time for tap tempo and MIDI clock) |
| **Export compliance** | `ITSAppUsesNonExemptEncryption = NO` (no encryption beyond what iOS provides) |
| **5.2** Intellectual property | Fonts are SIL Open Font License (licence texts bundled in the app). Shaders, presets and the GLSL→Metal translator are original. The Cybernetic & Alien generators (faces, the grey-alien archetype, saucers, craft, vector geometry) are procedural designs written for Vektur VJ, not copies of any character, film or artwork. The Maya & Aztec generators (sun stone, masks, pyramids, friezes) are likewise procedural, built from motifs of ancient Mesoamerican art (public-domain cultural heritage); they trace no modern illustration. The Drambo-*style* shader workflow (write GLSL, run it live) is a common technique and uses none of Beepstreet's code or assets. ISF is an open format, and FFGL is Resolume's open-source SDK. Trademarks of other companies appear only to describe compatibility ("imports ISF from Drambo, VDMX…") |
| **Files & document types** | Files come in only when the user picks them (document picker, Files app, AirDrop) and are copied into the app's own container. The app declares one exported type, `com.dreammusictemple.vekturvj.bank` (.vjbank, a ZIP), and opens it as Viewer/Owner. SVG and XML files are opened through the document picker. Audio, video and images are played with AVFoundation / ImageIO; nothing is downloaded |
| **Audio on launch** | The app starts silent; it plays sound only after the user picks a track, the demo beat or a file. The microphone is requested only when the user picks it |
| **1.2** User-generated content | Shaders and text stay on the user's device; there is no sharing feed, so moderation tools are not required |
| **iPad only** | `TARGETED_DEVICE_FAMILY = 2`; all four orientations, Split View and Stage Manager supported |

## Contact

Support and enquiries: **DMTcymatics@humanoid.net** (shown in the app under Settings → Enquiries & support and in the user guide's About chapter). Use it for App Store Connect → App Information → Support contact; App Store Connect also needs a **Support URL** — a simple page that lists this address works.

## Before submitting

- [ ] Build with the iOS 27 SDK or later: GitHub Actions → **TestFlight** (Xcode 27 runner; the team comes from the
      `APPLE_TEAM_ID` secret). On a Mac: set the Team on all three targets and archive the **VectaVJ** scheme.
- [ ] If the archive reports the App Group as missing, register `group.com.dreammusictemple.vekturvj.shared` under
      developer.apple.com → Identifiers → App Groups and add it to both App IDs (`…vekturvj`, `…vekturvj.auv3`).
- [ ] The privacy report (Organizer, or App Store Connect after upload) should list the three manifests.
- [ ] Screenshots at 13″ and 11″ iPad sizes (landscape is recommended: the Code Lab docked under the output is a good
      one).
- [ ] App Privacy questionnaire: "Data Not Collected".
- [ ] Age rating: 4+. If the questionnaire asks about user-generated content, note that it is not shared between users.
