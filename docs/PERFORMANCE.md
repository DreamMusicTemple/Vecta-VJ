# Vektur VJ — audio engine performance and real-time audit

Scope: the audio path of the standalone iPad app and the AUv3 plug-in. That means Vektur Spectra (the synth), Vektur
Pulse (the drum machine, which runs inside Spectra's engine), MIDI input, the audio session and its lifecycle, and how
audio and visuals are kept apart. This was an audit and optimisation pass, not a redesign. It ran in two passes:

1. **Bit-identical pass.** Every change produces exactly the same samples as before.
2. **Approved second pass** (Spectra only). Cheaper `tanh` and oscillator sine; the sound changes very slightly (section 3).

Timing, MIDI behaviour, presets and saved sets are unchanged.

**Where things were measured.** Everything here was measured on a Linux build machine with 2 virtual CPUs. That machine
runs the same C++ engine that ships on iPad, plus the web engine in Node and headless Chromium. Nothing was measured on
an iPad or any other Apple hardware, and the Swift and Objective-C++ changes have not been compiled (no Xcode here).
The list of tests that need a device is at the end.

## 1. Problems found

| # | Area | Finding | Severity |
|---|------|---------|----------|
| 1 | Spectra CPU | Unison panning ran `cos`/`sin` per unison voice, per oscillator, per sample (16 voices × 7 unison × 2 oscillators, plus the sub and ring paths). The inputs only change at control rate. | High: ~45% of synth time |
| 2 | Pulse CPU | The delay and reverb ran every sample even with all sends at zero, which is the everyday case. | Medium: 25% of the factory groove |
| 3 | Pulse CPU | Per sample, it recomputed values that change at most once per control tick: the solo scan over 6 tracks, mute/solo/bits/rate lookups, `exp2` for bit depth, two `exp` calls for the delay glide and tone, and `cos`/`sin` for track pan. | Medium |
| 4 | MIDI (app) | Hardware MIDI went from the CoreMIDI thread to `DispatchQueue.main.async`, then to a second hop (`Task { @MainActor … }`), and only then to the synth queue. Note timing therefore depended on main-thread load (UI, Metal frame encoding) and could slip by a frame or more. | High: latency and jitter |
| 5 | MIDI (plug-in) | All host MIDI in a render block was applied at frame 0. `eventSampleTime` was ignored, so timing error was up to one host buffer (5.3 ms at 256 frames, 10.7 ms at 512). | High: timing |
| 6 | MIDI clock | Clock ticks were time-stamped when the main thread handled them, not when they arrived, so tempo following picked up main-thread jitter. | Low–medium |
| 7 | Audio session | No preferred sample rate or IO buffer duration was set, so iPadOS chose (typically ~1024 frames, ~21–23 ms, for playback). | High: key/pad latency |
| 8 | Lifecycle | There were no observers for interruptions (calls, Siri), route changes, `AVAudioEngineConfigurationChange` or a media-services reset. Audio could stay silent until the user re-chose an input, and the synth node kept a stale sample rate after a hardware change. | High: robustness |
| 9 | Plug-in | Host tempo/beat was read after MIDI, so the drum sequencer used the previous block's beat on the first segment. | Low |
| 10 | Demo beat | A Swift `Dictionary` lookup (hashing) ran on the audio thread each step. | Low |
| 11 | Web | The `AudioContext` latency hint was implicit. | Low |
| 12 | CI | The DSP test step did not link `Spectra.cpp`, and the Spectra/Pulse tests, parity check and sanitizers were not run in CI. | Medium: process |

Checked and found sound (no change needed):
- No heap allocation on the audio thread. Measured: 0 in every scenario, before and after.
- No locks on the audio path. MIDI uses lock-free single-producer/single-consumer queues, and note-offs that overflow
  the queue use a per-note bitmask so a note can never stick.
- Parameters are relaxed atomics with per-parameter smoothing.
- Denormals are flushed in feedback paths.
- `prepare` never runs while rendering.
- Telemetry for the visuals is atomics only, and the visual frame never blocks the audio thread.

## 2. Audio engine improvements

- **App audio session** (`StandaloneAudio`): asks for 48 kHz and a 128-frame buffer (2.7 ms) while the synth or drum
  machine is on, and 256 frames (5.3 ms) when only analysing, which saves battery. Both are set before activation and
  re-applied when the synth is switched on or off. The engine follows whatever rate the hardware actually grants.
- **Lifecycle:**
  - Interruptions: when one ends with `.shouldResume`, the engine is rebuilt with the same input; otherwise the user is told how to resume.
  - Route changes: restart if the engine stopped.
  - `AVAudioEngineConfigurationChange`: rebuild. The synth node is re-made and re-prepared at the new hardware rate while the engine is stopped.
  - Media-services reset: a new `AVAudioEngine`, then everything is rebuilt.
- **PANIC!** (top bar, left of the audio chip; app and web):
  - Hard all-notes-off on the audio thread: synth voices, sustain, arpeggiator, drum voices, all effect tails.
  - Stops the drum sequencer and recording.
  - Restarts the audio engine with the same input. In the plug-in it stops the notes; the host owns the audio.
- **Plug-in kernel:**
  - Sample-accurate host MIDI (`vd_kernel_begin_block` / `vd_kernel_midi_at`): the synth and drums render up to each event's frame, then the event is applied.
  - Host tempo is read before events.
  - A block with no MIDI renders exactly as before, in one call.

## 3. Spectra improvements

- Per-voice pan gains for each unison voice of both oscillators are cached at note start and on each control tick
  (`panCache`). Sub and ring-mod pan gains are computed once per control tick. The smoothing coefficient is cached in
  `prepare`.
- Same change in the web engine (`spectra-dsp.js`).
- **Bit-identical output** after this step: 0 of 7,312,320 samples differ from the previous engine, in both C++ and JS.
- Per-sample constants of the voice loop (wave choices, unison count and normalisation, noise colour filter with its
  two `exp` calls, drive, saturation, filter type) are worked out once per control block (`rvConsts`). This is also bit-identical.

**Approved second pass (changes the sound very slightly):**
- `tanh` in every saturating stage is replaced by a Padé approximant (`ftanh`). The stages are the ladder, acid and comb
  filters, mixer and filter drive, saturation, and the output limiter. It is monotonic, within 1e-4 of `tanh`, and about 5× cheaper.
- The oscillator and sub-oscillator sine is a quarter-wave polynomial (`fsin2pi`, error < 1e-9).
- Both are plain arithmetic, written the same way in C++ and JS, so the two engines compute the same values for these stages.
- Measured against the previous engine over the full parity scenario:
  - 96% of samples are identical.
  - Overall difference is −49.5 dB below the signal.
  - The differences sit in self-oscillating filter and feedback passages, where tiny differences grow. Those passages already differ between C++ builds with and without fast-math.
- The C++ ↔ JS parity check passes as before.

## 4. Pulse improvements

- Values that only change at control rate are now cached there: mute, solo, any-solo, bit depth and its quantiser,
  sample-rate reducer, delay division/time, delay glide and tone coefficients, ping-pong flag, and per-voice pan gains
  (computed at trigger and per control tick).
- **Effects skip**: when nothing is sent and the delay and reverb have read and written only zeros for longer than the
  longest delay line, every line is provably all-zero. `fx()` is then skipped; only the delay-time glide keeps moving.
  The lines are position-independent while all-zero, so the output is unchanged.
- Same changes in `drums-dsp.js`. **Bit-identical**: 0 differing samples, C++ and JS. The parity check against the web engine still passes.
- Pulse still runs inside Spectra's engine, in the same render call, with the same MIDI queue and tempo. There is no parallel engine.

## 5. MIDI improvements

- **Standalone fast path:** a second lock-free queue lets the CoreMIDI thread push synth and drum notes straight to
  the engine (`vs_push_midi_input`).
  - A note now reaches the next audio callback regardless of main-thread load.
  - Bend, mod wheel, sustain and all-notes-off are played the same way, and still go to the main thread for MIDI Learn (`synthPlayed`, so they are never applied twice).
  - Everything else (clip triggers, mappings, clock) reaches the store with **one** main-thread hop instead of two.
- **MIDI clock** is time-stamped with the CoreMIDI packet's host time, so tempo following no longer inherits main-thread jitter.
- **Plug-in:** sample-accurate events (see section 2). Resolution is the engine's 16-sample control block (0.33 ms at 48 kHz).
- Web: unchanged by design. Web MIDI arrives on the main thread and goes to the worklet's next block, which matches the app's "next callback" behaviour.

## 6. Audio/visual synchronisation

- The audio thread never waits for the visuals. Visuals read telemetry and analysis through atomics and lock-free rings once per frame.
- The MIDI fast path removes the last dependency of note timing on the visual frame loop.
- After a restart or rate change, the analyser is told the new sample rate (`onSampleRate`), so tempo and pitch analysis stay correct.

## 7. CPU, GPU and memory

- CPU: see section 8. The synth with everything on uses about half the instructions it used before.
- Memory: unchanged apart from 2 × 2048 × 3 bytes for the second MIDI queue and a few hundred bytes of caches.
- GPU: not changed in this pass.
- Audio-thread heap allocations: **0** (counted by the benchmark, which interposes `malloc`/`free`/`new`/`delete`).

## 8. Before / after measurements

**Instruction counts.** Measured with callgrind; deterministic. Figures are millions of instructions per second of
audio at 48 kHz in 128-frame callbacks.

| Scenario | Before | After | Change |
|---|---:|---:|---:|
| A — synth: 16 voices × 7 unison, ladder, 3 LFOs, all effects | 3262 | 1364 | **−58%** |
| B — drums: 6 tracks every 1/32, ratchets, sends, crush | 252 | 186 | −26% |
| B′ — drums: factory groove, no sends | 137 | 71 | **−48%** |
| C — A + B + MIDI traffic (notes, bend, mod, pads, tempo changes) | 3506 | 1551 | **−56%** |

**Wall-clock per callback** (`tools/perf/bench.cpp`, median of 5 runs, 128 frames, 2.67 ms deadline). The build machine is
a shared VM, so treat these as indicative; repeat runs varied by ±20%.

| Scenario | Before avg / p99 | After avg / p99 | Deadline used (avg) |
|---|---|---|---|
| A | 761.6 / 1169.5 µs | 320.2 / 450.9 µs | 28.6% → 12.0% |
| B | 49.8 / 71.6 µs | 38.6 / 63.2 µs | 1.9% → 1.4% |
| B′ | 27.2 / 46.7 µs | 12.1 / 24.1 µs | 1.0% → 0.5% |
| C | 786.7 / 1177.4 µs | 355.3 / 414.3 µs | 29.5% → 13.3% |

The occasional worst-case spikes in both runs (above 100% of the deadline) come from the VM's scheduler, not the engine.
p99 is the figure to compare.

**Latency and timing** (from the design and the tests; not measured on an iPad):

| Path | Before | After |
|---|---|---|
| App hardware buffer | iPadOS default (typically ~1024 frames, ~21 ms) | 128 frames requested (2.7 ms) with synth/drums on |
| App hardware MIDI → engine | two main-thread hops, then the next callback (stalls with UI / frame load) | CoreMIDI thread → next callback (≤ one buffer) |
| Plug-in MIDI timing error | up to one host buffer (e.g. 5.3 ms at 256) | ≤ 16 samples (0.33 ms); test: note at frame 300 sounds from 304 |
| Note-on cost (16 notes in one callback) | +57 µs | +45 µs; first sound at sample 0 of the callback |

## 9. Modified files and why

| File | Why |
|---|---|
| `native/Shared/DSP/Spectra.cpp`, `spectra.h` | Pan-gain cache, cached smoothing coefficient, second MIDI queue (`vs_push_midi_input`) |
| `native/Shared/DSP/Drums.h` | Control-rate caches, cached pan gains, exact effects skip |
| `native/Shared/DSP/VectaDSP.cpp`, `vecta_dsp.h` | Sample-accurate host MIDI (segmented synth render) |
| `native/AUv3/VDRenderBlockFactory.mm` | Host tempo first, event offsets from `eventSampleTime` |
| `native/App/StandaloneAudio.swift` | Preferred rate and buffer, interruption / route / configuration / reset handling, `restart()` for PANIC!, demo-beat table |
| `native/App/VectaVJApp.swift` | MIDI fast-path wiring, single main hop, restart status, PANIC! restart hook |
| `native/Shared/Control/MIDIInput.swift` | Fast path on the CoreMIDI thread, packet timestamps |
| `native/Shared/Engine/SpectraEngine.swift` | `inputThreadMIDI` |
| `native/Shared/Store/VJStore.swift` | `handleMIDI(synthPlayed:time:)`, `panic()`, `onAudioRestart` |
| `native/Shared/UI/RootView.swift` | PANIC! button |
| `web/spectra-dsp.js`, `web/drums-dsp.js` | Same engine changes as the C++ (bit-identical) |
| `web/synth.js`, `web/vecta-vj.html` | PANIC!, worklet module registered once per context, explicit `latencyHint: 'interactive'`, narrow-header layout |
| `native/Shared/DSP/tests/*.cpp` | New tests: sample-accurate MIDI, two-producer MIDI |
| `tools/perf/bench.cpp` | Benchmark with audio-thread allocation counter (fails on any allocation) |
| `.github/workflows/build.yml` | Full C++ suite, ThreadSanitizer, ASan/UBSan, parity and benchmark in CI |
| `tools/manual.py` (→ user guide) | PANIC!, latency and interruption troubleshooting |

## 10. Remaining bottlenecks

- **Spectra voice loop.** The synth's remaining cost is the per-sample band-limited oscillators (PolyBLEP), the filter
  models and per-voice control-rate coefficients (`pow` / `exp2` for cutoff and resonance). SIMD across voices would
  be the next step; it is a larger change.
- **Note timing in the app** is "next callback" (≤ 2.7 ms at 128 frames). Scheduling notes from CoreMIDI timestamps
  would remove the remaining jitter, but it adds a fixed delay. That is a design choice, so it was left out.
- **Plug-in parameter automation** is applied at block start. MIDI is sample-accurate; automation ramps are not segmented.
- **Web worklet** posts telemetry every 4 blocks (structured clone). This is acceptable but creates garbage. Browsers do not allow a lower-latency MIDI path than the main thread.
- **Drum effects** are still per-sample when sends are on (Freeverb topology). This is about 1.4% of the deadline in the stress test.

## 11. Tests and results

| Test | Result |
|---|---|
| Spectra engine tests (C++) | 343 checks pass (2 new: two-producer MIDI, input-queue note) |
| Pulse engine tests (C++) | 91 checks pass |
| Kernel / DSP tests (C++) | pass, including new sample-accurate MIDI test |
| ThreadSanitizer: Spectra (threaded MIDI, two producers) and Pulse tests | no reports |
| AddressSanitizer + UBSan: Spectra, Pulse, kernel tests | no reports |
| Bit-exact comparison with the previous engine, 7,312,320 samples | 0 differ (C++ and JS) |
| C++ ↔ JS parity (synth + drums) | pass |
| Benchmark, audio-thread allocations | 0 |
| Web regression (smoke at 3 iPad sizes, integration, synth, morph/arp/fx, Visual link, linked presets, drums, mod tree, typing, presets) | all pass, no console errors |
| PANIC! (web, headless Chromium) | hanging chord 4 → 0 voices, drums stop, engine re-made, input restarted, notes and drums play again; works repeatedly and with everything off |
| Header layout at 744 / 834 / 1133 px | no overflow |
| Swift bracket balance (60 files), generated Metal syntax check | pass |

**Not tested on Apple hardware.** These need an iPad (and Xcode) before release:
- Compiling the Swift and Objective-C++ changes.
- Real buffer sizes granted by iPadOS (USB, Bluetooth).
- Latency measured round-trip (loopback) with a hardware controller.
- Interruption by a call or Siri, unplugging headphones or an interface mid-performance, and sample-rate changes.
- Media-services reset (Settings → Developer → Reset Media Services).
- PANIC! in the app.
- Sample-accurate MIDI in AUM, Loopy Pro and Logic for iPad.
- CPU load in Instruments on the oldest supported iPad.
- Thermal behaviour in a long set.

## 12. Functionality and compatibility

- Sound:
  - Vektur Pulse and everything in the first pass are bit-identical to the previous version.
  - Spectra's approved second pass changes the sound very slightly: 96% of samples are identical and the overall
    difference is −49.5 dB. Sounds, presets and patterns keep their character.
- Presets and saved sets: no parameter, key, ID or file format changed. Generated parameter tables are unchanged.
- MIDI: same channels, mappings, learn and clip triggers. Notes are only applied sooner (app) or at their scheduled
  frame (plug-in).
- Pulse remains inside the Spectra engine (same render call, MIDI queue and tempo).
