# Vektur VJ

**Enquiries & support:** [DMTcymatics@humanoid.net](mailto:DMTcymatics@humanoid.net)

Live, audio-reactive video mixing for iPad. Developed by **Dream Music Temple** · presets by **DMT Cymatics**.

The release is a native iPad app with an AUv3 plug-in. The repository also holds an internal test harness:

| | What it is | Status |
|---|---|---|
| `native/` | **The product**: iPad app (Swift, SwiftUI, Metal) + AUv3 audio-effect extension, with a Rust analysis core and a C++ realtime layer | Complete source. Rust and C++ parts are built and unit-tested; the Swift/Metal parts need a first build in Xcode on a Mac (see *Build status*) |
| `web/vecta-vj.html` | Internal development harness (same model and shaders) used for automated rendering tests. **Not shipped** | Development only |

Sets are plain JSON, shared between the app and the plug-in.

---

## Layout

Designed to read differently from Resolume while keeping the clip-grid workflow:

- **Top bar** – library toggle, **▶ Scenes** (master scene player), tempo (−/+, TAP, SYNC: internal / follow audio / host / track), beat dots, audio level, settings.
- **Track timeline** (above the grid) – imported song waveform with bar grid, scene blocks, loop region and playhead.
- **Left rail → Library drawer** – Sources, Effects, **Banks** (VJ Artist + user banks of clips, media, shaders, code scripts), Presets (DMT Cymatics), **Code** (Code Lab shaders, audio modifiers, node patches), Files. Docks as a column on 13″ landscape, slides over on smaller screens.
- **Centre** – clip matrix: *scenes* across the top, layers down the side (highest layer on top), **layer controls on the right** of each row (opacity, M, S, blend, crossfader side, SEQ, stop). Each scene header shows its name and length in bars; **+ Scene** adds scenes up to 32.
- **Right column** – Output monitor, Cue monitor with GO, crossfader, master, hold-pads (Strobe, Freeze, Reverse, Blackout, Pulsate — quarter-beat 20% zoom, Warp — random psychedelic warp with chromatic aberration).
- **Bottom inspector** – tabs *Clip · Layer · Master · Audio React*; parameters appear as horizontally scrolling **effect cards**. Master holds the 8 **macros**; Audio React holds your **modifiers**.
- **Code Lab / modifier / patch editors** open docked at half height, so the output and grid stay live while you edit; drag up for full screen.
- **Portrait** – monitors move to the top, grid and inspector below. iPad mini portrait hides the cue monitor.

Every iPad size is handled from the live window size (so Split View and Stage Manager windows work too). Settings → *Interface size* offers Automatic / Compact (mini) / Standard / Large (13″).

**Colour schemes** (Settings, listed by name): Console (default, olive/orange), Temple, Cymatic, Phosphor, Rose, Midnight Ice, Pad Lime, Daylight.

**User guide** (Settings → User guide): 18 expandable chapters covering the app's purpose, hierarchy, interface, every source and effect, audio reactivity, the Code Lab languages with examples, the expression language, patches, control, AUv3 and troubleshooting. The same text is in `docs/USER_GUIDE.md`.

**Multi-touch**: every slider tracks its own finger, so you can move the crossfader, a layer opacity and an effect parameter at once; the hold-pads work alongside. Tap a clip to play it, hold to cue it, double-tap a slider to reset it, and spin the jog wheel to scratch.

## Features

| Area | Included |
|---|---|
| Mixing | Up to 16 layers × 32 scenes (8 to start, **+ Scene** adds more); 8 blend modes (Normal, Add, Screen, Multiply, Lighten, Darken, Difference, Overlay); A/B crossfader with per-layer side; mute/solo; autopilot (next clip every 1–8 bars); scene triggering |
| Playback | Forward / reverse / speed (−4…4×), scratch wheel, restart; Freeze and Reverse pads. The app **starts silent**: choose a track, microphone or the demo beat when you're ready |
| Clip grid | **■** on a playing clip stops just that clip. **Hold** any slot: Cue, Play / Stop, Copy, Cut, Paste, Duplicate, Rename, Save to a bank, Delete (empty slot: Paste, Load a source, From a bank, Import a file). **Hold + drag** a clip onto another slot: Replace, Swap or Copy (empty slot: Move or Copy) |
| Synth | **Vektur Spectra**, a built-in subtractive synthesiser whose sound drives every audio-reactive visual: 2 band-limited oscillators (saw, square, pulse, triangle, sine, morph; PWM, hard sync, unison ×7 with detune and spread, ring mod), sub and noise (white, pink, digital, metallic), 12 filters (LP/HP/BP 12–36 dB, notch, comb, ladder, SEM, acid) with drive and saturation, amp / filter / looping mod envelopes, poly / mono / legato / drone with glide and sustain, 3 LFOs (10 shapes, tempo sync, fade, retrigger), an 8-slot mod matrix with curves (27 sources incl. aftertouch, CCs and the app's audio analysis; 27 destinations), XY pad, Morph / Space / Energy / Movement macros (host-automatable in the plug-in), on-screen keyboard with hold, bend and mod strips, MIDI input, an **arpeggiator** (7 patterns, octaves, swing, latch, tempo-locked), an **A/B/C/D morph pad** blending four stored sounds, **chorus / phaser / delay / reverb**, and a **Visual link** (the synth's envelopes, LFOs, notes, velocity, cutoff, resonance, level, XY and macros — plus bass, mid, high, transient, pitch and new spectral brightness / change features — routed to scale, rotation, complexity, colour, glow, distortion, particles, camera, vertical position, morph and the master hue / saturation / brightness / crossfader / speed, and in every ~ button; 8 synth-linked presets pairing a sound, its routes and a visual, plus your own saved with the set), and **16 factory sounds plus 16 preset slots of your own** saved with the set, with export / import of preset files. Same engine in C++ (app and AUv3, mixed into the host track) and an AudioWorklet port (web), tested against each other — see docs/SPECTRA.md |
| Drum machine | **Vektur Pulse**, a six-track drum synth (kick, snare, closed / open hat, clap, tom, rim, bell) in a hardware-style panel: rubber pads that play and record, an illuminated 16-step sequencer with per-step velocity, pan, pitch and ratchet (×1–4), per-track length (1–16) and division (straight, triplet, dotted), swing, 8 patterns (1, 2 or 4 bars) looped or chained, per-track bit crush, sample-rate reduction, delay and reverb sends and a bipolar bend dial with a bend rate, master warmth, synced ping-pong delay and reverb. Runs inside the synth's engine (no extra audio node or thread), follows the app / host tempo, plays from MIDI channel 10, and drives the visuals as Visual link signals. per-step **crush, delay, reverb and chance (probability)** dials, **WAV / FLAC samples on any track** (touch and hold the track name; the sample's name replaces Kick, Snare…; saved in the set), **16 factory kits with grooves plus 16 slots of your own** (kit + patterns + chain) saved with the set, with export / import of preset files — see docs/PULSE.md |
| Sources | **152 generators**. **Illustrated icon families** (each drawing in 6 styles — cartoon, illustrated, wireframe, neon, gold, woodcut — alone or as a tiled sticker sheet): *Nature & Animals* — Blossoms (rose, sakura, hibiscus, lotus, sunflower), Leaves & Plants, Waves & Water, Cats & Big Cats (tabby, tiger, lion), Wild Animals (panda, giraffe, gorilla), Tropical Birds (macaw, toucan, peacock, flamingo), Mantis & Insects · *Robots & Mechs* — Cute Robots, Battle Robots, Aloha Portrait, Robot Arms · *Retro Future & Studio* — Ray Guns, Sound System (dub stack, bass bin, speaker pyramid), Synths & Modular, Satellites · *Ancient Egypt* — Hieroglyph Wall, Egyptian Icons · Aztec Icons (in Maya & Aztec) · **Maya & Aztec family** (2D and 3D): Sun Stone (carved calendar in relief: stone, gold, jade, neon, ink; counter-rotating rings, day-sign chase), Sun Stone 3D (exploding ring layers), Rain God Mask 3D (turquoise mosaic, glowing eyes, beat-driven jaw), Codex Masks (rain god, sun emblem, warrior, triple skull, feather mask; colour, ink or blue-sketch looks), Step Pyramid 3D (day, sunset, neon night, equinox serpent shadow, gold; beat beams), Pyramid Glyph, Temple Frieze · **Cybernetic & Alien families** (each with several designs on a Variant control, 15 shared rendering styles — neon wireframe, monochrome / phosphor / electric-blue / white vector, magenta-cyan, RGB chromatic, holographic, solid shaded, point cloud, contour scan, liquid chrome, duotone print, skin, film grain — and backdrops: contour ripples, wire floor, synthwave, orbit ring): *Cybernetic Faces* — Wireframe Head, Male Head, Female Head, Face to Face, Face Morph, Head Orbit, Floating Heads, Android Head, Cyber Skull, Kaleido Faces · *Alien Intelligence* — Grey Alien, Alien Hologram, Alien Choir, Alien Eyes, Alien Mind · *UFOs & Spacecraft* — Flying Saucer (hover, ring drive, tractor beam, landscape, portal jump, energy discharge; tempo-locked warp-out), UFO Formation, Alien Craft · *Alien Worlds* — Alien Horizon, Dimensional Portal · *Vector Geometry* — Vector Solids (cube … tesseract), Vector Corridor, Math Sculpture (Möbius, impossible triangle…) · Kaleido Fractal 3D, Hyperbolic Tiling, Tentacle Field, Cell Division, Particle Swarm, Reaction-Diffusion (living Gray-Scott patterns), Iso Mosaic, Glyph Totem, Third Eye, Lantern Arch, Neon Coral, Circuit Flight 3D, Chrome Flow, Comet Rain, Chakana Float 3D, Chakana Field 3D, Glyph Carpet, Neon Drips, Spirit Lamps, Wire City 3D, Serpent Swirl 3D, Morph Shapes 3D, Morph Swarm 3D, Supershape 3D, City Flight 3D (skyscrapers / pyramids, curving and banking flight), Snakes 3D (slither, swim, coil, ouroboros), Mandala, Chladni Plate, Tunnel, Plasma, Beat Rings, Flower Lattice, Spiral, Starfield, Spectrum Bars, Oscilloscope, Voronoi Cells, Metaballs, Fractal Zoom, Julia Set, Interference, Warp Grid, Hex Pulse, **3D**: 3D Orb, 3D Torus Field, Synth Terrain, 3D Cube Field · Fire, Nebula Clouds, Lissajous, Polar Spectrum, LED Matrix, Metatron's Cube, Yantra, Water Caustics, Aurora, Truchet Flow · **Linescape** (audio lines that rise into mountains, pyramids or a city of buildings; camera height, turning flight path and helicopter-style banking) · **Tunnels**: Polygon Tunnel, Wormhole, Neon Ring Tunnel, Warp Speed, Data Tunnel · **38 more**: Sunburst Rays, Radar Sweep, Pulse Dot Grid, Lava Lamp, Spiral Galaxy, Vinyl Spin, Radial Equalizer, Waveform Ribbons, Moiré Circles, Wave Mesh, Flow Field, Kaleido Noise, Hypno Spiral, Neon Rain, Lightning, Gyroid 3D, Menger Sponge 3D, Infinite Pillars 3D, Ocean Waves, Sky Clouds, Constellations, Honeycomb Glow, Triangle Mosaic, Checker Floor, Retro Sun, Circuit Board, Plasma Orb, Rose Curves, Spirograph, Seed of Life, Golden Spiral, Bubbles, Smoke, Ink Marble, Glitch Bars, Barcode Stripes, Star Polygons, Concentric Squares — plus every Code Lab / ISF source; video files, images; **text** with 24 open-licence futuristic fonts (Orbitron, Audiowide, Michroma, Tektur, Zen Dots, Exo 2, Oxanium, Unbounded, Bungee, Bebas Neue, Teko, Righteous, Wallpoet, Megrim, Press Start 2P, VT323, Silkscreen…) **or your own imported fonts** (TTF / OTF / WOFF / WOFF2, saved inside the set), outline, glow, gradient and 11 animations including Typewriter, Decode and Lyrics (one line per beat/bar); **node patches**; native: built-in cameras and **USB capture cards / webcams** (iPadOS 17 UVC) |
| Effects (99) | **Scale** (shrink or enlarge a clip about its centre; transparent surround, stretch, move, beat pulse, tile) · **Cybernetic & Sci-Fi** (23): Wireframe, Triangulate, Point Cloud, Surface Grid, Vector Outline, Vertex Shake · Hologram, Vector CRT (phosphor persistence), RGB Separation, Data Fragment, Scan Distort, Cyber Flicker, Spectral Ghost, Radial Spin Warp · Portal Warp, Gravity Lens, Energy Field, Beam Warp, Biomorph, Xeno Interference, Energy Waves, Space Warp, Cosmic Trails · **Transform & Fulldome**: 360 Reorient, 360 View, Fulldome Master (domemaster for planetariums; 360°, wrapped or front-placed input; tilt, spin, mask), Flat to 360, Little Planet · Mutate, Pixel Sort, RGB Pulse, Palette Snap, Hue Cycle, Beat Stutter, Star Glints, Liquid Chrome, Grid Warp, Luma Bokeh, Thin Film, Tilt Shift, Wire Mesh · Transform & Distort (incl. **Position**: X / Y / Z, Orbit Size, Yaw / Pitch / Bank dials, Speed, loop or ping-pong motion) · Stylize & Glitch · Generative & Composite · **Processors · Image** (Edge Detect, Blur, Sharpen, Emboss, Bloom, Zoom/Directional Blur, Halftone, Dither, Toon, Film Grain, CRT, Trails, Luma Displace, Scanline Relief (Rutt-Etra), Chromatic Aberration) · **Processors · Colour & Key** · **Processors · Warp** · **Processors · Tunnel** (Tunnel Map, Droste Zoom, Vortex Tunnel) — plus every Code Lab / ISF effect. Apply to a clip, a layer, the master or a patch node; reorder, bypass, remove |
| Scenes | **▶ Scenes** plays scenes in order; each scene has a length in bars (1–64 presets, any 1–256). Layers with **SEQ** on follow (empty slot = previous clip keeps playing); SEQ off leaves a layer under manual control. **Hold ▶** toggles looping: by default the last scene loops back to the first; hold a scene header to set loop start / end / only this scene, rename, change length, insert or delete. Shortcuts: P play, L loop, T track |
| Track timeline | Import a song (WAV, MP3, FLAC, AIFF, M4A — or an MP4 / MOV video, whose audio is extracted): play / pause, **■ stop**, replace, remove. Loop modes: **whole track then repeat** (default), play once, a dragged section, or **in sync with scenes** — a scene range loops against a track section of the same length starting at any bar (e.g. Scenes 1–2 of 2 bars each with the track looping bars 5–8). Automatic **tempo + downbeat detection** (Rust, same algorithm in the web build), waveform, bar grid and scene blocks. Tap to seek, drag to loop a section (snapped to bars), tap a scene block to loop that scene, double-tap to clear. ÷2 / ×2 and downbeat nudge fix tempo-octave mistakes; **Fit scenes** sizes scenes to the song. While the track plays, scenes follow the song position |
| **Code Lab** (live coding) | Write sources and effects in **Shadertoy-style GLSL** (`mainImage`, iTime, iResolution, iChannel0–3…) or **ISF** (Drambo, VDMX, isf.video, Synesthesia). Live recompiles while you type; a version with errors never replaces the one on screen. Error lines marked in the gutter. Controls from `uniform float uAmount; // min, max, default`. Transport and audio uniforms in every shader: iBPM, iBeat, iBar, iBeatPhase, iBarPhase, iLow, iMid, iHigh, iLevel, iKick, iPitch. Channels: Input, Audio (spectrum + waveform texture), Feedback (previous frame), Noise. 10 templates, ISF examples, import/export `.fs` `.glsl`, inline code card in the Inspector, and **Export FFGL** (C++ plug-in source for Resolume, builds against the FFGL SDK). ISF: float, long, bool, event, color, point2D, image, audio, audioFFT inputs; IMG_* macros; multi-pass PASSES with TARGET / PERSISTENT |
| Audio-reactive | Tap **~** beside any parameter: Low, Mid, High, Level, Beat, LFO, **Pitch**, then your own **modifiers**. Hold **~** to build a new modifier for that parameter. Modifier types: **envelope follower**, **beat envelope**, **synced LFO**, **step sequencer** (16 steps, glide), **pitch tracker** (YIN), **expression** (`low * (1 - phase) + kick * 0.5`); each with smooth, curve, min, max and invert |
| Node patches | A **Patch** clip routes Source → Effect → Mix (8 blend modes) → Out, with **Feedback** nodes for loops and **Layer input** nodes that pull in another layer. Loops without a Feedback node are refused when you connect. Every node parameter can be modulated, MIDI-mapped and put on a macro |
| Audio analysis | FFT (2048), 3 bands, RMS, 64-band log spectrum, waveform, onset detection, BPM following, tap tempo, host tempo |
| Control | MIDI learn (CC → any slider, note → clip or scene), **16 macros** (each drives any parameter; AUv3-automatable), **MIDI clock** sync (Start / Stop / Continue / Song Position), OSC over UDP (native), keyboard shortcuts |
| Output | External display / projector / AirPlay full-screen output at 960×540 – 3840×2160, plus square 1024² / 2048² / 4096² for fulldome masters. **Advanced Output**: polygon slices for projection mapping, made straight from an SVG of the stage (every closed shape becomes a slice), drag corners on the Output monitor, input / output editing, per-slice and whole-map move / scale / rotate, additive overlaps for soft edges, VekturOutputMap XML export / import and a desktop `tools/svg2slices.js` script. **Floating output** window over the app (move, resize, full screen) on iPad; **Output window** (Stage Manager / Split View, resizable, full screen; the sound keeps playing) |
| Banks & media | Import WAV, MP3, FLAC, AIFF, M4A, MOV, MP4, M4V, JPEG, PNG, HEIC, animated GIF and .fs/.isf/.glsl/.frag; files are sorted into Audio, Video, Images & GIFs, Shaders. **VJ Artist banks** (built-in DMT Cymatics + imported artist packs) and **user banks** hold clips, media, shaders and code scripts; create, rename, re-categorise, move items between banks, **export / import .vjbank** (ZIP with the media; opens in both builds and from the Files app) |
| Files | Autosave (media clips keep their files), export/import compositions, DMT Cymatics preset bank (24 presets in two packs; four bring their own Code Lab GLSL) |
| SVG | Load .svg files as clips: **stroke animation** along the paths (Draw on, Travelling dash, Pulse, Static) with Cycle, Stagger, Width, Glow, Fill, Dash, Reveal, audio width; **masking** (mask / inverted, feather, one-tap Use as mask → Multiply). Own parser in both builds (paths with every command and arcs, basic shapes, transforms, styles and CSS classes) |
| Library | **Find** boxes at the top of the Sources and Effects lists (name or category, multi-word, Return loads the first match) |

## AUv3: audio from other apps drives the visuals

`VectaVJAU` is an **AUv3 Music Effect** (`aumf`, manufacturer `DMTp`, subtype `vcvj`).

1. In AUM, Loopy Pro, Cubasis, Logic Pro for iPad or any AUv3 host, insert **Vektur VJ** on a channel, bus or send carrying the audio you want to visualise. That audio can come from other AUv3 instruments and effects.
2. Audio passes through unchanged (the *Audio Level* parameter can lower it). A mono mix is copied by the C++ render kernel into a lock-free ring buffer and analysed by the Rust core every frame.
3. The full Vektur VJ interface runs inside the plug-in window. **Tempo sync = Host** follows the host's tempo and beat position; with ▶ Scenes running, scenes follow the host's song position, so looping a region in the host loops the matching scenes.
4. **Automatable parameters**: Crossfader, Master, Scene (0–32), Blackout, Strobe, Audio Level, Layer 1–8 Opacity, **Macro 1–8**. Host MIDI can be routed to the plug-in for MIDI learn, and host **MIDI clock** drives the tempo in MIDI sync. The whole set is saved inside the host project.
5. **Audio bridge**: every running plug-in instance also publishes its analysis to shared memory in the App Group. In the standalone app, choose *Audio input → Vektur VJ plug-in (AUv3 bridge)* to run your show full-screen (and on a projector) while the music runs in your AUv3 host.

## Architecture

```
web/vecta-vj.html            internal test harness (not shipped): WebGL2 renderer used for reference renders and tests
web/*.js                     tempo, features, text, modifiers, codelab, patch, guide (inlined by tools/build_web.py)

native/
  VectaVJ.xcodeproj          ready to open (generated by tools/xcodeproj.py; project.yml is the XcodeGen equivalent)
  VectaCore/  (Rust)         FFT, bands, onset/beat/BPM, tempo clock, YIN pitch, modulation, GLSL → Metal translator
    include/vecta_core.h     C ABI used by Swift
    build-ios.sh             builds VectaCore.xcframework (the Xcode project runs it automatically when needed)
    tests/msl_cpu/           runs translated Metal on the CPU and compares with WebGL reference renders
  Shared/     (framework)
    DSP/  (C++)              lock-free SPSC ring, AUv3 render kernel (passthrough, downmix, MIDI + MIDI clock capture,
                             host tempo, parameters incl. macros), shared-memory bridge
    CBridge/                 module map exposing the C/C++ headers to Swift
    Model/                   Composition / Layer / Clip / Effect / Patch / Modifier (Codable, web-compatible), Library,
                             ISF + Shadertoy parsing, generated: shader library, templates, fonts, user guide
    Engine/                  Renderer (Metal), MetalShaderHost (Code Lab shaders), Shaders(.generated).metal,
                             AudioCore, MediaManager (video, cameras/UVC, text), VJEngine (per-frame loop, modifiers)
    Store/                   VJStore (+Scenes, +Shaders: Code Lab & FFGL export, +Live: modifiers, macros, patches)
    Control/                 CoreMIDI input, MIDI clock, OSC server
    UI/                      SwiftUI: RootView, grid, monitors, inspector, library, Code Lab, modifier & patch editors,
                             settings, user guide, themes
    Resources/               24 OFL fonts + licences, CodeLab.js (FFGL exporter), PrivacyInfo.xcprivacy
  App/                       Standalone app: audio input (demo / mic / file / track / bridge), TrackPlayer, external display
  AUv3/                      AUAudioUnit subclass, Objective-C++ render block, view controller
tools/
  shaderlib.py               one shader source → WebGL GLSL, Metal and Swift library entries
  fonts.py                   fonts → app TTFs + web WOFF subsets + Swift list
  soundpresets.py            16 synth sounds + 16 drum kits with grooves → web and Swift (checked against the param specs)
  manual.py                  user guide → web, Swift and docs/USER_GUIDE.md
  codelab_native.js          Code Lab templates → Swift, exporter script → app bundle
  build_web.py               inlines everything into the single-file web build
  xcodeproj.py               writes native/VectaVJ.xcodeproj
  perf/bench.cpp             audio benchmark: callback cost at 64 / 128 / 256 frames, audio-thread allocation check
docs/                        USER_GUIDE.md, ROADMAP.md (live-coding engine), APP_REVIEW.md, SPECTRA.md, PULSE.md,
                             PERFORMANCE.md (audio engine audit, latency, before / after measurements)
.github/workflows/build.yml  CI: Rust + C++ + translator tests on Linux; Metal + full iPad build on macOS
```

**Code Lab on iPad (no compiling of app code).** Shader text is user content. VectaCore's own GLSL→Metal translator
(`glsl2msl.rs`: wraps the shader in a struct, threads textures through functions, maps GLSL built-ins, keeps the user's line
numbers) turns it into Metal Shading Language, and Apple's `MTLDevice.makeLibrary(source:)` builds it for the GPU, in the
background while you type. Nothing runs on the CPU, nothing is downloaded, and the last working version stays on
screen until the new one builds. Modifier expressions run on an interpreter. This is the Drambo-style workflow,
built from scratch: no Beepstreet code or assets. See `docs/APP_REVIEW.md`.

Per frame (main thread): drain the audio ring → Rust analysis → modifiers → host parameters, MIDI and MIDI clock → clip
clocks → one Metal command buffer (each active layer: source or patch → clip effects → layer effects → blend; master
chain; output; cue) → monitors present the result. Audio thread work is C/C++ only, with no allocation or locks.
Hardware MIDI for the synth and drums goes from the CoreMIDI thread straight to the engine's lock-free queue; the
plug-in applies host MIDI at each event's frame. **PANIC!** (top bar) stops every note and sound and restarts the audio
engine. See `docs/PERFORMANCE.md`.
Settings include the audio engine **sample rate** (44.1 / 48 / 96 kHz) and **latency** (Low / Balanced / Stable),
**Battery Saving**, **Don't Sleep**, **Background Audio**, **Enable MIDI Input**, **Enable MIDI Learn** and a searchable,
exportable **Parameter & MIDI CC list**.

## TestFlight from GitHub (no Mac needed)

`.github/workflows/testflight.yml` archives, signs and uploads the iPad app with its AUv3 on GitHub's **Xcode 27**
runner (`runs-on: xcode-27`). It stops unless the iOS SDK is 27 or later (`tools/ci/check_sdk.sh`).

| | |
|---|---|
| App | `com.dreammusictemple.vekturvj` |
| AUv3 extension | `com.dreammusictemple.vekturvj.auv3` |
| App Group | `group.com.dreammusictemple.vekturvj.shared` |
| Version / build | 1.0.0 / the workflow's run number |

1. Add the repository secrets listed at the top of `testflight.yml` (the same Admin App Store Connect API key as the
   other Dream Music Temple apps works).
2. In App Store Connect create the app: Apps → + → New App, iOS, bundle ID `com.dreammusictemple.vekturvj`, name
   *Vektur VJ*. If the bundle ID is not offered yet, run the workflow once (the archive registers it) and come back.
3. Actions → **TestFlight** → Run workflow (or push a tag `v1.0.0`). Compiler errors show as annotations on the run;
   logs and dSYMs are kept as run artifacts for 14 days.

`build.yml` compiles the same app unsigned on every push, so compile errors show up before an upload is attempted.

## Build (Mac with Xcode 27+)

```bash
curl https://sh.rustup.rs -sSf | sh          # once: Rust (builds the VectaCore xcframework)
open native/VectaVJ.xcodeproj
```

Then in Xcode:

1. Set your Team on the VectaVJ, VectaVJAU and VectaVJKit targets.
2. Create the App Group `group.com.dreammusictemple.vekturvj.shared` in your developer account (or change the identifier in `AudioCore.swift` and both `.entitlements` files).
3. Run the **VectaVJ** scheme on an iPad. The first build runs `VectaCore/build-ios.sh` (the VectaCore target) to make the Rust xcframework.
4. Open an AUv3 host to find *Dream Music Temple: Vektur VJ* under effects.

Alternatives: `cd native && xcodegen` regenerates the project from `project.yml`. `python3 tools/xcodeproj.py` regenerates
the committed project after adding files.

Tests that run anywhere:

```bash
cd native/VectaCore && cargo test                          # 19 tests: FFT, bands, BPM, tap, host sync, FFI, track tempo, YIN pitch, GLSL→Metal
cd native/VectaCore/tests/msl_cpu && python3 run.py         # translated Metal run on the CPU vs WebGL references (needs clang)
cd native/Shared/DSP/tests && c++ -std=c++17 -pthread -I.. ../VectaDSP.cpp ../Spectra.cpp dsp_tests.cpp -o t && ./t
cd native/Shared/DSP/tests && c++ -std=c++17 -O2 -pthread -I.. spectra_tests.cpp -o st && ./st   # Vektur Spectra: 341 checks
cd native/Shared/DSP/tests && c++ -std=c++17 -O2 -pthread -I.. drums_tests.cpp -o dt2 && ./dt2   # Vektur Pulse: 91 checks
sh tools/spectra_parity/run.sh                                        # synth: C++ vs JavaScript sample parity
```

## Build status

- **Test harness** (internal): all 152 generators and 99 effects compile and render; the 18 new illustrated generators (every Variant in all six styles, plus a tiled sheet each) were compiled from the generated Metal file and run on the CPU — 402 of 402 cases match the WebGL pixels; the 10 new face and Maya & Aztec generators were compiled from the generated Metal file and run on the CPU — 56 of 56 cases match the WebGL pixels; the 20 new generators (every Variant and the main styles) and 23 sci-fi effects were also compiled from the generated Metal file and run on the CPU — 209 of 209 cases match the WebGL pixels (with a precision-stable hash; the stock sine hash differs between any two GPUs in its last bits); SVG parsing, stroke animation, masks, slice triangulation, the mapped output, XML round trips, Find boxes and the 16 new presets are tested too. Functional tests pass for scenes, the track timeline, ISF/Drambo-style shaders, and save/load. They also pass for this round's features: every Code Lab template, controls, live coding that keeps the last good program, pasted Shadertoy code, FFGL export, expressions, modifiers driving parameters, YIN at 220 Hz, MIDI clock, macros, patches with feedback and cycle refusal, text typewriter and lyrics, and persistence.
- **FFGL export**: exported plug-ins build as real shared libraries against the FFGL SDK.
- **Rust core**: 22 unit tests pass. The GLSL→Metal translator's output was executed on the CPU for 15 shaders and matches WebGL's pixels.
- **C++ DSP**: builds with `-Wall -Wextra` and the tests pass, including MIDI clock passthrough and macro parameters.
- **Xcode project**: generated and structurally validated (all references resolve, every file in one group).
- **Swift / SwiftUI / Metal / AUv3**: written against the iOS 17 SDK but **not yet compiled**, because this environment has no Swift compiler or Xcode. Expect a short round of compiler fixes on the first build. The CI workflow on a macOS runner shows them, or you can send me the errors and I'll fix them.

## Not included (and why)

- **Syphon / Spout**: these are macOS and Windows only, so they don't exist on iPadOS. Use NDI or an external display instead.
- **NDI**: needs the NDI SDK (licensed from Vizrt) and a network-video send loop. Hook it onto `Renderer.display` once you have the SDK.
- **DMX** and **mesh / Bézier warping** of slices: not included. Advanced Output maps polygon slices (straight edges, affine per triangle) with additive soft overlaps; curved warping and DMX are possible later additions.
- **AUv3 effects hosted *inside* Vektur VJ**: Vektur VJ is itself the AUv3. Chain other AUv3 effects before or after it in your host.
- **Loading FFGL plug-ins on iPad**: FFGL plug-ins are desktop binaries. Vektur VJ exports FFGL *source* for desktop hosts; on iPad the same shader runs natively through Code Lab.
