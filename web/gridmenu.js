/* ============================================================ GRID: clip menu, clipboard, drag & drop
   Hold a slot (clip or empty) and let go → menu: Cue, Play, Copy, Cut, Paste, Duplicate, Rename,
   Save to bank, Delete (empty slots: Paste, Load source, From a bank, Import file).
   Hold and move → drag the clip; drop it on another slot → Replace / Swap / Copy here (an empty slot: Move / Copy).
   Same behaviour as the iPad app (native/Shared/UI/ClipGrid.swift). */
const clipBoard = { clip: null };
/** True while a finger is down on a slot: the grid isn't rebuilt mid-gesture (it would drop the hold / drag). */
let gridGesture = false;
/** The click that ends a hold lands on the sheet's backdrop: ignore backdrop clicks just after a sheet opens. */
let sheetOpenedAt = 0;
/** Deep copy with fresh ids (clip, its effects and patch nodes), sharing the loaded media of the original. */
function cloneClip(c) {
  const cp = JSON.parse(JSON.stringify(c)); cp.id = uid(); cp.t = 0;
  (cp.fx || []).forEach(f => f.id = uid());
  if (cp.patch && cp.patch.nodes) { const map = {}; cp.patch.nodes.forEach(n => { const k = 'n' + uid(); map[n.id] = k; n.id = k; }); cp.patch.links.forEach(l => { l.from = map[l.from] || l.from; l.to = map[l.to] || l.to; }); }
  const m = media.get(c.id); if (m && m.kind !== 'text') media.set(cp.id, m);
  const th = thumbs.get(c.id); if (th) thumbs.set(cp.id, th);
  return cp;
}
/** After clips move, layers whose playing slot is now empty stop. */
function fixActive() { S.layers.forEach(L => { if (L.active >= 0 && !L.clips[L.active]) L.active = -1; }); }
function clipCopy(l, c) { const k = S.layers[l]?.clips[c]; if (!k) return; clipBoard.clip = cloneClip(k); toast('Copied ' + k.name); }
function clipCut(l, c) { const L = S.layers[l], k = L?.clips[c]; if (!k) return; clipBoard.clip = cloneClip(k); L.clips[c] = null; fixActive(); gridDirty = true; dirty(); renderInspector(); toast('Cut ' + k.name); }
function clipPaste(l, c) {
  const L = S.layers[l]; if (!L || !clipBoard.clip) return;
  const put = () => { L.clips[c] = cloneClip(clipBoard.clip); gridDirty = true; dirty(); selectSlot(l, c, { tab: 'clip' }); };
  if (L.clips[c] && !confirm(`Replace “${L.clips[c].name}” with “${clipBoard.clip.name}”?`)) return;
  put();
}
function clipDelete(l, c) { const L = S.layers[l]; if (!L || !L.clips[c]) return; L.clips[c] = null; fixActive(); gridDirty = true; dirty(); renderInspector(); }
function clipDuplicate(l, c) {
  const L = S.layers[l], k = L?.clips[c]; if (!k) return;
  const j = L.clips.findIndex((x, i) => i > c && !x); if (j < 0) return toast('No empty slot to the right');
  L.clips[j] = cloneClip(k); gridDirty = true; dirty();
}
function clipRename(l, c) { const k = S.layers[l]?.clips[c]; if (!k) return; const n = prompt('Clip name', k.name); if (n == null) return; k.name = n.trim().slice(0, 40) || k.name; gridDirty = true; dirty(); renderInspector(); }
/** Drop: from slot a onto slot b. mode = 'replace' | 'swap' | 'copy' | 'move'. */
function clipDrop(a, b, mode) {
  const LA = S.layers[a.l], LB = S.layers[b.l]; if (!LA || !LB) return;
  const ka = LA.clips[a.c], kb = LB.clips[b.c]; if (!ka) return;
  const wasPlaying = LA.active === a.c;
  if (mode === 'copy') LB.clips[b.c] = cloneClip(ka);
  else if (mode === 'swap') { LB.clips[b.c] = ka; LA.clips[a.c] = kb || null; if (wasPlaying && a.l === b.l) LA.active = b.c; else if (LB.active === b.c && a.l === b.l) LA.active = a.c; }
  else { LB.clips[b.c] = ka; LA.clips[a.c] = null; if (wasPlaying) { if (a.l === b.l) LA.active = b.c; else { LA.active = -1; LB.active = b.c; } } }
  fixActive(); gridDirty = true; dirty(); selectSlot(b.l, b.c, { tab: 'clip' });
}
/** Small action sheet (re-uses the scene sheet). */
function actionSheet(title, sub, actions) {
  const sh = $('#sceneSheet'); sh.innerHTML = '';
  const h = el('h2'); h.innerHTML = '<span></span><span class="spacer"></span>'; h.firstChild.textContent = title;
  const x = el('button', 'cbtn', 'Cancel'); x.onclick = () => $('#sceneModal').classList.remove('open'); h.appendChild(x); sh.appendChild(h);
  if (sub) sh.appendChild(el('div', 'about', sub));
  const list = el('div', 'actlist');
  actions.filter(Boolean).forEach(([label, fn, danger, off]) => { const b = el('button', 'litem' + (danger ? ' danger' : ''), label); if (off) { b.disabled = true; b.classList.add('off'); } b.onclick = () => { $('#sceneModal').classList.remove('open'); fn(); }; list.appendChild(b); });
  sh.appendChild(list); $('#sceneModal').classList.add('open'); sheetOpenedAt = performance.now();
}
/** Stop one clip: its layer goes dark (the other layers keep playing). */
function stopClip(l, c) {
  const L = S.layers[l]; if (!L || L.active !== c) return;
  L.active = -1; L._tr = null; pendingLaunch.delete(l); gridDirty = true; dirty(); toast('Stopped “' + (L.clips[c]?.name || 'clip') + '”');
}
function openClipMenu(l, c) {
  const L = S.layers[l]; if (!L) return; const k = L.clips[c];
  const where = `${L.name} · Scene ${c + 1}`;
  if (!k) {
    actionSheet('Empty slot', where, [
      clipBoard.clip && ['Paste “' + clipBoard.clip.name + '”', () => clipPaste(l, c)],
      ['Load a source…', () => { selectSlot(l, c, { tab: 'clip' }); openLib('sources'); }],
      ['From a bank…', () => { selectSlot(l, c, { tab: 'clip' }); openLib('banks'); }],
      ['Import a file (video, image, GIF)…', () => { selectSlot(l, c, { tab: 'clip' }); $('#fileIn').click(); }],
    ]);
    return;
  }
  actionSheet(k.name, where, [
    ['Cue (preview without playing)', () => { selectSlot(l, c, { tab: 'clip' }); toast('Cued'); }],
    [L.active === c ? 'Play from the start' : 'Play', () => { trigger(l, c); selectSlot(l, c, { tab: 'clip' }); }],
    ['■ Stop', () => stopClip(l, c), false, L.active !== c],
    ['Copy', () => clipCopy(l, c)],
    ['Cut', () => clipCut(l, c)],
    clipBoard.clip && ['Paste over this clip', () => clipPaste(l, c)],
    ['Duplicate to next empty slot', () => clipDuplicate(l, c)],
    ['Rename…', () => clipRename(l, c)],
    ['Save to a bank…', () => saveClipToBank(k)],
    ['Delete', () => clipDelete(l, c), true],
  ]);
}
function openDropMenu(a, b) {
  const ka = S.layers[a.l]?.clips[a.c], kb = S.layers[b.l]?.clips[b.c]; if (!ka) return;
  if (!kb) actionSheet(`Drop “${ka.name}”`, `${S.layers[b.l].name} · Scene ${b.c + 1} is empty`, [['Move here', () => clipDrop(a, b, 'move')], ['Copy here', () => clipDrop(a, b, 'copy')]]);
  else actionSheet(`Drop “${ka.name}” on “${kb.name}”`, 'Replace overwrites the clip there; Swap exchanges the two.', [
    ['Replace “' + kb.name + '”', () => clipDrop(a, b, 'replace'), true], ['Swap the two clips', () => clipDrop(a, b, 'swap')], ['Copy here (keep the original)', () => clipDrop(a, b, 'copy')]]);
}
/** Cell gestures: tap = play (empty: choose a source); hold = menu; hold + move = drag. */
function attachCellEvents(cell, li, c) {
  let timer = 0, armed = false, drag = null, sx = 0, sy = 0, pid = null;
  const ghostAt = e => { drag.g.style.left = e.clientX + 'px'; drag.g.style.top = e.clientY + 'px'; const t = document.elementFromPoint(e.clientX, e.clientY)?.closest?.('.cell'); document.querySelectorAll('.cell.droptarget').forEach(x => x !== t && x.classList.remove('droptarget')); if (t && t !== cell) t.classList.add('droptarget'); };
  const endDrag = e => {
    const t = e && document.elementFromPoint(e.clientX, e.clientY)?.closest?.('.cell');
    drag.g.remove(); cell.classList.remove('lifted'); document.querySelectorAll('.cell.droptarget').forEach(x => x.classList.remove('droptarget')); drag = null;
    if (t && t !== cell) openDropMenu({ l: li, c }, { l: +t.dataset.l, c: +t.dataset.c });
  };
  let stopTap = false;
  cell.addEventListener('pointerdown', e => {
    stopTap = !!e.target.closest?.('.cstop');
    if (stopTap) { e.stopPropagation(); return; }
    audioEnsure(); armed = false; sx = e.clientX; sy = e.clientY; pid = e.pointerId; gridGesture = true;
    timer = setTimeout(() => { armed = true; cell.classList.add('lifted'); try { cell.setPointerCapture(pid); } catch (er) { } }, 420);
  });
  cell.addEventListener('pointermove', e => {
    const d = Math.hypot(e.clientX - sx, e.clientY - sy);
    if (!armed) { if (d > 12) clearTimeout(timer); return; }
    if (!drag && d > 8 && S.layers[li]?.clips[c]) { const g = el('div', 'dragghost'); g.textContent = S.layers[li].clips[c].name; document.body.appendChild(g); drag = { g }; }
    if (drag) ghostAt(e);
  });
  // keep the grid from scrolling while a clip is lifted (Safari needs a non-passive touchmove)
  cell.addEventListener('touchmove', e => { if (armed) e.preventDefault(); }, { passive: false });
  cell.addEventListener('pointerup', e => {
    if (stopTap) { stopTap = false; if (e.target.closest?.('.cstop')) stopClip(li, c); return; }
    clearTimeout(timer); gridGesture = false;
    if (drag) { endDrag(e); armed = false; return; }
    if (armed) { armed = false; cell.classList.remove('lifted'); openClipMenu(li, c); return; }
    if (midiLearn) { learnPath = `trig:${li}:${c}`; toast('Press a MIDI pad to map'); return; }
    const L = S.layers[li];
    if (!L.clips[c]) { selectSlot(li, c, { tab: 'clip' }); openLib('sources'); return; }
    trigger(li, c); selectSlot(li, c, { tab: S.tab === 'audio' || S.tab === 'master' ? 'clip' : S.tab });
  });
  cell.addEventListener('pointercancel', () => { clearTimeout(timer); gridGesture = false; if (drag) endDrag(null); armed = false; cell.classList.remove('lifted'); });
  cell.addEventListener('contextmenu', e => e.preventDefault());
}
