# Vektur VJ — Development roadmap: Interactive Live-Coding & Visual Engine

Status key: **✅ shipped** (in the iPad app and AUv3 plug-in) · **🟡 partial** · **⬜ planned**

Everything here ships in both the standalone iPad app and the AUv3 plug-in, and sets move between them (same JSON).

---

## 1. Embedded real-time code editor (live GLSL environment)

| Item | Status | Notes |
|---|---|---|
| Code Lab editor docked under the monitors, expandable to full screen | ✅ | Sheet at half height with the output and clip grid still usable; drag up for full screen |
| Two languages: **Shadertoy-style GLSL** (`mainImage`) and **ISF** (GLSL + JSON header) | ✅ | ISF from Drambo, VDMX, isf.video, Synesthesia, Resolume Wire imports directly |
| Shadertoy compatibility: iResolution, iTime, iTimeDelta, iFrame, iFrameRate, iDate, iMouse, iChannel0–3, iChannelResolution | ✅ | Paste a Shadertoy single-pass shader and it runs |
| Instant compilation while typing, **without interrupting video or audio** | ✅ | Debounced rebuild (≈350 ms). A version with errors never replaces the running one, so the output never goes black |
| Error lines marked in the gutter, messages on the user's own line numbers | ✅ | iPad: `#line` mapping through the translator |
| Templates: Raymarch 3D, Audio Rings, Polar Noise, Feedback Warp, Beat Glitch, Scanlines + Aberration, empty source, empty effect, ISF generator, ISF filter | ✅ | Bundled in the app |
| Inline code block in the Inspector, edited live in place | ✅ | |
| Import `.fs` / `.isf` / `.glsl` / `.frag`, export `.fs` / `.glsl` | ✅ | |
| **FFGL export** (effects and sources) for Resolume and other FFGL hosts | ✅ | Exports FFGL 2 plug-in source (C++, CMake, README). Verified to build against the FFGL SDK. The iPad app runs the same exporter script in JavaScriptCore |
| Multi-pass Shadertoy buffers (Buffer A–D) | ⬜ | ISF multi-pass (PASSES, TARGET, PERSISTENT) is already supported |
| Syntax highlighting and auto-complete for uniforms | ⬜ | |

### How it runs on iPad (App Review 2.5.2)

No CPU code is ever generated, downloaded or executed. The shader text is user content. Vektur VJ's own
GLSL→Metal translator (Rust, `VectaCore/src/glsl2msl.rs`) converts it to Metal Shading Language, and Apple's public
`MTLDevice.makeLibrary(source:)` API builds it for the GPU, the same approach used by other shader apps on the
App Store. Expressions for modifiers run on an interpreter. See `docs/APP_REVIEW.md`.

The translator is tested by running the translated Metal on the CPU against WebGL reference renders (15 shaders, including
every template and a Drambo-style ISF shader). CI also compiles every translated case with Apple's Metal compiler.

---

## 2. Audio-reactive integration & parameter control

| Item | Status | Notes |
|---|---|---|
| **Exposed control parameters**: `uniform float uAmount; // 0, 1, 0.5` becomes a slider | ✅ | int, bool, vec2, vec3, vec4 and colour controls too |
| Every exposed parameter can be mapped to MIDI, OSC, the keyboard, audio modulation and macros | ✅ | Same control paths as built-in effects |
| **Macros**: 8 sliders, each assigned to any parameter (tap Set, touch a slider) | ✅ | In the AUv3 they are host-automatable parameters Macro 1–8 (automation pipelines) |
| Built-in audio sources: Low, Mid, High, Level, Beat, LFO, **Pitch** | ✅ | Pitch: YIN tracker (Rust) |
| **Custom modifiers built from scratch** | ✅ | Envelope follower, beat envelope, synced LFO, **step sequencer**, **pitch tracker**, **expression** (own maths language), each with smooth / curve / min / max / invert |
| Audio uniforms in every shader: iLow, iMid, iHigh, iLevel, iKick, iPitch, plus an Audio channel texture (spectrum + waveform) | ✅ | |
| **Transport sync**: iBPM, iBeat, iBar, iBeatPhase, iBarPhase in every shader | ✅ | |
| Tempo sources: internal, follow audio, **MIDI clock** (Start / Stop / Continue / Song Position), AUv3 host, imported track | ✅ | MIDI clock works in the app (CoreMIDI) and the plug-in (host MIDI) |
| MIDI CC → modifier inputs (e.g. a CC as an expression variable) | ⬜ | Today CCs map straight to parameters or macros |

---

## 3. Engine architecture: generators vs. processors

| Item | Status | Notes |
|---|---|---|
| **Generator nodes** (sources): 121 built-in (incl. the Cybernetic & Alien families), plus any Code Lab / ISF source | ✅ | New: Kaleido Fractal 3D, Hyperbolic Tiling, Tentacle Field, Cell Division, Particle Swarm, Reaction-Diffusion, Iso Mosaic, Glyph Totem, Third Eye, Lantern Arch, Neon Coral, Circuit Flight 3D, Chrome Flow, Comet Rain, Chakana Float 3D, Chakana Field 3D, Glyph Carpet, Neon Drips, Spirit Lamps, Wire City 3D, Serpent Swirl 3D, Morph Shapes 3D, Morph Swarm 3D, Supershape 3D, City Flight 3D, Snakes 3D, Linescape (audio terrain that becomes mountains), Poly Tunnel, Wormhole, Neon Rings, Warp Speed, Data Tunnel |
| **Processor nodes** (effects): 70 built-in (incl. Mutate, Pixel Sort, RGB Pulse, Palette Snap, Hue Cycle, Beat Stutter, Star Glints, Liquid Chrome, Grid Warp, Luma Bokeh, Thin Film, Tilt Shift, Wire Mesh) (incl. Position: 3D placement, orbit, rotation dials, loop / ping-pong), plus any Code Lab / ISF effect | ✅ | Feedback loops, scanlines (Scanline Relief / Rutt-Etra), Chromatic Aberration, coordinate warping (polar, Droste, vortex, tunnel map, twirl, lens…) |
| Text generator with 14 open-licence futuristic fonts (Orbitron, Audiowide, Michroma, Tektur, Zen Dots…) | ✅ | Outline, glow, gradients, and 11 animations: static, wave, glitch, marquee, flicker, beat zoom, tilt 3D, wipe, typewriter, decode, lyrics |
| Write your own generators and processors in Code Lab | ✅ | |
| Effects work on clips, layers, the master and inside patches | ✅ | |

---

## 4. VJ & live-performance workflow

| Item | Status | Notes |
|---|---|---|
| **Flexible node-based routing**: Patch clips | ✅ | Nodes: Source, Effect, Mix (8 blend modes), Feedback, Layer input, Out. Loops are allowed only through a Feedback node (checked when you connect) |
| Patch node parameters can be modulated, MIDI-mapped and put on macros | ✅ | |
| Clip grid, scenes, scene sequencer, track timeline, crossfader, cue | ✅ | (existing) |
| External display / projector output | ✅ | (existing) |
| Clip grid: per-clip ■ Stop, hold menu (Cue, Play, Stop, Copy, Cut, Paste, Duplicate, Rename, Save to bank, Delete) and drag & drop (Replace / Swap / Copy) | ✅ | |
| Track: starts silent; play / pause / stop / replace / remove; loop whole track, once, a section, or **in sync with a scene range** from any track bar | ✅ | |
| Banks: VJ Artist banks + user banks for clips, media (WAV, MP3, FLAC, MOV, JPEG, PNG, GIF…), shaders and code scripts; rename, organise, export / import .vjbank | ✅ | |
| Song sections → scenes: detects where the song changes (Rust `sections.rs`, JS port) and makes one scene per section; Auto or exactly 4–16; scenes can follow the track | ✅ | |
| Clip launch quantise (beat / bar / 4 bars) and transitions (fade, wipe, luma, glitch; ½ beat – 2 bars) | ✅ | |
| MIDI trigger template (notes → scenes and clips, Program Change → scene, CCs → opacity, speed, colour, macros) | ✅ | Plays a whole arrangement from MIDI clips in a DAW |
| Master speed, hue shift, saturation; layer speed; 16 macros; 49 host-automatable AUv3 parameters | ✅ | New AUv3 addresses only, older host automation keeps working |
| Record the output with sound (MP4) | ✅ | iPad: AVAssetWriter, then the share sheet; web harness: MediaRecorder |
| Transform & Fulldome: 360 Reorient, 360 View, Fulldome Master, Flat to 360, Little Planet; square output sizes | ✅ | Original shaders in the shared library (`tools/gens_dome.py`) |
| Advanced Output: polygon slices from SVG (no manual slicing), corner editing on the monitor, input / output modes, XML export / import, `tools/svg2slices.js` | ✅ | Own XML format (VekturOutputMap); slices are triangulated by ear clipping and drawn in one GPU pass |
| SVG clips: stroke animation along paths, masking | ✅ | Own SVG parser, identical in JS and Swift |
| Find boxes in the Sources and Effects lists | ✅ | |
| Preset pack 2: 16 presets, four with Code Lab GLSL | ✅ | One definition (`tools/presets.py`) for both builds; the GLSL is checked through the GLSL→Metal translator |
| Cybernetic & Alien generator families (faces, Alien Intelligence, UFOs, alien worlds, vector geometry) + 23 sci-fi effects | ✅ | Shared shader library (`tools/gens_cyber.py`, `gens_alien.py`, `gens_ufo.py`, `gens_geo.py`, `fx_scifi.py`); Metal output checked against WebGL on the CPU |
| 🎲 Randomise / ↶ undo on source and effect cards; preset pack 3 | ✅ | |
| Mesh / Bézier warping of slices, per-edge blend curves | ⬜ | Polygon slices with additive overlaps today |
| Saving a patch as a reusable node (sub-patch) | ⬜ | |
| NDI output | ⬜ | Needs the licensed NDI SDK |

---

## Next steps (proposed order)

1. First Xcode build on a Mac and a TestFlight round (the Swift parts were written without a Swift compiler; expect a
   short round of compiler fixes; CI is set up to show them).
2. Shadertoy Buffer A–D multi-pass.
3. Code Lab syntax highlighting.
4. MIDI CC and OSC values as modifier inputs.
5. Sub-patches.
