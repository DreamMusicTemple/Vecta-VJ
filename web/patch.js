/* ============================================================ PATCH CLIPS — node routing
   A patch clip is a small graph of nodes: Sources (generators / code sources), Effects (processors / code
   effects), Mix (blend two inputs), Feedback (previous frame of its input — the only way to make a loop),
   Layer (another layer's output this frame) and Out. Same model as native/Shared/Model/Patch.swift. */
const PATCH_NODE_TYPES = [['gen', 'Source'], ['fx', 'Effect'], ['mix', 'Mix'], ['feedback', 'Feedback'], ['layer', 'Layer input'], ['out', 'Out']];
function patchNodeInputs(n) { return n.type === 'mix' ? 2 : (n.type === 'fx' || n.type === 'feedback' || n.type === 'out') ? 1 : 0; }
function patchParamDefs(n) {
  if (n.type === 'gen') return GENS[n.key] ? GENS[n.key].params : [];
  if (n.type === 'fx') return FX[n.key] ? FX[n.key].params : [];
  if (n.type === 'mix') return [['Mix', 0, 1, .5]];
  if (n.type === 'feedback') return [['Fade', 0, 1, .92]];
  return [];
}
function patchNodeName(n) {
  if (n.type === 'gen') return GENS[n.key] ? GENS[n.key].name : n.key;
  if (n.type === 'fx') return FX[n.key] ? FX[n.key].name : n.key;
  if (n.type === 'mix') return 'Mix · ' + BLENDS[n.mode || 0];
  if (n.type === 'layer') return 'Layer ' + ((n.layer || 0) + 1);
  return (PATCH_NODE_TYPES.find(t => t[0] === n.type) || [0, n.type])[1];
}
function newPatchNode(type, key, x, y) {
  const n = { id: 'n' + uid(), type, x: x || 0, y: y || 0, params: {}, mods: {} };
  if (key != null) n.key = key;
  if (type === 'mix') n.mode = 1;
  if (type === 'layer') n.layer = 0;
  patchParamDefs(n).forEach(d => n.params[d[0]] = d[3]);
  return n;
}
/** Starter: Tunnel → Kaleidoscope → Mix(add) ← Feedback ← Mix, Mix → Out. */
function starterPatch() {
  const g = newPatchNode('gen', 'tunnel', 20, 30), k = newPatchNode('fx', 'kaleido', 200, 30), m = newPatchNode('mix', null, 380, 60), f = newPatchNode('feedback', null, 380, 190), o = newPatchNode('out', null, 560, 60);
  f.params.Fade = .85;
  return { nodes: [g, k, m, f, o], links: [{ from: g.id, to: k.id, port: 0 }, { from: k.id, to: m.id, port: 0 }, { from: f.id, to: m.id, port: 1 }, { from: m.id, to: f.id, port: 0 }, { from: m.id, to: o.id, port: 0 }] };
}
const PATCH = { state: new Map() };
function patchState(clip, w, h) {
  let st = PATCH.state.get(clip.id);
  if (st && (st.w !== w || st.h !== h)) { st.tex.forEach(freeTarget); st.prev.forEach(freeTarget); st = null; }
  if (!st) { st = { w, h, tex: new Map(), prev: new Map() }; PATCH.state.set(clip.id, st); }
  return st;
}
function patchTarget(map, id, w, h) { let t = map.get(id); if (!t) { t = target(w, h); map.set(id, t); } return t; }
function patchInput(g, id, port) { const l = g.links.find(l => l.to === id && (l.port || 0) === port); return l ? l.from : null; }
/** True when linking from → to would create a loop that doesn't pass through a Feedback node. */
function patchMakesCycle(g, from, to) {
  const seen = new Set(), stack = [from];
  while (stack.length) { const id = stack.pop(); if (id === to) return true; if (seen.has(id)) continue; seen.add(id); const n = g.nodes.find(x => x.id === id); if (!n || n.type === 'feedback') continue; g.links.filter(l => l.to === id).forEach(l => stack.push(l.from)); }
  return false;
}
function clearTarget(t) { gl.bindFramebuffer(gl.FRAMEBUFFER, t.fb); gl.viewport(0, 0, t.w, t.h); gl.clearColor(0, 0, 0, 1); gl.clear(gl.COLOR_BUFFER_BIT); }
function renderPatch(clip, dst) {
  const g = clip.patch; if (!g || !g.nodes) { clearTarget(dst); return; }
  const st = patchState(clip, dst.w, dst.h), memo = new Map(), visiting = new Set();
  const black = patchTarget(st.tex, '_black', dst.w, dst.h); clearTarget(black);
  const ev = id => {
    if (id == null) return black;
    if (memo.has(id)) return memo.get(id);
    const n = g.nodes.find(x => x.id === id); if (!n || visiting.has(id)) return black;
    if (n.type === 'feedback') { const p = patchTarget(st.prev, id, dst.w, dst.h); memo.set(id, p); return p; }
    visiting.add(id);
    const t = patchTarget(st.tex, id, dst.w, dst.h); let out = t;
    if (n.type === 'gen') {
      const gd = GENS[n.key];
      if (!gd) clearTarget(t); else if (gd.isf) renderISF(gd.isf, n, null, t, clip.t); else draw(P['g_' + n.key], t, { uT: clip.t, uP: pArr(n, gd.params) }, { 2: specTex, 4: waveTex });
    } else if (n.type === 'fx') {
      const src = ev(patchInput(g, id, 0));
      if (FX[n.key]) applyFx({ id: n.id, type: n.key, params: n.params, mods: n.mods, on: true }, src, t); else out = src;
    } else if (n.type === 'mix') {
      const a = ev(patchInput(g, id, 0)), b = ev(patchInput(g, id, 1));
      draw(P.comp, t, { uOpacity: effVal(n, ['Mix', 0, 1, .5]), uMode: n.mode || 0 }, { 0: b.tex, 1: a.tex });
    } else if (n.type === 'layer') {
      const L = S.layers[n.layer || 0]; out = (L && L._out) ? L._out : black;
    } else if (n.type === 'out') out = ev(patchInput(g, id, 0));
    visiting.delete(id); memo.set(id, out); return out;
  };
  const outNode = g.nodes.find(n => n.type === 'out');
  const res = outNode ? ev(outNode.id) : black;
  draw(P.blit, dst, null, { 0: res.tex });
  // feedback nodes capture their input for next frame
  g.nodes.filter(n => n.type === 'feedback').forEach(n => { const src = ev(patchInput(g, n.id, 0)); const p = patchTarget(st.prev, n.id, dst.w, dst.h); if (src === p) return; draw(P.out, p, { uOpacity: effVal(n, ['Fade', 0, 1, .92]), uMode: 0 }, { 0: src.tex }); });
}
/** Inspector: node list + parameters of the selected node; the full editor opens in a docked sheet. */
const patchUI = { sel: null, connecting: null };
function patchCard(body, clip) {
  const g = clip.patch; if (!g) return;
  const card = el('div', 'card'); card.style.width = '19rem'; const h = el('div', 'chead'); const t = el('h3'); t.textContent = 'Patch';
  const ed = el('button', 'cbtn on', 'Edit nodes'); ed.onclick = () => openPatchEditor(clip); h.append(t, ed); card.appendChild(h);
  const b = el('div', 'cbody');
  g.nodes.forEach(n => { const r = el('button', 'litem' + (patchUI.sel === n.id ? ' on' : '')); r.textContent = patchNodeName(n); r.onclick = () => { patchUI.sel = n.id; renderInspector(); }; b.appendChild(r); });
  card.appendChild(b); body.appendChild(card);
  const n = g.nodes.find(x => x.id === patchUI.sel);
  if (n && patchParamDefs(n).length) {
    const li = S.sel.l, ci = S.sel.c;
    const pc = el('div', 'card'); pc.innerHTML = '<div class="chead"><h3></h3></div>'; pc.querySelector('h3').textContent = patchNodeName(n); const pb = el('div', 'cbody');
    patchParamDefs(n).forEach(d => paramRow(pb, n, d, `L${li}.C${ci}.n.${n.id}.${d[0]}`, inspRefreshers));
    pc.appendChild(pb); body.appendChild(pc);
  }
}
function openPatchEditor(clip) {
  const g = clip.patch; const modal = $('#patchModal'); const sh = $('#patchSheet'); sh.innerHTML = '';
  modal.classList.add('codelab');
  const h = el('h2'); h.innerHTML = 'Patch · nodes<span class="spacer"></span>'; const x = el('button', 'cbtn', 'Done'); x.onclick = () => { modal.classList.remove('open'); patchUI.connecting = null; renderInspector(); }; h.appendChild(x); sh.appendChild(h);
  const tools = el('div', 'clrow');
  const pick = (label, opts, onPick) => { const s = el('select', 'tin tsel'); s.setAttribute('aria-label', label); s.appendChild(Object.assign(el('option', null, label), { value: '' })); opts.forEach(([k, n]) => { const o = el('option', null, n); o.value = k; s.appendChild(o); }); s.onchange = () => { if (s.value) onPick(s.value); s.value = ''; }; return s; };
  const place = () => ({ x: 20 + (g.nodes.length * 37) % 300, y: 20 + (g.nodes.length * 53) % 200 });
  const addN = n => { g.nodes.push(n); patchUI.sel = n.id; dirty(); paint(); };
  tools.appendChild(pick('+ Source', Object.keys(GENS).map(k => [k, GENS[k].name]), k => { const p = place(); addN(newPatchNode('gen', k, p.x, p.y)); }));
  tools.appendChild(pick('+ Effect', Object.keys(FX).map(k => [k, FX[k].name]), k => { const p = place(); addN(newPatchNode('fx', k, p.x, p.y)); }));
  const addB = (lbl, type) => { const b = el('button', 'chip', lbl); b.onclick = () => { const p = place(); addN(newPatchNode(type, null, p.x, p.y)); }; tools.appendChild(b); };
  addB('+ Mix', 'mix'); addB('+ Feedback', 'feedback'); addB('+ Layer input', 'layer');
  if (!g.nodes.some(n => n.type === 'out')) addB('+ Out', 'out');
  sh.appendChild(tools);
  const hint = el('div', 'empty-note'); sh.appendChild(hint);
  const area = el('div', 'patcharea'); const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); svg.classList.add('patchlinks'); area.appendChild(svg); sh.appendChild(area);
  const side = el('div', 'patchside'); sh.appendChild(side);
  function portPos(n, kind, port) { const ne = area.querySelector(`[data-node="${n.id}"]`); if (!ne) return { x: 0, y: 0 }; const pe = ne.querySelector(kind === 'out' ? '.pout' : `.pin[data-port="${port}"]`); const r = pe.getBoundingClientRect(), ar = area.getBoundingClientRect(); return { x: r.left + r.width / 2 - ar.left + area.scrollLeft, y: r.top + r.height / 2 - ar.top + area.scrollTop }; }
  function paintLinks() {
    svg.innerHTML = ''; svg.setAttribute('width', area.scrollWidth); svg.setAttribute('height', area.scrollHeight);
    g.links.forEach(l => { const a = g.nodes.find(n => n.id === l.from), b2 = g.nodes.find(n => n.id === l.to); if (!a || !b2) return; const p0 = portPos(a, 'out'), p1 = portPos(b2, 'in', l.port || 0); const dx = Math.max(40, Math.abs(p1.x - p0.x) / 2); const path = document.createElementNS('http://www.w3.org/2000/svg', 'path'); path.setAttribute('d', `M${p0.x},${p0.y} C${p0.x + dx},${p0.y} ${p1.x - dx},${p1.y} ${p1.x},${p1.y}`); path.setAttribute('class', a.type === 'feedback' || b2.type === 'feedback' ? 'fb' : ''); svg.appendChild(path); });
  }
  function paint() {
    [...area.querySelectorAll('.pnode')].forEach(e => e.remove());
    hint.textContent = patchUI.connecting ? 'Now tap an input (left dot) to connect — or tap the same output to cancel.' : 'Drag nodes by their title. Tap an output (right dot), then an input (left dot) to connect. Tap a connected input to unplug it. Loops need a Feedback node.';
    g.nodes.forEach(n => {
      const ne = el('div', 'pnode t-' + n.type + (patchUI.sel === n.id ? ' sel' : '')); ne.dataset.node = n.id; ne.style.left = n.x + 'px'; ne.style.top = n.y + 'px';
      const tt = el('div', 'ptitle'); tt.textContent = patchNodeName(n); ne.appendChild(tt);
      const ins = el('div', 'pins'); for (let i = 0; i < patchNodeInputs(n); i++) { const pi = el('button', 'pin' + (patchInput(g, n.id, i) ? ' on' : ''), n.type === 'mix' ? (i ? 'B' : 'A') : ''); pi.dataset.port = i; pi.setAttribute('aria-label', 'Input ' + (i + 1) + ' of ' + patchNodeName(n));
        pi.onclick = e => { e.stopPropagation(); if (patchUI.connecting) { const from = patchUI.connecting; if (from === n.id) return; if (patchMakesCycle(g, from, n.id)) { toast('That makes a loop — put a Feedback node in it'); return; } g.links = g.links.filter(l => !(l.to === n.id && (l.port || 0) === i)); g.links.push({ from, to: n.id, port: i }); patchUI.connecting = null; dirty(); paint(); } else { g.links = g.links.filter(l => !(l.to === n.id && (l.port || 0) === i)); dirty(); paint(); } };
        ins.appendChild(pi); }
      ne.appendChild(ins);
      if (n.type !== 'out') { const po = el('button', 'pout' + (patchUI.connecting === n.id ? ' on' : '')); po.setAttribute('aria-label', 'Output of ' + patchNodeName(n)); po.onclick = e => { e.stopPropagation(); patchUI.connecting = patchUI.connecting === n.id ? null : n.id; paint(); }; ne.appendChild(po); }
      tt.addEventListener('pointerdown', e => { patchUI.sel = n.id; tt.setPointerCapture(e.pointerId); const sx = e.clientX, sy = e.clientY, ox = n.x, oy = n.y; tt.onpointermove = ev => { n.x = Math.max(0, ox + ev.clientX - sx); n.y = Math.max(0, oy + ev.clientY - sy); ne.style.left = n.x + 'px'; ne.style.top = n.y + 'px'; paintLinks(); }; tt.onpointerup = () => { tt.onpointermove = null; dirty(); paintSide(); [...area.querySelectorAll('.pnode')].forEach(e2 => e2.classList.toggle('sel', e2.dataset.node === n.id)); }; });
      area.appendChild(ne);
    });
    requestAnimationFrame(paintLinks); paintSide();
  }
  function paintSide() {
    side.innerHTML = ''; const n = g.nodes.find(x => x.id === patchUI.sel); if (!n) { side.appendChild(el('div', 'empty-note', 'Select a node to edit it.')); return; }
    side.appendChild(el('h4', null, patchNodeName(n)));
    if (n.type === 'mix') { const c = el('div', 'chips'); BLENDS.forEach((bn, i) => { const b = el('button', 'chip' + ((n.mode || 0) === i ? ' on' : ''), bn); b.onclick = () => { n.mode = i; dirty(); paint(); }; c.appendChild(b); }); side.appendChild(c); }
    if (n.type === 'layer') { const c = el('div', 'chips'); S.layers.forEach((L, i) => { const b = el('button', 'chip' + ((n.layer || 0) === i ? ' on' : ''), L.name); b.onclick = () => { n.layer = i; dirty(); paint(); }; c.appendChild(b); }); side.appendChild(c); side.appendChild(el('div', 'empty-note', 'Uses that layer’s output from this frame — pick a layer below this one.')); }
    const li = S.sel.l, ci = S.sel.c, list = [];
    patchParamDefs(n).forEach(d => paramRow(side, n, d, `L${li}.C${ci}.n.${n.id}.${d[0]}`, list));
    if (n.type !== 'out') { const del = el('button', 'chip', 'Delete node'); del.onclick = () => { g.nodes = g.nodes.filter(x => x !== n); g.links = g.links.filter(l => l.from !== n.id && l.to !== n.id); patchUI.sel = null; dirty(); paint(); }; side.appendChild(del); }
  }
  area.onclick = () => { if (patchUI.connecting) { patchUI.connecting = null; paint(); } };
  modal.classList.add('open'); paint();
}
