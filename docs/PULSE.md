# Vektur Pulse — the built-in drum machine

Six synthesised drum tracks, a step sequencer with eight chainable patterns, rubber pads that play and record,
per-track crush / rate / sends / bend, and a master section (swing, warmth, delay, reverb). Same features and sound
on iPad (app and AUv3) and in the web test build.

## Where it lives (no second engine)

| Part | Files |
|---|---|
| Parameter spec (single source of truth, 101 parameters) | `tools/drumspec.py` → `native/Shared/DSP/drums_params.h`, `native/Shared/Model/DrumParams.generated.swift`, `web/drums-dsp.js` (DRUM_PARAMS block) |
| Engine (C++) | `native/Shared/DSP/Drums.h` — a member of `VSSynth` (Spectra.cpp); C API `vdr_*` in `spectra.h` |
| Engine (web) | `web/drums-dsp.js` — line-for-line port, constructed inside the Spectra engine in the same AudioWorklet |
| Set data / store / panel (iPad) | `Model/DrumState.swift`, `Store/VJStore+Drums.swift`, `UI/DrumPanel.swift`, `VJKnob` + `HW` palette in `UI/Controls.swift` |
| Set data / panel (web) | `web/drums.js`; the hardware knob is `knobCtl()` (the existing `slider()` with `knob: true`) |
| Tests | `native/Shared/DSP/tests/drums_tests.cpp`; drum section in `tools/spectra_parity` |

The drums are rendered by `vs_render` (added after the synth's own output), so the plug-in kernel, the app's synth
source node and the web worklet needed no new audio node, thread or callback: they render when `vs_active()` (synth
or drums on). Notes on the drum channel go through the synth's existing lock-free MIDI queue (`vs_push_midi`) or the
plug-in's render-thread MIDI (`vs_midi_rt`); `vs_wants_note` answers for both. `vs_set_tempo` clocks both, with the
same host-beat lock. Their output joins the synth's in the analyser feed, so the visuals react to the drums.

## Engine

* **Voices**: one per track (retrigger restarts it). Models: kick (sine + pitch sweep + click), snare (two body tones +
  high-passed noise), closed / open hat (six detuned squares + noise, band- then high-passed), clap (three bursts +
  band-passed tail), tom, rim, bell (two squares through a resonant band-pass). Filters are TPT state-variable.
  Pitch = tune + step pitch + bend, updated every 16 samples. Bend rate 0 Hz holds the bend; above, the bend
  swings ± its amount as a sine at that rate, restarting from no bend on each hit. Decay is the time to −60 dB.
* **Per track**: bit crush (2–16 bits, on −1…1), sample-and-hold rate reduction (500 Hz–48 kHz), level × velocity²,
  equal-power pan (track + step), delay and reverb sends, mute / solo, closed-hat → open-hat choke.
* **Master**: tempo-synced delay (up to 3 s, glided time, tone in the loop, optional ping-pong), Freeverb-topology
  reverb, warmth (tanh saturation with a little asymmetry, blended in by amount), level, DC blocker, soft limiter.
  Tails are flushed below 1e-18 (no denormals).
* **Sequencer**: per track `step k` starts at `patStart + k·div + (k odd ? swing·div/2 : 0)` beats, checked every
  sample; the step played is `k mod length`. A pattern lasts 1, 2 or 4 bars; at its end the next pattern is the
  queued selection, else the next chain entry (chain on), else the same pattern (loop). PLAY starts on the next beat
  (or at once if just past one). Ratchets split the step evenly (each repeat 85 % of the velocity). A host
  relocation re-aligns the pattern to the beat.
* **Recording**: a hit while running writes the nearest step (`round((beat − patStart) / div) mod length`) with its
  velocity, marks it so the playhead doesn't play it again a moment later, and reports it on a lock-free ring
  (`vdr_pop_record`) so the UI copies it into the set.
* **Telemetry** (`vdr_get_telemetry`): playing, pattern, chain position, level, then per track: current step, hit
  counter, envelope. The UI reads it once per frame from the existing frame loop.
* **Cost** (this machine, one core): busiest kit (6 tracks on every 1/32 step, ratchets, delay + reverb) ≈ 1.6 %;
  on, stopped and silent ≈ 0.07 %; off: nothing (the synth's render call skips it).

## UI and efficiency

The panel is a hardware-style instrument: brushed-aluminium top strip, graphite chassis, recessed sections with
printed labels (TRANSPORT, DISPLAY, PATTERN, MASTER, SEQUENCER, PERFORMANCE, SOUND, STEP, EFFECTS), raised keys
with LEDs, illuminated step keys (amber on, orange accent, white playhead, cyan selection), rubber pads, OLED
readouts and hardware knobs — all drawn with gradients, borders and small shadows (no textures, images, blur or
shaders), lit from above. Lights change only when the engine's telemetry changes: web toggles a class on the one
element that changed; iPad publishes `DrumLive` only on change. Nothing animates on its own; nothing runs while the
drums are off.

## Saving

`drums: { on, p: { key: value }, pats: [8 × { bars, tr: [6 × { len, div, s: [16 × [vel, pan, pitch, ratchet] | null] }] }], chain, chainOn, sel }`
— the same JSON in both builds (the key is `tr`, because the web saver drops a runtime field called `t`).

## Per-step effects and probability

- **Storage:** each step stores nine values: on, velocity, pan, pitch, ratchet, crush, delay send, reverb send and probability.
- **Setting them:**
  - API: `vdr_set_step_fx` sets the last four.
  - Set JSON: a step is `[vel, pan, pitch, rat]`, followed by `[crush, dly, rev, prob]` once any of those leaves its default (0, 0, 0, 1).
- **Crush:** 0…1 maps to 16…2 bits. It is applied after the track's bits/rate stage, per hit.
- **Delay and reverb:** the step's sends are added to the track's sends (capped at 1) for that voice.
- **Probability:**
  - It is drawn from the engine's own xorshift generator (`prng`), and only for steps below 100%. A pattern without probability therefore plays exactly as before (bit-identical).
  - A skipped step also skips its ratchets.

## Samples

- **Owner model:** a track can play an imported WAV or FLAC instead of its model (model 8 in the voice).
- **Engine:** the voice reads mono floats at the file's own rate with linear interpolation.
  - Pitch follows tune, step pitch and bend.
  - Decay fades the sample; full decay plays it to the end.
  - Tone is a one-pole low-pass (fully open at 1).
- **Hand-over:** a lock-free pointer swap.
  - The main thread allocates the sample and puts it in `smpIn[t]`.
  - At the start of a block the audio thread takes it, and only once the previous `smpOld[t]` has been collected. It hands the old buffer back in `smpOld[t]`.
  - The main thread frees it in `vdr_collect`, which runs once per frame.
  - The audio thread never allocates or frees. This is checked with ThreadSanitizer and AddressSanitizer in `drums_tests.cpp`.
- **Set storage:**
  - The files are stored in the set as `drumSamples: [{ key, name, fmt, data(base64) }]`.
  - Tracks refer to them by key in `drums.smp`, and so do saved kits (`DrumPreset.smp`).
  - Exported kit files carry the sample files in `samples`.
  - Unused files are pruned when a track or a kit stops referring to them.
- **Web build:** the browser's autosave keeps the bytes in IndexedDB.
- **Code:**
  - Web: `web/drum-samples.js`.
  - Native: `DrumSamples.swift` (AVAudioFile decoding, cached), `VJStore+DrumSamples.swift`, and the context menus and file importer in `DrumPanel.swift`.

## Presets

- **Factory:** 16 kits with grooves: house, techno, breaks, hip-hop, trap, drum & bass, dub techno, electro, afro (triplets), dembow, lo-fi, industrial, minimal, downtempo, UK garage and ritual (triplets). They are defined in `tools/soundpresets.py` with a step notation, checked against the parameter spec and written for both builds.
- **A drum preset** is the whole kit (every `t*.` and `dr.` parameter except `dr.ch`) plus its patterns, chain and chain switch.
- **Your own:** 16 slots in the set (`drums.user`). `drums.preset` is the last one loaded.
- **Export / import:** files are `.pulse.json` (`"format": "vektur-pulse-presets"`). Import cleans every value and fills empty slots.

## Tests

```
cd native/Shared/DSP/tests && c++ -std=c++17 -O2 -pthread -I.. drums_tests.cpp -o dt2 && ./dt2
sh tools/spectra_parity/run.sh
```
`drums_tests` (91 checks): idle silence and MIDI routing (drum channel vs synth), every model at extreme settings
(finite, limited, decays away), four-on-the-floor timing to the sample, per-track length, triplets, ratchets, swing,
step pitch / bend / bend rate / pan / velocity, bit crush values, rate hold, synced ping-pong delay, reverb tail that then goes
idle, mute / solo / choke, warmth at maximum, panic, looped and chained patterns, queued pattern changes, two-bar
patterns, quantised recording without a double hit, and CPU.
