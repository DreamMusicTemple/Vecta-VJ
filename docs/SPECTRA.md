# Vektur Spectra — architecture

The built-in subtractive synthesiser. One DSP design, two implementations that are tested against each other, wired
into the audio paths Vektur VJ already had. There is no second audio engine.

## Where it lives

| Piece | File |
|---|---|
| Parameter table (single source of truth, 177 parameters) | `tools/synthspec.py` → `native/Shared/DSP/spectra_params.h`, `native/Shared/Model/SpectraParams.generated.swift`, the `SPECTRA_PARAMS` block in `web/spectra-dsp.js` |
| C++ engine (app + AUv3) | `native/Shared/DSP/spectra.h`, `native/Shared/DSP/Spectra.cpp` |
| JavaScript engine (web build, AudioWorklet) | `web/spectra-dsp.js` (line-for-line port) |
| Web panel, keyboard, MIDI, wiring | `web/synth.js` |
| AUv3 integration | `native/Shared/DSP/VectaDSP.cpp` (`VDKernel` owns a `VSSynth`) |
| App integration | `native/App/StandaloneAudio.swift` (source node), `native/Shared/Engine/AudioCore.swift` (two-ring analysis) |
| Swift handle, store glue | `native/Shared/Engine/SpectraEngine.swift`, `native/Shared/Store/VJStore+Synth.swift` |
| SwiftUI panel and keyboard | `native/Shared/UI/SynthPanel.swift` |
| Visual Link | `web/vlink.js`, `native/Shared/Model/VisualLink.swift`, `native/Shared/UI/SynthVisualLink.swift` |
| Synth-linked presets | `tools/linkpresets.py` → `web/vlink-presets.js`, `native/Shared/Model/LinkedPresets.generated.swift` (run after `synthspec.py`) |
| Tests | `native/Shared/DSP/tests/spectra_tests.cpp`, `native/Shared/DSP/tests/dsp_tests.cpp` (kernel + synth), `tools/spectra_parity/run.sh` |

Rename the synth by changing `NAME` in `tools/synthspec.py` and running it.
## Signal flow (per voice)

```
OSC 1 × unison ─┐
OSC 2 × unison ─┤ hard sync, ring mod                     ┌─ noise (bypass route) ─┐
SUB ────────────┼─ mixer (pan, saturation) ─ drive ─ FILTER (L/R) ─ post-sat ──────┴─ × AMP ENV ─→ Σ voices
NOISE ──────────┘
Σ voices × synth level → DC blocker → soft limiter (≤ 1.0)
```

* **Oscillators**: PolyBLEP on saw and pulse edges (and the morph wave's edges); hard sync uses a two-sample BLEP
  correction at the reset, so oscillator 2 runs one sample late. Measured: a 2093 Hz saw has aliasing 38 dB below its
  harmonics in the audible band, against 15 dB for a naive saw.
* **Filters**: TPT state-variable filters (LP/HP/BP 12–36 dB, notch, SEM multimode); a four-pole ladder and a three-pole
  "acid" filter with `tanh` in the feedback loop; a tuned comb with damped feedback. The ladder and acid feedback gains
  are computed per cutoff (the loop's one-sample delay raises the gain needed to oscillate as the cutoff rises).
  The ladder self-oscillates from about 94 % resonance; the acid filter's resonant peak is placed on the cutoff and keeps
  its bass. "2× quality" runs the ladder and acid loops twice per sample at half the step: it reduces the loop-delay
  error, but it is not band-limited oversampling with up/down filters.
* **Envelopes**: RC-style ADSR with a curve control (linear → exponential), retrigger from the current level or from
  zero; the mod envelope can loop and has one destination.
* **Voices**: up to 16, poly / mono / legato / drone, note priority, glide, sustain pedal; voice stealing picks the
  quietest released voice (else the oldest) and fades it over 64 samples before restarting it.
* **Control rate**: pitch, glide, filter coefficients, envelope setup and 12 ms parameter smoothing run every 16
  samples. Oscillators, envelopes and filters run per sample.

## Modulation (stage 2)

* **Sources** (27) and **destinations** (27) are fixed, append-only lists in `tools/synthspec.py`; C++ gets `VSM_S_*` /
  `VSM_D_*` constants, JavaScript looks them up by name, Swift gets `SpectraParams.modSources / modDests`.
* **Per voice, every control block**: three LFOs (10 shapes; rate, tempo sync to 14 divisions, phase, fade-in, free or
  per-note retrigger, polarity) → source values → routes (each LFO's own destination, 8 matrix slots with curves, the XY
  pad as ±(position − centre) × amount, four macros × three targets) summed per destination → ~1 ms one-pole smoothing →
  applied to pitch, levels, morph, pulse width, cutoff, resonance, drive, stereo, pan, detune, amp and LFO rates.
  Gains changed by modulation are ramped linearly across each 16-sample block, so stepped shapes cannot click
  (measured: a square-wave tremolo's largest sample step went from 0.025 to 0.0017).
* **Free-running synced LFOs** are phase-locked to the beat clock: the synth runs its own beat at the set tempo and the
  app sends `vs_set_tempo(bpm, beat)` every frame (small errors are pulled in gently, large ones jump). Free-running
  unsynced LFOs share one cycle that each new voice joins; "on each note" restarts the cycle per voice.
* **Audio-analysis sources**: the app sends `vs_set_audio_features(level, bass, mid, high, transient)` every frame
  (the same analysis that drives the visuals); the synth smooths them.
* **Aftertouch** (channel and polyphonic), CC 2, 11 and 74, mod wheel and bend are read from the MIDI the synth receives.
* **AUv3 automation**: parameters 56–61 (XY X, XY Y, synth macros 1–4) are forwarded by the kernel straight to the
  synth, so recorded automation plays even when the plug-in window is closed; the UI mirrors them both ways.

## Visual link (stage 3)

No second visual engine: the synth feeds the existing modulation path (`effVal` on the web, `Modulator.value` natively).

* **Telemetry**: `vs_get_telemetry(s, out, VS_TEL_COUNT)` reads 16 atomics the audio thread publishes every control
  block — amp / filter / mod envelopes (max over voices), LFO 1–3 (0…1), note ((n − 24) / 72), velocity, gate,
  note-on and note-off counters, cutoff (log 20 Hz–20 kHz), resonance, morph, output level, voices / 16. The newest
  sounding voice supplies the per-voice values. The worklet posts the same array (`tel`) every 4 blocks.
* **Signals** (`web/vlink.js`, `VisualLinkRuntime` in `Shared/Model/VisualLink.swift`): telemetry plus note-on /
  note-off pulses (rise to 1 when a counter moves, decay over ~0.35 s), XY X / Y and the four macros.
* **New analysis features** for all audio: spectral centroid (Σ i·s / Σ s over the 64 log bands, / 63) and spectral
  flux (Σ max(0, s − previous) / 64 × 10), both with fast attack and slower release. They are ~ sources
  (`centroid` → BRITE, `flux` → FLUX) on both builds.
* **~ sources**: `{src: "syn", mod: <key>}` (`ModSource.synth`) — listed in the ~ cycle while the synth is on.
* **Routes** (`synth.links`, up to 8 `{src: "syn:<key>" | "aud:<key>", dst, amt}`): offsets per target are summed
  once a frame; `effVal` / `Modulator.value` add `offset × range` to every parameter whose lower-case name is in the
  target's list. Master targets (`m.hue`, `m.sat` ×2, `m.bright`, `m.xf`) are added to the output pass and the
  crossfader weight; `m.speed` adds 2 × offset to the master speed (0…4) on clip clocks. Nothing is written back into clips.
* **Pulses at low frame rates**: the per-frame decay step is capped at 50 ms, so a pulse lasts several frames even
  when the renderer is slow.
* **Synth-linked presets**: `tools/linkpresets.py` holds 8 presets (sound overrides by parameter key / choice name,
  up to 8 routes, a paired factory visual by name), validates them against the parameter spec, the Visual Link keys
  and the visual presets, and writes `web/vlink-presets.js` and `LinkedPresets.generated.swift`. Your own linked
  presets (`synth.saved`: name, p, links) are saved with the set.

## Arpeggiator, A/B/C/D morph, effects (stage 4)

* **Arpeggiator** (in the engine, both builds): with `arp.on`, note-ons / note-offs go to the arpeggiator's list (up to
  32 notes, in played order) instead of the voices. It steps on the synth's beat clock (`vs_set_tempo`, host-locked):
  step k starts at `k·div + (k odd ? swing·div/2 : 0)` beats; the first step plays on the key press and the next grid
  step is skipped if it would land within half a step. Patterns: Up, Down, Up/Down and Down/Up (bounce without
  repeating the ends), As played, Random (xorshift, deterministic), Chord (whole chord, an octave per step); octaves,
  repeats, gate (≥ 0.999 ties into the next step), velocity (as played / fixed 100 / accent every 4th), latch (a new
  chord after all keys are up replaces the list). Arp notes go through the normal `noteOn` / `noteOff`, so voice modes,
  glide, telemetry and the note-on pulse all apply. A key held from before the arpeggiator was switched on still
  releases its voice. Switching it off, panic and all-notes-off release its notes.
* **Morph pad**: `vs_set_snapshot(s, slot, values, n)` stores a full parameter set per corner (atomics, written from the
  UI thread). Each control block `computeTargets()` builds `mt[]`: the plain targets, or with `abcd.on` and at least one
  stored corner, a bilinear blend (weights A `(1−x)y`, B `xy`, C `(1−x)(1−y)`, D `x(1−y)`) for smoothed parameters and
  the nearest corner for steps and choices. Empty corners use the current target. Only parameters flagged `morph` in
  `tools/synthspec.py` are blended (not Voices, Arpeggiator, the pad itself, XY position or macro faders). `T(id)`
  gives event-time code the same values. Snapshots are saved as `synth.snaps: [ {p} | null ×4 ]`.
* **Effects** (after the mix level, before the DC blocker and limiter): chorus (modulated 12–18 ms line, quadrature
  stereo LFO, mix 1 = half dry / half wet), phaser (4 first-order all-pass stages per side, 160 Hz–3.6 kHz sweep,
  feedback ≤ 0.9), delay (up to 2 s, tempo-synced or free, glided time, one-pole tone filter in the loop, ping-pong
  feeds the mono sum into the left line and crosses the feedback), reverb (Freeverb topology: 8 damped combs + 4
  all-passes per side, lengths scaled from 44.1 kHz, width). Buffers are allocated in `vs_prepare`. While any effect
  is on, rendering continues after the last voice until the output has been below −100 dB for longer than the delay
  time + 0.1 s. Panic / all sound off clear the buffers. Cost: about the same as one extra voice.
* **Plug-in**: host parameters 62 / 63 are Synth Morph X / Y (forwarded straight to `abcd.x` / `abcd.y`).

## Presets

- **Factory:** 16 sounds (bass, pad, lead, pluck, arp, keys, drone, FX), defined once in `tools/soundpresets.py`. The script checks them against the parameter spec and writes `web/sound-presets.js` and `native/Shared/Model/SoundPresets.generated.swift`.
- **Your own:** 16 slots in the set (`synth.user`, each `{ name, p }`, or null for an empty slot). `synth.preset` holds the name of the last preset loaded.
- **Loading** replaces the sound and keeps `midi.ch`. The old sound's notes are cut first, as with any sound change.
- **Export / import:** a file `{ "format": "vektur-spectra-presets", "version": 1, "presets": [...] }` (`.spectra.json`). Import fills empty slots and cleans every value against the spec. A drum preset file is refused with a message.
- **Code:** web `web/presets.js`; native `VJStore+Presets.swift`, `PresetBrowser.swift`, `SoundPresets.swift`.

## Threads and realtime safety

* Parameters: relaxed atomics, written from any thread, smoothed on the audio thread.
* MIDI from the main thread (on-screen keyboard, CoreMIDI): a lock-free single-producer queue drained at the start of
  each render. If the queue is ever full, note-offs are kept in a per-note bitmask that is applied after the queued
  events sent before them, so a note can never stick. Panic is an atomic flag.
* MIDI in the plug-in: handled on the render thread (`vs_midi_rt`) at block resolution.
* The audio path never allocates, locks or calls the system. `vs_prepare` (which allocates the comb lines) only runs
  while nothing renders: inside the AU's `allocateRenderResources`, or before the app attaches its source node.
* Idle cost: with no voices, a quarter of a second after the last one ends, rendering is just zero-filling.

## Integration

* **Analysis**: the synth feeds the existing analyzer, so all audio-reactive parameters, modifiers and macros respond to
  it. Web: the worklet node is connected to the analyser input as well as the speakers. AUv3: the kernel adds the synth
  to the mono feed it already captures. App: the synth's source node writes its own ring (each ring has one producer
  thread); `AudioCore` sums it with the input ring sample-aligned.
* **MIDI**: while the synth is on, note-ons and note-offs on its channel go to the synth instead of the clip-trigger
  mapping (web: `synthTakesMidi` in `onMidi`; app: `VJStore.handleMIDI`; AUv3: `VDKernel::midiBytes`, so those notes never
  enter the main-thread queue). Pitch bend, CC 1, 64, 120 and 123 reach the synth and still pass on to MIDI Learn.
  With the synth off, MIDI behaves exactly as before.
* **Parameters as paths**: `synth:<key>` (0…1, with the panel's taper) works in MIDI Learn and macros in both builds.
* **Saving**: `synth: { on, p: { key: value } }` in the set (same JSON in both builds); only changed values are stored.
  Unknown keys are ignored, so older and newer sets keep loading.

## Tests

```
cd native/Shared/DSP/tests && c++ -std=c++17 -O2 -pthread -I.. spectra_tests.cpp -o st && ./st
cd native/Shared/DSP/tests && c++ -std=c++17 -pthread -I.. ../VectaDSP.cpp ../Spectra.cpp dsp_tests.cpp -o t && ./t
sh tools/spectra_parity/run.sh
```

`spectra_tests` (341 checks): tuning at 44.1/48/96 kHz, every wave and filter at extreme settings (finite, never above
1.0), self-oscillation, aliasing, voice limits, stealing without clicks, hammered and random notes never sticking,
mono / legato / priority / drone / sustain pedal, channel filtering and panic, concurrent main-thread MIDI (also run
under ThreadSanitizer), smoothing of large parameter jumps, DC removal, glide, and CPU cost; and for modulation: LFO rates and tempo sync (incl. tempo changes and beat lock), retrigger with
phase, fade-in, every shape in both polarities, curves, XY / macro / audio-feature / aftertouch routes, an audible
velocity route, click-free square tremolo, and 12 randomised everything-at-full stress runs. The parity test renders a
33-second scripted performance through both engines and compares them in 0.1 s windows: 240 of 244 windows agree to
within 1e-5 (329 of 333 with the modulation section); the rest are where very high-gain saturating feedback amplifies floating-point rounding, and there the C++
engine differs from itself just as much when compiled with different rounding. Stage 4: every arpeggiator pattern, octaves, repeats, chord, gate length, tempo-accurate step count, latch, switching on / off mid-pattern, swing, mono + arp; morph pad blending, nearest-corner choices, untouched performance settings, empty corners, sweep stability; delay timing and ping-pong sides, synced delay, reverb tail that then goes idle, chorus / phaser audible, all effects at maximum finite and limited, panic clearing tails.
