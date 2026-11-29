/* ============================================================ SCENE SEQUENCER
   Master Play runs scenes in order; each scene lasts `bars` bars. Layers with SEQ on
   follow (empty slots keep the previous clip). Hold Play to toggle looping between the
   loop-start and loop-end scenes (default: last scene → first). With a track playing,
   the scene is derived from the track's beat position, so looping a section of the track
   loops the matching scenes. */
const MAX_SCENES = 32;
const MAX_LAYERS = 16;
const seq = { playing: false, scene: 0, startBeat: 0 };
const nScenes = () => S.scenes.length;
function defaultScenes(n) { return Array.from({ length: n }, () => ({ name: '', bars: 4 })); }
function sceneBars(i) { return (S.scenes[i] && S.scenes[i].bars) || 4; }
function sceneStartBeat(i) { let b = 0; for (let k = 0; k < i; k++) b += sceneBars(k) * 4; return b; }
function loopRange() {
  const n = nScenes(); let a = clamp(S.seq.start | 0, 0, n - 1), b = S.seq.end < 0 ? n - 1 : clamp(S.seq.end | 0, 0, n - 1);
  if (b < a) [a, b] = [b, a]; return [a, b];
}
function sceneAtBeat(beat) {
  const n = nScenes(); if (beat < 0) return 0;
  if (S.seq.loop) { const [a, b] = loopRange(); const la = sceneStartBeat(a), lb = sceneStartBeat(b + 1); if (beat >= lb && lb > la) beat = la + ((beat - la) % (lb - la)); }
  let acc = 0; for (let k = 0; k < n; k++) { acc += sceneBars(k) * 4; if (beat < acc) return k; }
  return n - 1; // past the last scene without looping: hold it
}
function gotoScene(i, force) {
  if (!force && i === seq.scene) return;
  seq.scene = i;
  S.layers.forEach((L, li) => { if (L.seq !== false && L.clips[i]) trigger(li, i, true); });
  gridDirty = true;
}
function nextSceneIndex(i) {
  if (S.seq.loop) { const [a, b] = loopRange(); return (i >= b || i < a) ? (i < a ? i + 1 : a) : i + 1; }
  return i + 1 < nScenes() ? i + 1 : -1;
}
function seqPlay(from) {
  seq.playing = true; seq.startBeat = Math.floor(clock.phase);
  const start = from != null ? from : (S.seq.loop ? loopRange()[0] : S.sel.c);
  if (track.playing) { trackSeek(sceneBeatToSec(sceneStartBeat(start))); }
  gotoScene(start, true); updateSeqButton();
}
function seqStop() { seq.playing = false; gridDirty = true; updateSeqButton(); }
function seqTick() {
  if (!seq.playing) return;
  if (track.playing) { const i = sceneAtBeat(trackSceneBeat()); if (i !== seq.scene) gotoScene(i); return; }
  let len = sceneBars(seq.scene) * 4;
  while (clock.phase - seq.startBeat >= len) {
    const nx = nextSceneIndex(seq.scene);
    if (nx < 0) { seqStop(); toast('Last scene reached'); return; }
    seq.startBeat += len; gotoScene(nx); len = sceneBars(seq.scene) * 4;
  }
}
function seqStatus() {
  if (!seq.playing) return S.seq.loop ? '⟲ ' + loopLabel() : 'Scenes';
  const into = track.playing ? trackSceneBeat() - sceneStartBeat(seq.scene) : clock.phase - seq.startBeat;
  const bars = sceneBars(seq.scene), bar = clamp(Math.floor(Math.max(0, into) / 4) + 1, 1, bars);
  return `S${seq.scene + 1} · ${bar}/${bars}${S.seq.loop ? ' ⟲' : ''}`;
}
function loopLabel() { const [a, b] = loopRange(); return a === b ? `S${a + 1}` : `S${a + 1}–S${b + 1}`; }
function updateSeqButton() {
  const b = $('#seqPlay'); if (!b) return; b.classList.toggle('on', seq.playing);
  b.firstChild.textContent = seq.playing ? '■ ' : '▶ ';
  if (b.childNodes[1]) b.childNodes[1].textContent = seq.playing ? 'STOP' : 'SCENES';
  b.setAttribute('aria-label', (seq.playing ? 'Stop scenes' : 'Play scenes') + '. Hold to toggle scene loop');
  $('#seqLoopMark').style.visibility = S.seq.loop ? 'visible' : 'hidden';
}
function toggleSeqLoop() {
  S.seq.loop = !S.seq.loop; dirty(); updateSeqButton(); gridDirty = true;
  toast(S.seq.loop ? `Loop on: ${loopLabel()} (end → start)` : 'Loop off');
}
function addScene(at) {
  if (nScenes() >= MAX_SCENES) return toast(`Up to ${MAX_SCENES} scenes`);
  const i = at == null ? nScenes() : at;
  S.scenes.splice(i, 0, { name: '', bars: S.scenes[Math.max(0, i - 1)]?.bars || 4 });
  S.layers.forEach(L => { L.clips.splice(i, 0, null); if (L.active >= i) L.active++; });
  if (S.seq.end >= i) S.seq.end++;
  gridDirty = true; dirty();
}
function deleteScene(i) {
  if (nScenes() <= 1) return;
  S.scenes.splice(i, 1);
  S.layers.forEach(L => { L.clips.splice(i, 1); if (L.active === i) L.active = -1; else if (L.active > i) L.active--; });
  if (S.seq.end >= nScenes()) S.seq.end = -1; if (S.seq.start >= nScenes()) S.seq.start = 0;
  if (S.sel.c >= nScenes()) S.sel.c = nScenes() - 1;
  if (seq.scene >= nScenes()) seq.scene = 0;
  gridDirty = true; renderInspector(); dirty();
}

/* ============================================================ TRACK (imported music) */
const track = { buffer: null, name: '', duration: 0, bpm: 120, offset: 0, confidence: 0, peaks: null, playing: false, startCtx: 0, startPos: 0, src: null, loop: { on: false, a: 0, b: 0 }, detecting: false };
const beatToSec = b => track.offset + b * 60 / track.bpm;
const secToBeat = s => (s - track.offset) * track.bpm / 60;
function trackPos() {
  if (!track.buffer) return 0;
  if (!track.playing) return track.startPos;
  let p = track.startPos + (A.ctx.currentTime - track.startCtx);
  const L = track.loop;
  if (L.on && L.b > L.a && p >= L.b) p = L.a + ((p - L.a) % (L.b - L.a));
  return Math.min(p, track.duration);
}
function trackBeat() { return secToBeat(trackPos()); }
function trackStopNode() { if (track.src) { const s = track.src; track.src = null; s.onended = null; try { s.stop(); } catch (e) { } } }
function trackStart(pos) {
  if (!track.buffer) return;
  audioEnsure(); trackStopNode();
  if (A.srcKind !== 'track') { stopSource(); A.srcKind = 'track'; }
  const s = A.ctx.createBufferSource(); s.buffer = track.buffer;
  const L = track.loop;
  if (L.on && L.b - L.a > 0.05) { s.loop = true; s.loopStart = L.a; s.loopEnd = L.b; if (pos < L.a || pos >= L.b) pos = L.a; }
  if (pos >= track.duration) pos = 0;
  s.connect(A.gainNode); s.connect(audioOut());
  s.onended = () => { if (track.src === s) { track.src = null; track.playing = false; track.startPos = 0; updateSyncBtn(); } };
  s.start(0, pos);
  track.src = s; track.playing = true; track.startCtx = A.ctx.currentTime; track.startPos = pos;
  if (S.seq.follow && !seq.playing) { seq.playing = true; seq.scene = -1; updateSeqButton(); }
  $('#audioLbl').textContent = track.name.slice(0, 18);
}
function trackPause() { if (!track.playing) return; track.startPos = trackPos(); trackStopNode(); track.playing = false; if (S.seq.follow && seq.playing) seqStop(); }
/** Stop: halts the track and rewinds to the start of the loop (or the song). */
function trackStop() { trackPause(); track.startPos = track.loop.on && track.loop.b > track.loop.a && TL().mode !== 'all' ? track.loop.a : 0; if (seq.playing) seqStop(); }
/** Removes the track (the set keeps its scenes and loop settings). */
function trackEject() { trackStop(); trackStopNode(); Object.assign(track, { buffer: null, name: '', duration: 0, peaks: null, startPos: 0, loop: { on: false, a: 0, b: 0 } }); if (A.srcKind === 'track') { A.srcKind = 'none'; $('#audioLbl').textContent = 'No audio'; } renderTrackInfo(); }
function trackToggle() { if (!track.buffer) return $('#trackIn').click(); if (track.playing) trackPause(); else trackStart(track.startPos); }
function trackSeek(pos) { pos = clamp(pos, 0, Math.max(0, track.duration - 0.01)); if (track.playing) trackStart(pos); else track.startPos = pos; }
function setTrackLoop(a, b, on = true) {
  track.loop = { on, a: clamp(Math.min(a, b), 0, track.duration), b: clamp(Math.max(a, b), 0, track.duration) };
  if (track.playing) { const p = trackPos(); trackStart(on && (p < track.loop.a || p >= track.loop.b) ? track.loop.a : p); }
}
/* Track loop modes (saved in the set as TL()):
   all      play to the end, then again from the start (default)
   once     play to the end and stop
   section  loop a region dragged on the timeline (a…b seconds)
   scenes   loop the scene range from…to in sync with a section of the track: the track section starts at
            `startBar` (default: where those scenes naturally sit) and lasts exactly as many bars as the scenes.
            Example: Scenes 1–2 of 2 bars each with startBar 4 → the track loops bars 5–8 (4 bars in to bar 8)
            while Scenes 1–2 loop. */
/** The set's track-loop settings (created on first use, so older sets work). */
function TL() { return S.trackLoop || (S.trackLoop = { mode: 'all', a: 0, b: 0, from: 0, to: 0, startBar: null }); }
function trackStartBar() { const T = TL(); return T.startBar == null ? sceneStartBeat(T.from) / 4 : T.startBar; }
/** Beats added to the track position to get the scene position (non-zero only in 'scenes' mode). */
function trackShift() { const T = TL(); return T.mode === 'scenes' ? sceneStartBeat(T.from) - trackStartBar() * 4 : 0; }
function trackSceneBeat() { return trackBeat() + trackShift(); }
function sceneBeatToSec(beat) { return beatToSec(beat - trackShift()); }
function applyTrackLoop(seek) {
  const T = TL();
  T.from = clamp(T.from | 0, 0, nScenes() - 1); T.to = clamp(T.to | 0, T.from, nScenes() - 1);
  if (!track.buffer) { renderTrackInfo(); return; }
  if (T.mode === 'once') setTrackLoop(0, 0, false);
  else if (T.mode === 'section') setTrackLoop(T.a, T.b, T.b - T.a > 0.05);
  else if (T.mode === 'scenes') {
    const a = Math.max(0, beatToSec(trackStartBar() * 4)), len = (sceneStartBeat(T.to + 1) - sceneStartBeat(T.from)) * 60 / track.bpm;
    setTrackLoop(a, Math.min(track.duration, a + len), true);
    S.seq.loop = true; S.seq.start = T.from; S.seq.end = T.to; updateSeqButton(); gridDirty = true;
    if (seek) { trackSeek(a); if (track.playing && !seq.playing) seqPlay(T.from); }
  } else setTrackLoop(0, track.duration, true);
  renderTrackInfo(); dirty();
}
function trackLoopLabel() {
  const T = TL();
  if (T.mode === 'once') return 'Play once';
  if (T.mode === 'section') return `Section ${(secToBeat(T.a) / 4 + 1).toFixed(0)}–${(secToBeat(T.b) / 4).toFixed(0)}`;
  if (T.mode === 'scenes') { const bars = (sceneStartBeat(T.to + 1) - sceneStartBeat(T.from)) / 4, sb = trackStartBar(); return `${T.from === T.to ? 'S' + (T.from + 1) : 'S' + (T.from + 1) + '–S' + (T.to + 1)} ↔ bars ${sb + 1}–${sb + bars}`; }
  return 'Whole track';
}
function loopScenesOnTrack(i0, i1, startBar) {
  Object.assign(TL(), { mode: 'scenes', from: Math.min(i0, i1), to: Math.max(i0, i1), startBar: startBar == null ? null : startBar });
  applyTrackLoop(true);
  if (track.buffer) toast(`Track ${trackLoopLabel()}`);
}
/** Track sheet: transport, replace / remove, and how the track loops. */
function openTrackSheet() {
  const sh = $('#sceneSheet'); sh.innerHTML = ''; const T = TL();
  const h = el('h2'); h.innerHTML = 'Track<span class="spacer"></span>'; const x = el('button', 'cbtn', 'Done'); x.onclick = () => $('#sceneModal').classList.remove('open'); h.appendChild(x); sh.appendChild(h);
  sh.appendChild(el('div', 'about', track.buffer ? `${track.name} · ${fmtTime(track.duration)} · ${track.bpm} BPM` : 'No track loaded. WAV, MP3, FLAC, AIFF and M4A work — and MP4 / MOV videos, whose audio is extracted.'));
  const tc = el('div', 'chips'); const add = (host, t, fn, on) => { const b = el('button', 'chip' + (on ? ' on' : ''), t); b.onclick = () => { fn(); openTrackSheet(); }; host.appendChild(b); return b; };
  if (track.buffer) { add(tc, track.playing ? '❚❚ Pause' : '▶ Play', trackToggle); add(tc, '■ Stop', trackStop); }
  add(tc, track.buffer ? 'Replace track…' : 'Load track…', () => $('#trackIn').click());
  if (track.buffer) add(tc, 'Remove track', trackEject);
  sh.appendChild(tc);
  sh.appendChild(el('h4', null, 'Looping'));
  const mc = el('div', 'chips');
  [['all', 'Whole track, then repeat'], ['once', 'Play once'], ['section', 'Section (drag on timeline)'], ['scenes', 'In sync with scenes']].forEach(([k, n]) =>
    add(mc, n, () => { T.mode = k; if (k === 'section' && !(T.b > T.a)) { T.a = 0; T.b = Math.min(track.duration || 0, beatToSec(16)); } applyTrackLoop(k === 'scenes'); }, T.mode === k));
  sh.appendChild(mc);
  if (track.buffer) {
    sh.appendChild(el('h4', null, 'Song sections → scenes'));
    const sc0 = el('div', 'chips');
    add(sc0, 'Detect sections', () => sectionsToScenes(0));
    [4, 6, 8, 10, 12, 16].forEach(k => add(sc0, k + ' sections', () => sectionsToScenes(k)));
    add(sc0, 'Equal 8-bar scenes', fitScenesToTrack);
    sh.appendChild(sc0);
    const fc0 = el('div', 'chips'); add(fc0, S.seq.follow ? '✓ Scenes follow the track' : 'Scenes follow the track', () => { S.seq.follow = !S.seq.follow; dirty(); }, !!S.seq.follow); sh.appendChild(fc0);
    sh.appendChild(el('div', 'about', 'Detect sections listens for where the song changes (intro, build, drop, break…) and makes one scene per section, each as long as its section. Pick a number to get exactly that many. With “Scenes follow the track” on, scenes start and stop with the track.'));
  }
  if (T.mode === 'scenes') {
    const n = nScenes();
    sh.appendChild(el('h4', null, 'Scenes from'));
    const fc = el('div', 'chips'); for (let i = 0; i < n; i++) add(fc, 'S' + (i + 1), () => { T.from = i; if (T.to < i) T.to = i; applyTrackLoop(true); }, T.from === i); sh.appendChild(fc);
    sh.appendChild(el('h4', null, 'to'));
    const tc2 = el('div', 'chips'); for (let i = T.from; i < n; i++) add(tc2, 'S' + (i + 1), () => { T.to = i; applyTrackLoop(true); }, T.to === i); sh.appendChild(tc2);
    sh.appendChild(el('h4', null, 'Track section starts at bar'));
    const sc = el('div', 'chips');
    const sb = trackStartBar();
    add(sc, '−1 bar', () => { T.startBar = Math.max(0, trackStartBar() - 1); applyTrackLoop(true); });
    sc.appendChild(el('span', 'about', ' ' + (sb + 1) + ' (' + sb + ' bars in) '));
    add(sc, '+1 bar', () => { T.startBar = trackStartBar() + 1; applyTrackLoop(true); });
    add(sc, 'Match scene position', () => { T.startBar = null; applyTrackLoop(true); }, T.startBar == null);
    sh.appendChild(sc);
    const bars = (sceneStartBeat(T.to + 1) - sceneStartBeat(T.from)) / 4;
    sh.appendChild(el('div', 'about', `Scenes ${T.from + 1}–${T.to + 1} last ${bars} bar${bars === 1 ? '' : 's'}, so the track loops bars ${sb + 1}–${sb + bars} (${sb} bars in to bar ${sb + bars}) while those scenes loop. The scene loop is set to match.`));
  } else if (T.mode === 'section') sh.appendChild(el('div', 'about', 'Drag across the waveform to choose the section (it snaps to bars). Double-tap the timeline to go back to the whole track.'));
  else if (T.mode === 'all') sh.appendChild(el('div', 'about', 'The track plays from beginning to end, then starts again. Scenes follow the song position.'));
  $('#sceneModal').classList.add('open');
}

function detectTempoAsync(mono, sr) {
  return new Promise(resolve => {
    try {
      const src = detectTempo.toString() + '\nonmessage = e => postMessage(detectTempo(e.data.s, e.data.sr));';
      const w = new Worker(URL.createObjectURL(new Blob([src], { type: 'text/javascript' })));
      w.onmessage = e => { resolve(e.data); w.terminate(); };
      w.onerror = () => { resolve(detectTempo(mono, sr)); w.terminate(); };
      w.postMessage({ s: mono, sr });
    } catch (e) { resolve(detectTempo(mono, sr)); }
  });
}
const TRACK_VIDEO_EXT = ['mp4', 'mov', 'm4v'];
const isVideoFile = f => (f.type || '').startsWith('video') || TRACK_VIDEO_EXT.includes(((/\.([^.]+)$/.exec(f.name || '') || [])[1] || '').toLowerCase());
/** Loads a song onto the track lane. Video files (MP4, MOV, M4V) work too: their audio track is extracted and the
    picture is ignored (load the video into a slot if you want to see it). */
async function loadTrack(file) {
  audioEnsure();
  const video = isVideoFile(file);
  if (video) toast('Extracting the audio from ' + file.name + '…');
  let buf;
  try { buf = await A.ctx.decodeAudioData(await file.arrayBuffer()); }
  catch (e) { return toast(video ? 'No audio found in that video (or this browser can’t read its audio codec)' : 'Could not decode that audio file'); }
  if (!buf || !buf.length) return toast(video ? 'That video has no audio track' : 'That audio file is empty');
  trackPause(); trackStopNode();
  Object.assign(track, { buffer: buf, name: file.name.replace(/\.[^.]+$/, ''), duration: buf.duration, startPos: 0, loop: { on: false, a: 0, b: 0 }, detecting: true });
  const c0 = buf.getChannelData(0), c1 = buf.numberOfChannels > 1 ? buf.getChannelData(1) : null;
  const mono = new Float32Array(buf.length);
  for (let i = 0; i < mono.length; i++) mono[i] = c1 ? (c0[i] + c1[i]) * 0.5 : c0[i];
  const NP = 1600, peaks = new Float32Array(NP), step = Math.max(1, Math.floor(mono.length / NP));
  for (let p = 0; p < NP; p++) { let m = 0; for (let i = p * step, e = Math.min(mono.length, (p + 1) * step); i < e; i++) { const v = Math.abs(mono[i]); if (v > m) m = v; } peaks[p] = m; }
  track.peaks = peaks;
  track.env = energyEnvelope(mono, buf.sampleRate);
  renderTrackInfo(); toast('Detecting tempo…');
  const r = await detectTempoAsync(mono, buf.sampleRate);
  Object.assign(track, { bpm: r.bpm, offset: r.offset, confidence: r.confidence, detecting: false });
  S.bpm = r.bpm; dirty();
  applyTrackLoop(false);
  toast(`${r.bpm} BPM detected${r.confidence < 1.5 ? ' (low confidence — check with ÷2 / ×2)' : ''}`);
}
/* ---------- song sections (JavaScript port of native/VectaCore/src/sections.rs — keep the two in step) */
const SECTION_HOP = 0.1;
/** [bass, all, treble] log energies per 100 ms frame, flattened (3 numbers per frame). */
function energyEnvelope(x, sr) {
  if (sr < 1000 || !x.length) return new Float32Array(0);
  const hop = Math.max(1, Math.round(sr * SECTION_HOP)), n = Math.floor(x.length / hop), a = 1 - Math.exp(-2 * Math.PI * 150 / sr), out = new Float32Array(n * 3);
  let lp = 0;
  for (let f = 0; f < n; f++) {
    let el = 0, ea = 0, eh = 0;
    for (let i = f * hop, e = (f + 1) * hop; i < e; i++) { const v = x[i]; lp += a * (v - lp); el += lp * lp; ea += v * v; const h = v - lp; eh += h * h; }
    const k = 1000 / hop; out[f * 3] = Math.log(1 + el * k); out[f * 3 + 1] = Math.log(1 + ea * k); out[f * 3 + 2] = Math.log(1 + eh * k);
  }
  return out;
}
const phraseWeight = b => b % 8 === 0 ? 1 : b % 4 === 0 ? .85 : b % 2 === 0 ? .55 : .35;
/** First bar of every section (bar 0 = first downbeat). count 0 = automatic. */
function detectSections(env, hop, bpm, offset, count) {
  const nf = env.length / 3, barLen = 240 / Math.max(bpm, 1), dur = nf * hop;
  const nb = Math.max(0, Math.floor((dur - Math.max(offset, 0)) / barLen));
  if (nb < 8 || !nf) return [0];
  const bars = Array.from({ length: nb }, () => [0, 0, 0]), cnt = new Array(nb).fill(0);
  for (let i = 0; i < nf; i++) {
    const t = (i + .5) * hop - offset; if (t < 0) continue;
    const b = Math.floor(t / barLen); if (b >= nb) break;
    for (let d = 0; d < 3; d++) bars[b][d] += env[i * 3 + d]; cnt[b]++;
  }
  for (let b = 0; b < nb; b++) if (cnt[b]) for (let d = 0; d < 3; d++) bars[b][d] /= cnt[b];
  for (let d = 0; d < 3; d++) {
    const mean = bars.reduce((s2, v) => s2 + v[d], 0) / nb, sd = Math.max(1e-4, Math.sqrt(bars.reduce((s2, v) => s2 + (v[d] - mean) ** 2, 0) / nb));
    bars.forEach(v => v[d] = (v[d] - mean) / sd);
  }
  const score = new Array(nb).fill(0);
  for (let b = 2; b < nb - 1; b++) {
    const w = Math.min(4, b, nb - b); let nov = 0;
    for (let d = 0; d < 3; d++) { let l = 0, r = 0; for (let k = 0; k < w; k++) { l += bars[b - 1 - k][d]; r += bars[b + k][d]; } nov += Math.abs((r - l) / w); }
    score[b] = nov * phraseWeight(b);
  }
  const cand = []; for (let b = 2; b < nb - 1; b++) cand.push(b);
  if (!cand.length) return [0];
  const mean = cand.reduce((s2, b) => s2 + score[b], 0) / cand.length, sd = Math.sqrt(cand.reduce((s2, b) => s2 + (score[b] - mean) ** 2, 0) / cand.length);
  const auto = !count, want = auto ? 31 : clamp(count, 1, 32) - 1, minGap = auto ? 8 : clamp(Math.floor(nb / (count * 2)), 2, 8), thr = auto ? mean + .5 * sd : -Infinity;
  const order = cand.filter(b => score[b] > thr && (!auto || (score[b] >= score[b - 1] && score[b] >= (score[b + 1] || 0))))
    .sort((a, b) => score[b] - score[a] || a - b);
  const picked = [], edge = Math.min(minGap, 4);
  for (const b of order) { if (picked.length >= want) break; if (b < edge || nb - b < edge) continue; if (picked.every(p => Math.abs(p - b) >= minGap)) picked.push(b); }
  return [0, ...picked.sort((a, b) => a - b)];
}
/** Splits the song into scenes at its section changes (count 0 = automatic); each scene lasts its section. */
function sectionsToScenes(count) {
  if (!track.buffer || !track.env) return toast('Load a track first');
  const starts = detectSections(track.env, SECTION_HOP, track.bpm, track.offset, count).slice(0, MAX_SCENES);
  const totalBars = Math.max(1, Math.floor(secToBeat(track.duration) / 4));
  const lens = starts.map((b, i) => Math.max(1, (i + 1 < starts.length ? starts[i + 1] : totalBars) - b));
  const n = lens.length;
  while (nScenes() < n) addScene();
  while (nScenes() > n && S.layers.every(L => !L.clips[nScenes() - 1])) { S.scenes.pop(); S.layers.forEach(L => L.clips.pop()); }
  S.scenes.forEach((sc, i) => sc.bars = i < n ? lens[i] : sc.bars);
  S.seq.start = 0; S.seq.end = -1; Object.assign(TL(), { mode: 'all' }); applyTrackLoop(false);
  gridDirty = true; dirty();
  toast(`${n} section${n === 1 ? '' : 's'} → scenes: ${lens.map(l => l + ' bars').join(' · ')}`.slice(0, 160));
}
function fitScenesToTrack() {
  if (!track.buffer) return toast('Load a track first');
  const bars = Math.max(1, Math.floor(secToBeat(track.duration) / 4));
  let per = 8, n = Math.ceil(bars / per);
  if (n > MAX_SCENES) { per = Math.ceil(bars / MAX_SCENES / 4) * 4; n = Math.ceil(bars / per); }
  while (nScenes() < n) addScene();
  while (nScenes() > n && S.layers.every(L => !L.clips[nScenes() - 1])) S.scenes.pop(), S.layers.forEach(L => L.clips.pop());
  S.scenes.forEach(s => s.bars = per);
  S.seq.start = 0; S.seq.end = -1;
  gridDirty = true; dirty();
  toast(`${bars} bars → ${nScenes()} scenes × ${per} bars`);
}
function renderTrackInfo() {
  $('#trkName').textContent = track.buffer ? track.name : 'No track loaded';
  $('#trkBpm').textContent = track.buffer ? (track.detecting ? 'detecting…' : `${track.bpm} BPM · ${Math.round(Math.min(1, track.confidence / 4) * 100)}%`) : 'Load a song to sync scenes, loop sections and detect tempo';
  $('#trkLoop').classList.toggle('on', !!track.buffer && TL().mode !== 'once');
  $('#trkLoop').textContent = track.buffer ? '⟲ ' + trackLoopLabel() : '⟲';
}
function drawTrack() {
  const cv = $('#trkCv'); if (!cv) return;
  const dpr = window.devicePixelRatio || 1, W = Math.round(cv.clientWidth * dpr), H = Math.round(cv.clientHeight * dpr);
  if (!W || !H) return;
  if (cv.width !== W || cv.height !== H) { cv.width = W; cv.height = H; }
  const x = cv.getContext('2d'), cs = getComputedStyle(document.documentElement);
  const col = n => cs.getPropertyValue(n).trim();
  x.fillStyle = col('--bg'); x.fillRect(0, 0, W, H);
  const band = Math.round(14 * dpr);
  if (!track.buffer) { x.fillStyle = col('--muted'); x.font = `${12 * dpr}px system-ui`; x.fillText('Tap “Track…” to load a song. Scenes appear here as blocks of bars.', 10 * dpr, H / 2 + 4 * dpr); return; }
  const D = track.duration, tx = t => t / D * W;
  // scene blocks along the timeline (repeating per the loop setting once the scenes run out)
  const total = sceneStartBeat(nScenes());
  if (TL().mode === 'scenes') {
    // only the synced section: the scenes in the loop, drawn over the track bars they're locked to
    for (let k = TL().from; k <= TL().to; k++) {
      const a = tx(sceneBeatToSec(sceneStartBeat(k))), b = tx(sceneBeatToSec(sceneStartBeat(k + 1)));
      x.fillStyle = k % 2 ? col('--accent2') : col('--accent'); x.globalAlpha = k === seq.scene && seq.playing ? 1 : .75;
      x.fillRect(a, 0, Math.max(1, b - a - dpr), band); x.globalAlpha = 1;
      if (b - a > 26 * dpr) { x.fillStyle = col('--accentText'); x.font = `bold ${10 * dpr}px system-ui`; x.fillText('S' + (k + 1), a + 3 * dpr, band - 3 * dpr); }
    }
  } else
  for (let beat = 0, guard = 0; beatToSec(beat) < D && guard < 4000; guard++) {
    const k = sceneAtBeat(beat);
    let end = sceneStartBeat(k + 1); if (S.seq.loop && beat >= total) end = beat + sceneBars(k) * 4 - ((beat - sceneStartBeat(k)) % (sceneBars(k) * 4));
    if (end <= beat) end = beat + sceneBars(k) * 4;
    const a = tx(sceneBeatToSec(beat)), b = tx(sceneBeatToSec(end));
    const past = !S.seq.loop && beat >= total;
    x.fillStyle = past ? col('--line') : (k % 2 ? col('--accent2') : col('--accent')); x.globalAlpha = past ? .5 : (k === seq.scene && seq.playing ? 1 : .75);
    x.fillRect(a, 0, Math.max(1, b - a - dpr), band);
    x.globalAlpha = 1;
    if (b - a > 26 * dpr) { x.fillStyle = col('--accentText'); x.font = `bold ${10 * dpr}px system-ui`; x.fillText('S' + (k + 1), a + 3 * dpr, band - 3 * dpr); }
    beat = past ? end + 1e9 : end;
  }
  // bar grid
  const pxPerBar = tx(beatToSec(4)) - tx(beatToSec(0));
  if (pxPerBar > 3) for (let bar = 0; beatToSec(bar * 4) < D; bar++) { const xx = tx(beatToSec(bar * 4)); x.fillStyle = col('--line'); x.globalAlpha = bar % 4 ? .35 : .9; x.fillRect(xx, band, 1, H - band); }
  x.globalAlpha = 1;
  // waveform
  const mid = band + (H - band) / 2, amp = (H - band) / 2 - 2;
  x.fillStyle = col('--muted');
  for (let i = 0; i < W; i++) { const p = track.peaks[Math.floor(i / W * track.peaks.length)] || 0; x.fillRect(i, mid - p * amp, 1, Math.max(1, p * amp * 2)); }
  // loop region + playhead
  if (track.loop.on) { x.fillStyle = col('--accent'); x.globalAlpha = .22; x.fillRect(tx(track.loop.a), band, tx(track.loop.b) - tx(track.loop.a), H - band); x.globalAlpha = 1; x.fillRect(tx(track.loop.a), band, 2 * dpr, H - band); x.fillRect(tx(track.loop.b) - 2 * dpr, band, 2 * dpr, H - band); }
  x.fillStyle = col('--text'); x.fillRect(tx(trackPos()) - dpr, 0, 2 * dpr, H);
}
function wireTrack() {
  const cv = $('#trkCv');
  const snapBar = s => beatToSec(Math.round(secToBeat(s) / 4) * 4);
  const snapBeat = s => beatToSec(Math.round(secToBeat(s)));
  let down = null, lastTap = 0;
  cv.addEventListener('pointerdown', e => {
    if (!track.buffer) return $('#trackIn').click();
    audioEnsure(); cv.setPointerCapture(e.pointerId);
    const r = cv.getBoundingClientRect(), t = (e.clientX - r.left) / r.width * track.duration;
    down = { x: e.clientX, t, band: e.clientY - r.top < 14, dragged: false };
  });
  cv.addEventListener('pointermove', e => {
    if (!down || down.band) return;
    if (Math.abs(e.clientX - down.x) > 8) {
      down.dragged = true;
      const r = cv.getBoundingClientRect(), t = clamp((e.clientX - r.left) / r.width * track.duration, 0, track.duration);
      track.loop = { on: true, a: snapBar(Math.min(down.t, t)), b: snapBar(Math.max(down.t, t)) };
    }
  });
  cv.addEventListener('pointerup', () => {
    if (!down) return; const d = down; down = null;
    const now = performance.now();
    if (d.band) { const k = sceneAtBeat(secToBeat(d.t) + trackShift()); S.sel.c = k; loopScenesOnTrack(k, k); updateGridState(); return; }
    if (d.dragged) { if (track.loop.b - track.loop.a < 0.1) { TL().mode = 'all'; } else Object.assign(TL(), { mode: 'section', a: track.loop.a, b: track.loop.b }); applyTrackLoop(false); toast(trackLoopLabel()); return; }
    if (now - lastTap < 300) { TL().mode = 'all'; applyTrackLoop(false); toast('Whole track'); }
    else trackSeek(snapBeat(d.t));
    lastTap = now;
  });
  $('#trkLoad').onclick = () => $('#trackIn').click();
  $('#trkPlay').onclick = () => { trackToggle(); };
  $('#trkLoop').onclick = () => openTrackSheet();
  $('#trkStop').onclick = () => trackStop();
  $('#trkHalf').onclick = () => { if (!track.buffer) return; track.bpm = Math.round(track.bpm / 2 * 10) / 10; S.bpm = track.bpm; renderTrackInfo(); dirty(); };
  $('#trkDbl').onclick = () => { if (!track.buffer) return; track.bpm = Math.round(track.bpm * 2 * 10) / 10; S.bpm = track.bpm; renderTrackInfo(); dirty(); };
  $('#trkEarlier').onclick = () => { track.offset -= 60 / track.bpm / 8; };
  $('#trkLater').onclick = () => { track.offset += 60 / track.bpm / 8; };
  $('#trkFit').onclick = fitScenesToTrack;
  $('#trackIn').onchange = e => { const f = e.target.files[0]; if (f) loadTrack(f); e.target.value = ''; };
  // drop an audio or video file on the track lane to load it (videos give their audio)
  const bar = $('#trackBar');
  bar.addEventListener('dragover', e => { if ([...(e.dataTransfer?.items || [])].some(i => i.kind === 'file')) { e.preventDefault(); bar.classList.add('dropping'); } });
  bar.addEventListener('dragleave', () => bar.classList.remove('dropping'));
  bar.addEventListener('drop', e => { bar.classList.remove('dropping'); const f = [...(e.dataTransfer?.files || [])][0]; if (!f) return; e.preventDefault(); loadTrack(f); });
}

/* ============================================================ SCENE EDITOR SHEET */
function openSceneSheet(c) {
  const sh = $('#sceneSheet'); sh.innerHTML = '';
  const sc = S.scenes[c];
  const h = el('h2'); h.innerHTML = `Scene ${c + 1}<span class="spacer"></span>`; const x = el('button', 'cbtn', 'Done'); x.onclick = () => $('#sceneModal').classList.remove('open'); h.appendChild(x); sh.appendChild(h);
  const nm = el('input', 'tin'); nm.placeholder = 'Scene name (optional)'; nm.value = sc.name || ''; nm.oninput = () => { sc.name = nm.value; gridDirty = true; dirty(); }; sh.appendChild(nm);
  sh.appendChild(el('h4', null, 'Length'));
  const bc = el('div', 'chips');
  [1, 2, 4, 8, 16, 32, 64].forEach(n => { const b = el('button', 'chip' + (sc.bars === n ? ' on' : ''), n + (n === 1 ? ' bar' : ' bars')); b.onclick = () => { sc.bars = n; gridDirty = true; dirty(); openSceneSheet(c); }; bc.appendChild(b); });
  sh.appendChild(bc);
  sh.appendChild(el('div', 'about', `Starts at bar ${sceneStartBeat(c) / 4 + 1}${track.buffer ? ` · ${fmtTime(beatToSec(sceneStartBeat(c)))} in “${track.name}”` : ''}`));
  sh.appendChild(el('h4', null, 'Playback'));
  const pc = el('div', 'chips');
  const add = (t, fn, on) => { const b = el('button', 'chip' + (on ? ' on' : ''), t); b.onclick = () => { fn(); openSceneSheet(c); }; pc.appendChild(b); };
  add('▶ Play scenes from here', () => seqPlay(c));
  const stp = el('button', 'chip' + (seq.playing ? ' on' : ''), '■ Stop'); stp.disabled = !seq.playing;
  stp.setAttribute('aria-label', 'Stop the scenes'); stp.onclick = () => { seqStop(); openSceneSheet(c); }; pc.appendChild(stp);
  add('Trigger now', () => triggerScene(c));
  sh.appendChild(pc);
  sh.appendChild(el('h4', null, 'Loop'));
  const lc = el('div', 'chips'); const [la, lb] = loopRange();
  const addL = (t, fn, on) => { const b = el('button', 'chip' + (on ? ' on' : ''), t); b.onclick = () => { fn(); S.seq.loop = true; dirty(); gridDirty = true; updateSeqButton(); openSceneSheet(c); }; lc.appendChild(b); };
  addL('Loop starts here', () => { S.seq.start = c; if (S.seq.end >= 0 && S.seq.end < c) S.seq.end = c; }, S.seq.loop && la === c);
  addL('Loop ends here', () => { S.seq.end = c; if (S.seq.start > c) S.seq.start = c; }, S.seq.loop && lb === c);
  addL('Loop only this scene', () => { S.seq.start = c; S.seq.end = c; }, S.seq.loop && la === c && lb === c);
  const clr = el('button', 'chip', 'Loop all scenes (end → first)'); clr.onclick = () => { S.seq.start = 0; S.seq.end = -1; S.seq.loop = true; dirty(); gridDirty = true; updateSeqButton(); openSceneSheet(c); }; lc.appendChild(clr);
  const off = el('button', 'chip' + (!S.seq.loop ? ' on' : ''), 'Loop off'); off.onclick = () => { S.seq.loop = false; dirty(); gridDirty = true; updateSeqButton(); openSceneSheet(c); }; lc.appendChild(off);
  const tl = el('button', 'chip' + (TL().mode === 'scenes' && TL().from === c && TL().to === c ? ' on' : ''), 'Loop the track with this scene…'); tl.onclick = () => { loopScenesOnTrack(c, c); openTrackSheet(); }; lc.appendChild(tl);
  const tl2 = el('button', 'chip', 'Loop the track from Scene 1 to here…'); tl2.onclick = () => { loopScenesOnTrack(0, c); openTrackSheet(); }; lc.appendChild(tl2);
  sh.appendChild(lc);
  sh.appendChild(el('h4', null, 'Edit'));
  const ec = el('div', 'chips');
  const ins = el('button', 'chip', '+ Insert scene after'); ins.onclick = () => { addScene(c + 1); openSceneSheet(c); }; ec.appendChild(ins);
  const del = el('button', 'chip', 'Delete scene'); del.onclick = () => { if (confirm(`Delete Scene ${c + 1} and its clips?`)) { deleteScene(c); $('#sceneModal').classList.remove('open'); } }; ec.appendChild(del);
  sh.appendChild(ec);
  $('#sceneModal').classList.add('open');
}
const fmtTime = s => `${Math.floor(s / 60)}:${String(Math.floor(s % 60)).padStart(2, '0')}`;

