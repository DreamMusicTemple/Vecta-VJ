/* ============================================================ ADVANCED OUTPUT
   Projection mapping with polygon slices. Each slice cuts a polygon out of the composition (Input) and draws it
   where it belongs on the stage (Output); the whole map can be moved, scaled and rotated too. Slices come from
   SVG files (every closed shape becomes a slice, no manual slicing) or are drawn by hand, and are saved with the
   set. A map can be exported to / imported from Vektur VJ's own XML format (VekturOutputMap). Points are kept
   in 0…1 of the output, origin top-left (like SVG). native/Shared/Model/OutputMap.swift has the same rules. */
function defaultOutputMap() { return { on: false, outlines: true, edit: 'output', x: 0, y: 0, scale: 1, rot: 0, sel: 0, slices: [] }; }
function outMap() { if (!S.output) S.output = defaultOutputMap(); return S.output; }
function newSlice(name, pts) {
  return { id: uid(), name: name || 'Slice', on: true, opacity: 1, mode: 'cut', input: pts.map(p => [p[0], p[1]]), output: pts.map(p => [p[0], p[1]]), x: 0, y: 0, scale: 1, rot: 0 };
}
/* ---------- geometry (identical in OutputMap.swift) */
function polyArea(pts) { let a = 0; for (let i = 0; i < pts.length; i++) { const p = pts[i], q = pts[(i + 1) % pts.length]; a += p[0] * q[1] - q[0] * p[1]; } return a / 2; }
function polyCentroid(pts) { let x = 0, y = 0; pts.forEach(p => { x += p[0]; y += p[1]; }); return [x / Math.max(1, pts.length), y / Math.max(1, pts.length)]; }
function polyBounds(pts) { let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity; pts.forEach(p => { x0 = Math.min(x0, p[0]); y0 = Math.min(y0, p[1]); x1 = Math.max(x1, p[0]); y1 = Math.max(y1, p[1]); }); return [x0, y0, x1, y1]; }
/** Ear clipping. Returns index triples (flat array). Works for any simple polygon, either winding. */
function triangulate(pts) {
  const n = pts.length; if (n < 3) return [];
  const pos = polyArea(pts) >= 0;
  const V = []; for (let i = 0; i < n; i++) V.push(pos ? i : n - 1 - i);
  const cr = (a, b, c) => (pts[b][0] - pts[a][0]) * (pts[c][1] - pts[b][1]) - (pts[b][1] - pts[a][1]) * (pts[c][0] - pts[b][0]);
  const inTri = (p, a, b, c) => {
    const s = (u, v, w) => (pts[v][0] - pts[u][0]) * (p[1] - pts[u][1]) - (pts[v][1] - pts[u][1]) * (p[0] - pts[u][0]);
    return s(a, b) >= 0 && s(b, c) >= 0 && s(c, a) >= 0;
  };
  const out = []; let guard = 0;
  while (V.length > 3 && guard++ < n * n) {
    let cut = false;
    for (let k = 0; k < V.length; k++) {
      const a = V[(k + V.length - 1) % V.length], b = V[k], c = V[(k + 1) % V.length];
      if (cr(a, b, c) <= 1e-12) continue;
      let blocked = false;
      for (const j of V) {
        if (j === a || j === b || j === c) continue;
        const p = pts[j];
        if ((p[0] === pts[a][0] && p[1] === pts[a][1]) || (p[0] === pts[b][0] && p[1] === pts[b][1]) || (p[0] === pts[c][0] && p[1] === pts[c][1])) continue;
        if (inTri(p, a, b, c)) { blocked = true; break; }
      }
      if (blocked) continue;
      out.push(a, b, c); V.splice(k, 1); cut = true; break;
    }
    if (!cut) break;
  }
  for (let k = 1; k + 1 < V.length; k++) out.push(V[0], V[k], V[k + 1]); // what is left (convex, or a degenerate rest)
  return out;
}
/** Douglas-Peucker on a closed ring, then coarser until ≤ maxN points. */
function simplifyRing(pts, eps, maxN) {
  const dp = (a, e) => {
    if (a.length < 3) return a.slice();
    const keep = new Uint8Array(a.length); keep[0] = keep[a.length - 1] = 1;
    const st = [[0, a.length - 1]];
    while (st.length) {
      const [i, j] = st.pop(); let md = -1, mk = -1;
      const ax = a[i][0], ay = a[i][1], bx = a[j][0], by = a[j][1], L = Math.hypot(bx - ax, by - ay) || 1e-9;
      for (let k = i + 1; k < j; k++) { const d = Math.abs((bx - ax) * (ay - a[k][1]) - (ax - a[k][0]) * (by - ay)) / L; if (d > md) { md = d; mk = k; } }
      if (md > e && mk > 0) { keep[mk] = 1; st.push([i, mk], [mk, j]); }
    }
    return a.filter((_, k) => keep[k]);
  };
  // split the ring at its farthest point from the first so both halves are open polylines
  let far = 0, fd = -1; pts.forEach((p, k) => { const d = Math.hypot(p[0] - pts[0][0], p[1] - pts[0][1]); if (d > fd) { fd = d; far = k; } });
  let e = eps, out = pts;
  for (let it = 0; it < 24; it++) {
    const a = dp(pts.slice(0, far + 1), e), b = dp(pts.slice(far).concat([pts[0]]), e);
    out = a.concat(b.slice(1, -1));
    if (out.length <= maxN) break;
    e *= 1.6;
  }
  // drop repeated points
  return out.filter((p, k) => { const q = out[(k + out.length - 1) % out.length]; return out.length < 4 || Math.hypot(p[0] - q[0], p[1] - q[1]) > 1e-6; });
}
/** 2×3 affine [a,b,c,d,e,f]: x' = a x + c y + e, y' = b x + d y + f. */
function affMul(m, n) { return [m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3], m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]]; }
function affApply(m, p) { return [m[0] * p[0] + m[2] * p[1] + m[4], m[1] * p[0] + m[3] * p[1] + m[5]]; }
function affInv(m) { const det = m[0] * m[3] - m[1] * m[2] || 1e-9; const a = m[3] / det, b = -m[1] / det, c = -m[2] / det, d = m[0] / det; return [a, b, c, d, -(a * m[4] + c * m[5]), -(b * m[4] + d * m[5])]; }
/** Move / scale / rotate about `c`, in an aspect-correct space (ar = width ÷ height). */
function affAbout(c, x, y, s, rotDeg, ar) {
  const r = rotDeg * Math.PI / 180, co = Math.cos(r) * s, si = Math.sin(r) * s;
  // A⁻¹ R S A with A = diag(ar, 1)
  const m = [co, si / ar, -si * ar, co, 0, 0];
  return affMul([1, 0, 0, 1, c[0] + x, c[1] + y], affMul(m, [1, 0, 0, 1, -c[0], -c[1]]));
}
function sliceMatrix(map, s, ar) {
  const own = affAbout(polyCentroid(s.output), s.x || 0, s.y || 0, s.scale == null ? 1 : s.scale, s.rot || 0, ar);
  const all = affAbout([.5, .5], map.x || 0, map.y || 0, map.scale == null ? 1 : map.scale, map.rot || 0, ar);
  return affMul(all, own);
}
/** Where a slice lands on the stage. */
function sliceStage(map, s, ar) { const m = sliceMatrix(map, s, ar); return s.output.map(p => affApply(m, p)); }
/** Triangles for the GPU: per vertex [stage x, stage y, composition u, composition v] (0…1, y down). */
function sliceVertices(map, ar) {
  const v = [];
  map.slices.forEach(s => {
    if (!s.on || (s.opacity ?? 1) <= .001) return;
    const n = Math.min(s.input.length, s.output.length); if (n < 3) return;
    const inp = s.input.slice(0, n), st = sliceStage(map, s, ar).slice(0, n), tri = triangulate(inp);
    const bb = polyBounds(inp), bw = Math.max(1e-6, bb[2] - bb[0]), bh = Math.max(1e-6, bb[3] - bb[1]);
    for (const k of tri) {
      const uv = s.mode === 'fit' ? [(inp[k][0] - bb[0]) / bw, (inp[k][1] - bb[1]) / bh] : inp[k];
      v.push(st[k][0], st[k][1], uv[0], uv[1], s.opacity ?? 1);
    }
  });
  return new Float32Array(v);
}
/* ---------- SVG → slices */
function svgSliceRings(text) {
  const d = svgParse(text); if (!d) return [];
  const vb = d.vb, rings = [];
  d.shapes.forEach(sh => sh.subs.forEach(p => {
    if (!p.closed && !sh.fill) return;
    let pts = []; for (let k = 0; k < p.pts.length; k += 2) pts.push([(p.pts[k] - vb[0]) / vb[2], (p.pts[k + 1] - vb[1]) / vb[3]]);
    if (pts.length > 2) { const a = pts[0], b = pts[pts.length - 1]; if (Math.hypot(a[0] - b[0], a[1] - b[1]) < 1e-6) pts.pop(); }
    if (pts.length < 3) return;
    pts = simplifyRing(pts, .0015, 64);
    if (pts.length >= 3 && Math.abs(polyArea(pts)) > 1e-6) rings.push(pts);
  }));
  return rings;
}
/** Adds a slice for every closed shape of an SVG (stretched to the output, as stage templates are drawn). Returns how many. */
function svgToSlices(text, name) {
  const rings = svgSliceRings(text); if (!rings.length) return 0;
  const M = outMap(); const base = (name || 'Shape').slice(0, 24);
  rings.forEach((r, i) => M.slices.push(newSlice(rings.length > 1 ? `${base} ${i + 1}` : base, r)));
  M.on = true; M.sel = M.slices.length - rings.length; dirty();
  if (S.tab === 'output') renderInspector();
  return rings.length;
}
/* ---------- XML */
function xmlEsc(s) { return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }
function fmtN(x) { return String(Math.round(x * 1000) / 1000); }
function outputMapXML(map, W, H) {
  const P = pts => pts.map(p => `      <Point x="${fmtN(p[0] * W)}" y="${fmtN(p[1] * H)}"/>`).join('\n');
  const sl = map.slices.map(s => `  <Slice name="${xmlEsc(s.name)}" enabled="${s.on ? 1 : 0}" opacity="${fmtN(s.opacity ?? 1)}" mode="${s.mode === 'fit' ? 'fit' : 'cut'}" x="${fmtN((s.x || 0) * W)}" y="${fmtN((s.y || 0) * H)}" scale="${fmtN(s.scale ?? 1)}" rotate="${fmtN(s.rot || 0)}">
    <Input>
${P(s.input)}
    </Input>
    <Output>
${P(s.output)}
    </Output>
  </Slice>`).join('\n');
  return `<?xml version="1.0" encoding="UTF-8"?>
<!-- Vektur VJ Advanced Output map. Points are in pixels of the output size below, origin top-left. -->
<VekturOutputMap version="1" width="${W}" height="${H}" enabled="${map.on ? 1 : 0}">
  <Transform x="${fmtN((map.x || 0) * W)}" y="${fmtN((map.y || 0) * H)}" scale="${fmtN(map.scale ?? 1)}" rotate="${fmtN(map.rot || 0)}"/>
${sl}
</VekturOutputMap>
`;
}
/** Reads a VekturOutputMap. Returns a map object or null. */
function parseOutputMapXML(text) {
  const toks = svgTokens(String(text || ''));
  const root = toks.find(t => t.t === 'open' && t.name === 'vekturoutputmap'); if (!root) return null;
  const W = parseFloat(root.attrs.width) || 1, H = parseFloat(root.attrs.height) || 1, num = (v, d) => { const x = parseFloat(v); return isFinite(x) ? x : d; };
  const map = defaultOutputMap(); map.on = root.attrs.enabled !== '0';
  let cur = null, list = null;
  for (const t of toks) {
    if (t.t === 'open' && t.name === 'transform' && !cur) { map.x = num(t.attrs.x, 0) / W; map.y = num(t.attrs.y, 0) / H; map.scale = num(t.attrs.scale, 1); map.rot = num(t.attrs.rotate, 0); }
    else if (t.t === 'open' && t.name === 'slice') {
      cur = newSlice(t.attrs.name || 'Slice', []); cur.on = t.attrs.enabled !== '0'; cur.opacity = Math.min(1, Math.max(0, num(t.attrs.opacity, 1)));
      cur.mode = t.attrs.mode === 'fit' ? 'fit' : 'cut'; cur.x = num(t.attrs.x, 0) / W; cur.y = num(t.attrs.y, 0) / H; cur.scale = num(t.attrs.scale, 1); cur.rot = num(t.attrs.rotate, 0);
      if (t.self) cur = null;
    }
    else if (t.t === 'open' && cur && (t.name === 'input' || t.name === 'output')) list = cur[t.name];
    else if (t.t === 'open' && cur && list && t.name === 'point') list.push([num(t.attrs.x, 0) / W, num(t.attrs.y, 0) / H]);
    else if (t.t === 'close' && (t.name === 'input' || t.name === 'output')) list = null;
    else if (t.t === 'close' && t.name === 'slice' && cur) {
      if (!cur.output.length) cur.output = cur.input.map(p => p.slice());
      if (!cur.input.length) cur.input = cur.output.map(p => p.slice());
      if (cur.input.length >= 3) map.slices.push(cur);
      cur = null;
    }
  }
  return map;
}
/* ---------- rendering (web) */
let sliceProg = null, sliceBuf = null, sliceVao = null;
function initSliceGL() {
  const vs = `#version 300 es
in vec2 aPos; in vec2 aUv; in float aA; out vec2 vUv; out float vA;
void main(){ vUv=vec2(aUv.x,1.-aUv.y); vA=aA; gl_Position=vec4(aPos.x*2.-1.,1.-aPos.y*2.,0.,1.); }`;
  const fs = `#version 300 es
precision highp float; in vec2 vUv; in float vA; uniform sampler2D uTex; out vec4 o;
void main(){ o=vec4(texture(uTex,vUv).rgb*vA,1.); }`;
  const mk = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s)); return s; };
  const p = gl.createProgram(); gl.attachShader(p, mk(gl.VERTEX_SHADER, vs)); gl.attachShader(p, mk(gl.FRAGMENT_SHADER, fs));
  gl.bindAttribLocation(p, 0, 'aPos'); gl.bindAttribLocation(p, 1, 'aUv'); gl.bindAttribLocation(p, 2, 'aA'); gl.linkProgram(p);
  sliceProg = { p, uTex: gl.getUniformLocation(p, 'uTex') };
  sliceBuf = gl.createBuffer(); sliceVao = gl.createVertexArray();
  gl.bindVertexArray(sliceVao); gl.bindBuffer(gl.ARRAY_BUFFER, sliceBuf);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 20, 0);
  gl.enableVertexAttribArray(1); gl.vertexAttribPointer(1, 2, gl.FLOAT, false, 20, 8);
  gl.enableVertexAttribArray(2); gl.vertexAttribPointer(2, 1, gl.FLOAT, false, 20, 16);
  gl.bindVertexArray(null);
}
function mappingActive() { const m = S && S.output; return !!(m && m.on && m.slices && m.slices.length); }
/** Draws the slices of `src` (a target) into the current framebuffer region (x0,y0,w,h). */
function drawSlices(src, x0, y0, w, h) {
  if (!sliceProg) initSliceGL();
  const v = sliceVertices(outMap(), w / h);
  gl.viewport(x0, y0, w, h);
  gl.enable(gl.SCISSOR_TEST); gl.scissor(x0, y0, w, h); gl.clearColor(0, 0, 0, 1); gl.clear(gl.COLOR_BUFFER_BIT); gl.disable(gl.SCISSOR_TEST);
  if (!v.length) return;
  gl.useProgram(sliceProg.p); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, src.tex); gl.uniform1i(sliceProg.uTex, 0);
  gl.bindVertexArray(sliceVao); gl.bindBuffer(gl.ARRAY_BUFFER, sliceBuf); gl.bufferData(gl.ARRAY_BUFFER, v, gl.STREAM_DRAW);
  gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE); // overlapping slices add up (edge blending)
  gl.drawArrays(gl.TRIANGLES, 0, v.length / 5);
  gl.disable(gl.BLEND); gl.bindVertexArray(vao);
}
/** Slice outlines and handles on the Output monitor only (never on outputs or recordings). */
function drawSliceOverlay(ctx, W, H) {
  const M = outMap(); if (!M.on || !M.outlines || REC.mr) return;
  const inputView = S.tab === 'output' && M.edit === 'input';
  ctx.save(); ctx.lineWidth = 1.5; ctx.font = '600 12px system-ui,sans-serif';
  M.slices.forEach((s, i) => {
    const pts = inputView ? s.input : sliceStage(M, s, W / H), sel = i === M.sel && S.tab === 'output';
    ctx.strokeStyle = sel ? '#ffd23d' : (s.on ? 'rgba(41,240,255,.85)' : 'rgba(160,160,160,.6)');
    ctx.beginPath(); pts.forEach((p, k) => k ? ctx.lineTo(p[0] * W, p[1] * H) : ctx.moveTo(p[0] * W, p[1] * H)); ctx.closePath(); ctx.stroke();
    const c = polyCentroid(pts); ctx.fillStyle = ctx.strokeStyle; ctx.fillText(s.name, c[0] * W - ctx.measureText(s.name).width / 2, c[1] * H + 4);
    if (sel) pts.forEach(p => { ctx.fillStyle = '#ffd23d'; ctx.fillRect(p[0] * W - 4, p[1] * H - 4, 8, 8); });
  });
  if (inputView) { ctx.fillStyle = '#ffd23d'; ctx.fillText('INPUT — what each slice takes from the composition', 8, 16); }
  ctx.restore();
}
/** Pointer editing on the Output monitor while the Advanced Output tab is open. */
function wireSliceEditing() {
  const cv = $('#outCv'); if (!cv || cv._sliceWired) return; cv._sliceWired = true;
  const toNorm = e => { // object-fit: contain
    const r = cv.getBoundingClientRect(), ca = cv.width / cv.height, ra = r.width / r.height;
    let w = r.width, h = r.height, x0 = r.left, y0 = r.top;
    if (ra > ca) { w = h * ca; x0 += (r.width - w) / 2; } else { h = w / ca; y0 += (r.height - h) / 2; }
    return [(e.clientX - x0) / w, (e.clientY - y0) / h];
  };
  const inside = (p, pts) => { let c = false; for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) { if ((pts[i][1] > p[1]) !== (pts[j][1] > p[1]) && p[0] < (pts[j][0] - pts[i][0]) * (p[1] - pts[i][1]) / (pts[j][1] - pts[i][1]) + pts[i][0]) c = !c; } return c; };
  let drag = null;
  cv.addEventListener('pointerdown', e => {
    const M = S.output; if (!M || !M.on || S.tab !== 'output') return;
    const p = toNorm(e), ar = cv.width / cv.height, inputView = M.edit === 'input';
    const view = s => inputView ? s.input : sliceStage(M, s, ar);
    const s = M.slices[M.sel];
    if (s) { // a corner of the selected slice?
      const pts = view(s); let best = -1, bd = 1e9;
      pts.forEach((q, k) => { const d = Math.hypot((q[0] - p[0]) * ar, q[1] - p[1]); if (d < bd) { bd = d; best = k; } });
      if (bd < .03) drag = { s, k: best, start: p, orig: (inputView ? s.input : s.output).map(q => q.slice()), inputView };
    }
    if (!drag) {
      const hit = M.slices.findIndex(q => inside(p, view(q)));
      if (hit >= 0) { M.sel = hit; const t = M.slices[hit]; drag = { s: t, k: -1, start: p, orig: (inputView ? t.input : t.output).map(q => q.slice()), inputView }; renderInspector(); }
    }
    if (drag) { cv.setPointerCapture(e.pointerId); e.preventDefault(); e.stopPropagation(); }
  }, true);
  cv.addEventListener('pointermove', e => {
    if (!drag) return; const p = toNorm(e), ar = cv.width / cv.height, M = outMap();
    // stage-space delta → the slice's own (untransformed) space
    const inv = drag.inputView ? [1, 0, 0, 1, 0, 0] : affInv(sliceMatrix(M, drag.s, ar));
    const a = affApply(inv, drag.start), b = affApply(inv, p), dx = b[0] - a[0], dy = b[1] - a[1];
    const list = drag.inputView ? drag.s.input : drag.s.output;
    drag.orig.forEach((q, k) => { if (drag.k < 0 || k === drag.k) { list[k][0] = q[0] + dx; list[k][1] = q[1] + dy; } });
  });
  const end = () => { if (drag) { drag = null; dirty(); } };
  cv.addEventListener('pointerup', end); cv.addEventListener('pointercancel', end);
  cv.addEventListener('dblclick', e => { if (S.tab === 'output' && S.output && S.output.on) e.stopImmediatePropagation(); }, true);
}
/* ---------- inspector tab */
function downloadText(text, name, type) { downloadBlob(new Blob([text], { type }), name); }
function outputInspector(body) {
  const M = outMap(), [W, H] = (prefs.res || '1280x720').split('x').map(Number);
  wireSliceEditing();
  const card = el('div', 'card wide'); card.innerHTML = '<div class="chead"><h3>Advanced Output</h3></div>'; const b = el('div', 'cbody');
  const top = el('div', 'chips');
  const onb = el('button', 'chip' + (M.on ? ' on' : ''), M.on ? 'Mapping on' : 'Mapping off'); onb.onclick = () => { M.on = !M.on; dirty(); renderInspector(); };
  const olb = el('button', 'chip' + (M.outlines ? ' on' : ''), 'Outlines'); olb.title = 'Slice outlines on the Output monitor (never on the projector or in recordings)'; olb.onclick = () => { M.outlines = !M.outlines; dirty(); renderInspector(); };
  const ei = el('button', 'chip' + (M.edit === 'input' ? ' on' : ''), 'Edit input'); ei.onclick = () => { M.edit = 'input'; renderInspector(); };
  const eo = el('button', 'chip' + (M.edit !== 'input' ? ' on' : ''), 'Edit output'); eo.onclick = () => { M.edit = 'output'; renderInspector(); };
  top.append(onb, olb, ei, eo); b.appendChild(top);
  b.appendChild(el('div', 'empty-note', 'Drag a slice’s corners (or inside it) on the Output monitor. Edit input picks what each slice takes from the composition; Edit output places it on the stage. The monitor shows the composition while you edit input; the projector keeps the mapped picture.'));
  const io = el('div', 'chips');
  const fromSvg = el('button', 'chip', 'Slices from SVG…'); fromSvg.onclick = () => pickSVGFile(t => { const n = svgToSlices(t.text, t.name); toast(n ? `${n} slice${n === 1 ? '' : 's'} from ${t.name}` : 'No closed shapes found in that SVG'); });
  const addQ = el('button', 'chip', '+ Quad'); addQ.onclick = () => { M.slices.push(newSlice('Slice ' + (M.slices.length + 1), [[.3, .3], [.7, .3], [.7, .7], [.3, .7]])); M.sel = M.slices.length - 1; M.on = true; dirty(); renderInspector(); };
  const addT = el('button', 'chip', '+ Triangle'); addT.onclick = () => { M.slices.push(newSlice('Slice ' + (M.slices.length + 1), [[.5, .25], [.75, .7], [.25, .7]])); M.sel = M.slices.length - 1; M.on = true; dirty(); renderInspector(); };
  const full = el('button', 'chip', '+ Full frame'); full.onclick = () => { M.slices.push(newSlice('Screen ' + (M.slices.length + 1), [[0, 0], [1, 0], [1, 1], [0, 1]])); M.sel = M.slices.length - 1; M.on = true; dirty(); renderInspector(); };
  const ex = el('button', 'chip', 'Export XML'); ex.onclick = () => downloadText(outputMapXML(M, W, H), (S.name || 'Vektur VJ') + ' output map.xml', 'application/xml');
  const im = el('button', 'chip', 'Import XML…'); im.onclick = () => { const inp = document.createElement('input'); inp.type = 'file'; inp.accept = '.xml,text/xml,application/xml'; inp.onchange = () => { const f = inp.files[0]; if (f) f.text().then(t => { const m = parseOutputMapXML(t); if (!m) return toast('Not a Vektur VJ output map'); S.output = m; dirty(); renderInspector(); toast(`${m.slices.length} slices imported`); }); }; inp.click(); };
  const clr = el('button', 'chip', 'Clear all'); clr.onclick = () => { if (confirmAction('Remove every slice?')) { M.slices = []; M.sel = 0; dirty(); renderInspector(); } };
  io.append(fromSvg, addQ, addT, full, ex, im, clr); b.appendChild(io);
  b.appendChild(el('div', 'libh', 'Whole map'));
  inspRefreshers.push(slider(b, { label: 'Move X', min: -1, max: 1, def: 0, get: () => M.x, set: v => M.x = v }).paint);
  inspRefreshers.push(slider(b, { label: 'Move Y', min: -1, max: 1, def: 0, get: () => M.y, set: v => M.y = v }).paint);
  inspRefreshers.push(slider(b, { label: 'Scale', min: .1, max: 3, def: 1, get: () => M.scale, set: v => M.scale = v, fmt: v => v.toFixed(2) + '×' }).paint);
  inspRefreshers.push(slider(b, { label: 'Rotate', min: -180, max: 180, def: 0, get: () => M.rot, set: v => M.rot = v, fmt: v => v.toFixed(0) + '°' }).paint);
  card.appendChild(b); body.appendChild(card);
  // slice list
  const lc = el('div', 'card'); lc.style.width = '16rem'; lc.innerHTML = '<div class="chead"><h3>Slices</h3></div>'; const lb = el('div', 'cbody');
  if (!M.slices.length) lb.appendChild(el('div', 'empty-note', 'No slices yet. Load an SVG of your stage, or add a quad.'));
  M.slices.forEach((s, i) => { const r = el('button', 'litem' + (i === M.sel ? ' on' : ''), (s.on ? '● ' : '○ ') + s.name); r.onclick = () => { M.sel = i; renderInspector(); }; lb.appendChild(r); });
  lc.appendChild(lb); body.appendChild(lc);
  const s = M.slices[M.sel]; if (!s) return;
  const sc = el('div', 'card'); sc.innerHTML = '<div class="chead"><h3>Slice</h3></div>'; const sb = el('div', 'cbody');
  const nm = el('input', 'tin'); nm.value = s.name; nm.setAttribute('aria-label', 'Slice name'); nm.oninput = () => { s.name = nm.value; dirty(); }; sb.appendChild(nm);
  const ch = el('div', 'chips');
  const en = el('button', 'chip' + (s.on ? ' on' : ''), s.on ? 'Enabled' : 'Disabled'); en.onclick = () => { s.on = !s.on; dirty(); renderInspector(); };
  const cut = el('button', 'chip' + (s.mode !== 'fit' ? ' on' : ''), 'Cut from same place'); cut.onclick = () => { s.mode = 'cut'; dirty(); renderInspector(); };
  const fit = el('button', 'chip' + (s.mode === 'fit' ? ' on' : ''), 'Fit whole picture'); fit.onclick = () => { s.mode = 'fit'; dirty(); renderInspector(); };
  ch.append(en, cut, fit); sb.appendChild(ch);
  inspRefreshers.push(slider(sb, { label: 'Opacity', min: 0, max: 1, def: 1, get: () => s.opacity ?? 1, set: v => s.opacity = v }).paint);
  inspRefreshers.push(slider(sb, { label: 'Move X', min: -1, max: 1, def: 0, get: () => s.x || 0, set: v => s.x = v }).paint);
  inspRefreshers.push(slider(sb, { label: 'Move Y', min: -1, max: 1, def: 0, get: () => s.y || 0, set: v => s.y = v }).paint);
  inspRefreshers.push(slider(sb, { label: 'Scale', min: .1, max: 3, def: 1, get: () => s.scale ?? 1, set: v => s.scale = v, fmt: v => v.toFixed(2) + '×' }).paint);
  inspRefreshers.push(slider(sb, { label: 'Rotate', min: -180, max: 180, def: 0, get: () => s.rot || 0, set: v => s.rot = v, fmt: v => v.toFixed(0) + '°' }).paint);
  const ops = el('div', 'chips');
  const same = el('button', 'chip', 'Output = input'); same.title = 'Put the slice back where it is cut from'; same.onclick = () => { s.output = s.input.map(p => p.slice()); s.x = s.y = s.rot = 0; s.scale = 1; dirty(); renderInspector(); };
  const dup = el('button', 'chip', 'Duplicate'); dup.onclick = () => { const c = JSON.parse(JSON.stringify(s)); c.id = uid(); c.name = s.name + ' copy'; c.x = (c.x || 0) + .03; M.slices.splice(M.sel + 1, 0, c); M.sel++; dirty(); renderInspector(); };
  const up = el('button', 'chip', 'Up'); up.onclick = () => { if (M.sel > 0) { M.slices.splice(M.sel - 1, 0, M.slices.splice(M.sel, 1)[0]); M.sel--; dirty(); renderInspector(); } };
  const del = el('button', 'chip', 'Delete'); del.onclick = () => { M.slices.splice(M.sel, 1); M.sel = Math.max(0, M.sel - 1); dirty(); renderInspector(); };
  ops.append(same, dup, up, del); sb.appendChild(ops);
  sb.appendChild(el('div', 'empty-note', `${s.input.length} points. Overlapping slices add together, for soft edge blends between projectors.`));
  sc.appendChild(sb); body.appendChild(sc);
}
function confirmAction(msg) { try { return window.confirm(msg); } catch (e) { return true; } }
