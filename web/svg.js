/* ============================================================ SVG
   SVG files as clips (stroke animation along their paths, masking) and as the source of Advanced Output slices.
   svgParse turns SVG text into flattened polylines in viewBox units; native/Shared/Engine/SVGParser.swift is a
   line-for-line port, so a file looks and animates the same in both builds.
   Supported: svg (viewBox / width / height), g, path (every command, arcs per SVG 1.1 F.6.5), rect (rx/ry), circle,
   ellipse, line, polyline, polygon; transform (matrix, translate, scale, rotate(a cx cy), skewX, skewY, nested);
   fill / stroke / stroke-width / opacity / fill-opacity / stroke-opacity / fill-rule / display / visibility from
   attributes, style="" and simple class rules in <style> (.name{…}). defs, symbol, clipPath, mask, pattern, marker,
   text and use are skipped. */
const SVG_MAX_POINTS = 24000;
const SVG_NAMED = { black: [0, 0, 0], white: [255, 255, 255], red: [255, 0, 0], green: [0, 128, 0], lime: [0, 255, 0], blue: [0, 0, 255], yellow: [255, 255, 0],
  cyan: [0, 255, 255], aqua: [0, 255, 255], magenta: [255, 0, 255], fuchsia: [255, 0, 255], orange: [255, 165, 0], purple: [128, 0, 128], pink: [255, 192, 203],
  gray: [128, 128, 128], grey: [128, 128, 128], silver: [192, 192, 192], navy: [0, 0, 128], teal: [0, 128, 128], maroon: [128, 0, 0], olive: [128, 128, 0],
  gold: [255, 215, 0], violet: [238, 130, 238], indigo: [75, 0, 130], turquoise: [64, 224, 208], coral: [255, 127, 80], crimson: [220, 20, 60] };
const SVG_SKIP = new Set(['defs', 'symbol', 'clippath', 'mask', 'pattern', 'marker', 'text', 'use', 'style', 'title', 'desc', 'metadata', 'lineargradient', 'radialgradient', 'filter', 'script', 'foreignobject', 'image', 'switch']);

/** Colour → [r,g,b] 0…1, null for none, 'cur' for currentColor, undefined if unreadable (keep inherited). */
function svgColor(v) {
  if (v == null) return undefined;
  v = String(v).trim().toLowerCase();
  if (v === 'none' || v === 'transparent') return null;
  if (v === 'currentcolor') return 'cur';
  if (v.startsWith('url(')) { const fb = v.replace(/^url\([^)]*\)\s*/, ''); return fb ? svgColor(fb) : [1, 1, 1]; }
  if (v[0] === '#') {
    let h = v.slice(1);
    if (h.length === 3 || h.length === 4) h = h[0] + h[0] + h[1] + h[1] + h[2] + h[2];
    if (h.length < 6 || !/^[0-9a-f]{6}/.test(h)) return undefined;
    return [parseInt(h.slice(0, 2), 16) / 255, parseInt(h.slice(2, 4), 16) / 255, parseInt(h.slice(4, 6), 16) / 255];
  }
  const m = /^rgba?\(([^)]*)\)/.exec(v);
  if (m) {
    const p = m[1].split(/[\s,\/]+/).filter(Boolean).slice(0, 3).map(s => s.endsWith('%') ? parseFloat(s) * 2.55 : parseFloat(s));
    if (p.length < 3 || p.some(x => !isFinite(x))) return undefined;
    return p.map(x => Math.min(1, Math.max(0, x / 255)));
  }
  const n = SVG_NAMED[v]; return n ? n.map(x => x / 255) : undefined;
}
/** Numeric length (px / pt / mm / cm / in / %, % of `ref`). */
function svgLen(v, ref) {
  if (v == null) return NaN;
  const m = /^\s*([-+]?(?:\d*\.\d+|\d+\.?\d*)(?:e[-+]?\d+)?)\s*(px|pt|mm|cm|in|pc|em|%)?/i.exec(String(v));
  if (!m) return NaN;
  const x = parseFloat(m[1]), u = (m[2] || '').toLowerCase();
  return u === '%' ? x / 100 * (ref || 0) : x * ({ pt: 4 / 3, mm: 3.7795, cm: 37.795, in: 96, pc: 16, em: 16 }[u] || 1);
}
/** Plain number list (commas / spaces / signs as separators). */
function svgNums(s) { const out = []; String(s || '').replace(/[-+]?(?:\d*\.\d+|\d+\.?\d*)(?:[eE][-+]?\d+)?/g, t => { out.push(parseFloat(t)); return t; }); return out; }
function svgMul(a, b) { return [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1], a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3], a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]]; }
function svgTransform(s) {
  let M = [1, 0, 0, 1, 0, 0];
  const re = /(matrix|translate|scale|rotate|skewX|skewY)\s*\(([^)]*)\)/g; let m;
  while ((m = re.exec(String(s || '')))) {
    const a = svgNums(m[2]); let T = [1, 0, 0, 1, 0, 0];
    if (m[1] === 'matrix' && a.length >= 6) T = a.slice(0, 6);
    else if (m[1] === 'translate') T = [1, 0, 0, 1, a[0] || 0, a[1] || 0];
    else if (m[1] === 'scale') T = [a[0] ?? 1, 0, 0, a[1] ?? a[0] ?? 1, 0, 0];
    else if (m[1] === 'rotate') {
      const r = (a[0] || 0) * Math.PI / 180, c = Math.cos(r), sn = Math.sin(r);
      T = [c, sn, -sn, c, 0, 0];
      if (a.length >= 3) T = svgMul(svgMul([1, 0, 0, 1, a[1], a[2]], T), [1, 0, 0, 1, -a[1], -a[2]]);
    } else if (m[1] === 'skewX') T = [1, 0, Math.tan((a[0] || 0) * Math.PI / 180), 1, 0, 0];
    else if (m[1] === 'skewY') T = [1, Math.tan((a[0] || 0) * Math.PI / 180), 0, 1, 0, 0];
    M = svgMul(M, T);
  }
  return M;
}
/** key:value;… → object (lower-case keys). */
function svgDecl(s) { const o = {}; String(s || '').split(';').forEach(d => { const i = d.indexOf(':'); if (i > 0) o[d.slice(0, i).trim().toLowerCase()] = d.slice(i + 1).trim(); }); return o; }
function svgEntities(s) { return s.replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&#(\d+);/g, (_, n) => String.fromCharCode(+n)).replace(/&amp;/g, '&'); }

/** Tokenises the XML: [{t:'open'|'close'|'text', name, attrs, self}] */
function svgTokens(src) {
  const out = []; const re = /<!--[\s\S]*?-->|<!\[CDATA\[([\s\S]*?)\]\]>|<[!?][^>]*>|<\/\s*([\w:.-]+)\s*>|<([\w:.-]+)((?:\s+[^\s=\/>]+(?:\s*=\s*(?:"[^"]*"|'[^']*'))?)*)\s*(\/?)>|([^<]+)/g;
  let m;
  while ((m = re.exec(src))) {
    if (m[1] != null) out.push({ t: 'text', text: m[1] });
    else if (m[2]) out.push({ t: 'close', name: m[2].toLowerCase().replace(/^svg:/, '') });
    else if (m[3]) {
      const attrs = {}; const ar = /([^\s=\/>]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g; let a;
      while ((a = ar.exec(m[4] || ''))) attrs[a[1].toLowerCase()] = svgEntities(a[2] != null ? a[2] : a[3]);
      out.push({ t: 'open', name: m[3].toLowerCase().replace(/^svg:/, ''), attrs, self: m[5] === '/' });
    } else if (m[6] != null) out.push({ t: 'text', text: m[6] });
  }
  return out;
}
/** `.a,.b{fill:red}` rules → {a:{fill:'red'}, …}. Only plain class selectors. */
function svgCSS(text, rules) {
  String(text).replace(/\/\*[\s\S]*?\*\//g, '').replace(/([^{}]+)\{([^}]*)\}/g, (_, sel, body) => {
    const d = svgDecl(body);
    sel.split(',').forEach(s => { s = s.trim(); if (/^\.[\w-]+$/.test(s)) rules[s.slice(1)] = Object.assign(rules[s.slice(1)] || {}, d); });
    return '';
  });
}

/** Path data → subpaths [{pts:[x,y,…], closed}] in local units. `tol` = flattening tolerance (local units). */
function svgPathData(d, tol, M) {
  const s = String(d || ''); let i = 0; const n = s.length;
  const subs = []; let cur = null;
  let x = 0, y = 0, sx = 0, sy = 0, lq = null, lc = null, cmd = '';
  const T = (px, py) => [M[0] * px + M[2] * py + M[4], M[1] * px + M[3] * py + M[5]];
  const skip = () => { while (i < n && /[\s,]/.test(s[i])) i++; };
  const num = () => {
    skip(); const m = /^[-+]?(?:\d*\.\d+|\d+\.?\d*)(?:[eE][-+]?\d+)?/.exec(s.slice(i, i + 40));
    if (!m) return null; i += m[0].length; return parseFloat(m[0]);
  };
  const flag = () => { skip(); const c = s[i]; if (c === '0' || c === '1') { i++; return c === '1'; } return null; };
  const add = (px, py) => { const p = T(px, py); cur.pts.push(p[0], p[1]); };
  const start = (px, py) => { cur = { pts: [], closed: false }; subs.push(cur); add(px, py); };
  const ensure = () => { if (!cur) start(x, y); };
  const segs = (len) => Math.min(64, Math.max(2, Math.ceil(len / tol)));
  const cubic = (x1, y1, x2, y2, x3, y3) => {
    const a = T(x, y), b = T(x1, y1), c = T(x2, y2), e = T(x3, y3);
    const k = segs(Math.hypot(b[0] - a[0], b[1] - a[1]) + Math.hypot(c[0] - b[0], c[1] - b[1]) + Math.hypot(e[0] - c[0], e[1] - c[1]));
    for (let j = 1; j <= k; j++) {
      const t = j / k, u = 1 - t, w0 = u * u * u, w1 = 3 * u * u * t, w2 = 3 * u * t * t, w3 = t * t * t;
      cur.pts.push(w0 * a[0] + w1 * b[0] + w2 * c[0] + w3 * e[0], w0 * a[1] + w1 * b[1] + w2 * c[1] + w3 * e[1]);
    }
  };
  const quad = (x1, y1, x2, y2) => {
    const a = T(x, y), b = T(x1, y1), e = T(x2, y2);
    const k = segs(Math.hypot(b[0] - a[0], b[1] - a[1]) + Math.hypot(e[0] - b[0], e[1] - b[1]));
    for (let j = 1; j <= k; j++) { const t = j / k, u = 1 - t; cur.pts.push(u * u * a[0] + 2 * u * t * b[0] + t * t * e[0], u * u * a[1] + 2 * u * t * b[1] + t * t * e[1]); }
  };
  const arc = (rx, ry, phi, fa, fs, x2, y2) => {
    // SVG 1.1 implementation notes F.6.5 / F.6.6
    if (x === x2 && y === y2) return;
    rx = Math.abs(rx); ry = Math.abs(ry);
    if (rx === 0 || ry === 0) { add(x2, y2); return; }
    const ph = phi * Math.PI / 180, cp = Math.cos(ph), sp = Math.sin(ph);
    const dx = (x - x2) / 2, dy = (y - y2) / 2;
    const x1p = cp * dx + sp * dy, y1p = -sp * dx + cp * dy;
    const lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry);
    if (lam > 1) { const r = Math.sqrt(lam); rx *= r; ry *= r; }
    const num_ = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p;
    const den = rx * rx * y1p * y1p + ry * ry * x1p * x1p;
    let co = Math.sqrt(Math.max(0, num_ / den)); if (fa === fs) co = -co;
    const cxp = co * rx * y1p / ry, cyp = -co * ry * x1p / rx;
    const cx = cp * cxp - sp * cyp + (x + x2) / 2, cy = sp * cxp + cp * cyp + (y + y2) / 2;
    const ang = (ux, uy, vx, vy) => { const a = Math.atan2(ux * vy - uy * vx, ux * vx + uy * vy); return a; };
    const t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry);
    let dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry);
    if (!fs && dt > 0) dt -= 2 * Math.PI; else if (fs && dt < 0) dt += 2 * Math.PI;
    // steps of at most 10°, finer for big arcs so the chord error stays under `tol`
    const rr = Math.max(rx, ry) * (Math.hypot(M[0], M[1]) + Math.hypot(M[2], M[3])) * .5;
    const step = Math.min(Math.PI / 18, 2 * Math.sqrt(2 * tol / Math.max(rr, 1e-9)));
    const k = Math.min(96, Math.max(2, Math.ceil(Math.abs(dt) / step)));
    for (let j = 1; j <= k; j++) {
      const t = t1 + dt * j / k, ex = rx * Math.cos(t), ey = ry * Math.sin(t);
      add(cp * ex - sp * ey + cx, sp * ex + cp * ey + cy);
    }
  };
  while (i < n) {
    skip(); if (i >= n) break;
    const ch = s[i];
    if (/[a-zA-Z]/.test(ch)) { cmd = ch; i++; if (cmd === 'z' || cmd === 'Z') { if (cur) { cur.closed = true; x = sx; y = sy; cur = null; } lq = lc = null; continue; } }
    else if (!cmd) { i++; continue; }
    const rel = cmd === cmd.toLowerCase(), C = cmd.toUpperCase();
    const ox = rel ? x : 0, oy = rel ? y : 0;
    let ok = true;
    if (C === 'M') {
      const a = num(), b = num(); if (a == null || b == null) { ok = false; }
      else { x = ox + a; y = oy + b; sx = x; sy = y; start(x, y); cmd = rel ? 'l' : 'L'; lq = lc = null; }
    } else if (C === 'L') {
      const a = num(), b = num(); if (a == null || b == null) ok = false; else { ensure(); x = ox + a; y = oy + b; add(x, y); lq = lc = null; }
    } else if (C === 'H') {
      const a = num(); if (a == null) ok = false; else { ensure(); x = (rel ? x : 0) + a; add(x, y); lq = lc = null; }
    } else if (C === 'V') {
      const a = num(); if (a == null) ok = false; else { ensure(); y = (rel ? y : 0) + a; add(x, y); lq = lc = null; }
    } else if (C === 'C') {
      const v = [num(), num(), num(), num(), num(), num()]; if (v.some(q => q == null)) ok = false;
      else { ensure(); cubic(ox + v[0], oy + v[1], ox + v[2], oy + v[3], ox + v[4], oy + v[5]); lc = [ox + v[2], oy + v[3]]; lq = null; x = ox + v[4]; y = oy + v[5]; }
    } else if (C === 'S') {
      const v = [num(), num(), num(), num()]; if (v.some(q => q == null)) ok = false;
      else { ensure(); const c1 = lc ? [2 * x - lc[0], 2 * y - lc[1]] : [x, y]; cubic(c1[0], c1[1], ox + v[0], oy + v[1], ox + v[2], oy + v[3]); lc = [ox + v[0], oy + v[1]]; lq = null; x = ox + v[2]; y = oy + v[3]; }
    } else if (C === 'Q') {
      const v = [num(), num(), num(), num()]; if (v.some(q => q == null)) ok = false;
      else { ensure(); quad(ox + v[0], oy + v[1], ox + v[2], oy + v[3]); lq = [ox + v[0], oy + v[1]]; lc = null; x = ox + v[2]; y = oy + v[3]; }
    } else if (C === 'T') {
      const v = [num(), num()]; if (v.some(q => q == null)) ok = false;
      else { ensure(); const c1 = lq ? [2 * x - lq[0], 2 * y - lq[1]] : [x, y]; quad(c1[0], c1[1], ox + v[0], oy + v[1]); lq = c1; lc = null; x = ox + v[0]; y = oy + v[1]; }
    } else if (C === 'A') {
      const rx = num(), ry = num(), ph = num(), fa = flag(), fs = flag(), a = num(), b = num();
      if ([rx, ry, ph, fa, fs, a, b].some(q => q == null)) ok = false;
      else { ensure(); arc(rx, ry, ph, fa, fs, ox + a, oy + b); x = ox + a; y = oy + b; lq = lc = null; }
    } else ok = false;
    if (!ok) { // malformed: skip one character and carry on
      i++; cmd = '';
    }
  }
  return subs.filter(p => p.pts.length >= 4);
}
/** Basic shapes → path data. */
function svgShapeData(name, a) {
  const f = k => { const v = parseFloat(a[k]); return isFinite(v) ? v : 0; };
  if (name === 'rect') {
    const x = f('x'), y = f('y'), w = f('width'), h = f('height'); if (w <= 0 || h <= 0) return '';
    let rx = a.rx != null ? f('rx') : NaN, ry = a.ry != null ? f('ry') : NaN;
    if (isNaN(rx)) rx = isNaN(ry) ? 0 : ry; if (isNaN(ry)) ry = rx;
    rx = Math.min(Math.abs(rx), w / 2); ry = Math.min(Math.abs(ry), h / 2);
    if (rx === 0 || ry === 0) return `M${x} ${y}H${x + w}V${y + h}H${x}Z`;
    return `M${x + rx} ${y}H${x + w - rx}A${rx} ${ry} 0 0 1 ${x + w} ${y + ry}V${y + h - ry}A${rx} ${ry} 0 0 1 ${x + w - rx} ${y + h}H${x + rx}A${rx} ${ry} 0 0 1 ${x} ${y + h - ry}V${y + ry}A${rx} ${ry} 0 0 1 ${x + rx} ${y}Z`;
  }
  if (name === 'circle' || name === 'ellipse') {
    const cx = f('cx'), cy = f('cy'), rx = name === 'circle' ? f('r') : f('rx'), ry = name === 'circle' ? f('r') : f('ry');
    if (rx <= 0 || ry <= 0) return '';
    return `M${cx + rx} ${cy}A${rx} ${ry} 0 0 1 ${cx} ${cy + ry}A${rx} ${ry} 0 0 1 ${cx - rx} ${cy}A${rx} ${ry} 0 0 1 ${cx} ${cy - ry}A${rx} ${ry} 0 0 1 ${cx + rx} ${cy}Z`;
  }
  if (name === 'line') return `M${f('x1')} ${f('y1')}L${f('x2')} ${f('y2')}`;
  if (name === 'polyline' || name === 'polygon') {
    const p = svgNums(a.points); if (p.length < 4) return '';
    let d = 'M' + p[0] + ' ' + p[1]; for (let k = 2; k + 1 < p.length; k += 2) d += 'L' + p[k] + ' ' + p[k + 1];
    return d + (name === 'polygon' ? 'Z' : '');
  }
  return a.d || '';
}

/** SVG text → { vb:[x,y,w,h], shapes:[{fill,stroke,sw,evenodd,subs:[{pts,closed,len}]}], count, points, truncated } or null. */
function svgParse(src) {
  const toks = svgTokens(String(src || ''));
  const rules = {};
  for (let k = 0; k < toks.length; k++) if (toks[k].t === 'open' && toks[k].name === 'style' && !toks[k].self) {
    for (let j = k + 1; j < toks.length && toks[j].t === 'text'; j++) svgCSS(toks[j].text, rules);
  }
  const root = toks.find(t => t.t === 'open' && t.name === 'svg');
  if (!root) return null;
  let vb = svgNums(root.attrs.viewbox);
  const rw = svgLen(root.attrs.width, 0), rh = svgLen(root.attrs.height, 0);
  if (vb.length < 4 || vb[2] <= 0 || vb[3] <= 0) vb = (rw > 0 && rh > 0) ? [0, 0, rw, rh] : null;
  const tol = vb ? Math.hypot(vb[2], vb[3]) / 600 : .5;
  const shapes = []; let points = 0, truncated = false;
  const base = { fill: [0, 0, 0], stroke: null, sw: 1, fo: 1, so: 1, op: 1, color: [0, 0, 0], evenodd: false, show: true, M: [1, 0, 0, 1, 0, 0] };
  const stack = [base]; let skipDepth = 0, depth = 0;
  for (const tk of toks) {
    if (tk.t === 'text') continue;
    if (tk.t === 'close') {
      if (skipDepth) { if (depth === skipDepth) skipDepth = 0; depth--; continue; }
      if (stack.length > 1) stack.pop(); depth--; continue;
    }
    if (skipDepth) { if (!tk.self) depth++; continue; }
    if (SVG_SKIP.has(tk.name)) { if (!tk.self) { depth++; skipDepth = depth; } continue; }
    const par = stack[stack.length - 1], a = tk.attrs;
    const st = Object.assign({}, par);
    // presentation attributes < class rules < style=""
    const props = {};
    ['fill', 'stroke', 'stroke-width', 'opacity', 'fill-opacity', 'stroke-opacity', 'fill-rule', 'display', 'visibility', 'color'].forEach(k => { if (a[k] != null) props[k] = a[k]; });
    String(a.class || '').split(/\s+/).forEach(c => { if (rules[c]) Object.assign(props, rules[c]); });
    Object.assign(props, svgDecl(a.style));
    if (props.color != null) { const c = svgColor(props.color); if (Array.isArray(c)) st.color = c; }
    if (props.fill != null) { const c = svgColor(props.fill); if (c !== undefined) st.fill = c === 'cur' ? st.color : c; }
    if (props.stroke != null) { const c = svgColor(props.stroke); if (c !== undefined) st.stroke = c === 'cur' ? st.color : c; }
    if (props['stroke-width'] != null) { const w = svgLen(props['stroke-width'], vb ? Math.hypot(vb[2], vb[3]) / Math.SQRT2 : 100); if (isFinite(w)) st.sw = Math.max(0, w); }
    const num01 = v => { const x = parseFloat(v); return isFinite(x) ? Math.min(1, Math.max(0, String(v).trim().endsWith('%') ? x / 100 : x)) : 1; };
    if (props['fill-opacity'] != null) st.fo = num01(props['fill-opacity']);
    if (props['stroke-opacity'] != null) st.so = num01(props['stroke-opacity']);
    if (props.opacity != null) st.op = par.op * num01(props.opacity);
    if (props['fill-rule'] != null) st.evenodd = String(props['fill-rule']).trim() === 'evenodd';
    if (props.display != null && String(props.display).trim() === 'none') st.show = false;
    if (props.visibility != null) { const v = String(props.visibility).trim(); st.show = st.show && v !== 'hidden' && v !== 'collapse'; }
    if (a.transform) st.M = svgMul(par.M, svgTransform(a.transform));
    if (tk.name === 'svg' && tk !== root) { // nested svg: x/y offset only
      st.M = svgMul(st.M, [1, 0, 0, 1, parseFloat(a.x) || 0, parseFloat(a.y) || 0]);
    }
    const isShape = ['path', 'rect', 'circle', 'ellipse', 'line', 'polyline', 'polygon'].includes(tk.name);
    if (isShape && st.show && !truncated) {
      const d = svgShapeData(tk.name, a);
      const sc = Math.sqrt(Math.abs(st.M[0] * st.M[3] - st.M[1] * st.M[2])) || 1;
      const subs = svgPathData(d, tol, st.M);
      const open = tk.name === 'line' || tk.name === 'polyline';
      const fill = open ? null : (st.fill ? st.fill.concat([st.fo * st.op]) : null);
      const stroke = st.stroke ? st.stroke.concat([st.so * st.op]) : null;
      if (subs.length && (fill || stroke)) {
        subs.forEach(p => {
          let L = 0; for (let k = 2; k < p.pts.length; k += 2) L += Math.hypot(p.pts[k] - p.pts[k - 2], p.pts[k + 1] - p.pts[k - 1]);
          if (p.closed) L += Math.hypot(p.pts[0] - p.pts[p.pts.length - 2], p.pts[1] - p.pts[p.pts.length - 1]);
          p.len = L;
        });
        const keep = subs.filter(p => p.len > 1e-6);
        let room = SVG_MAX_POINTS - points; const out = [];
        for (const p of keep) { const np = p.pts.length / 2; if (np > room) { truncated = true; break; } room -= np; points += np; out.push(p); }
        if (out.length) shapes.push({ fill, stroke, sw: st.sw * sc, evenodd: st.evenodd, subs: out });
      }
    }
    if (!tk.self) { stack.push(st); depth++; }
  }
  if (!shapes.length) return null;
  if (!vb) { // no viewBox / size: use the bounds of everything
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    shapes.forEach(s => s.subs.forEach(p => { for (let k = 0; k < p.pts.length; k += 2) { x0 = Math.min(x0, p.pts[k]); x1 = Math.max(x1, p.pts[k]); y0 = Math.min(y0, p.pts[k + 1]); y1 = Math.max(y1, p.pts[k + 1]); } }));
    vb = [x0, y0, Math.max(1e-3, x1 - x0), Math.max(1e-3, y1 - y0)];
  }
  const count = shapes.reduce((a, s) => a + s.subs.length, 0);
  return { vb, shapes, count, points, truncated };
}

/* ------------------------------------------------------------ SVG clips */
function svgParamDefs() {
  return [['Cycle', .25, 32, 4], ['Stagger', 0, 1, .5], ['Width', .5, 24, 3], ['Glow', 0, 1, .4], ['Hue', -1, 1, -1], ['Fill', 0, 1, 0],
    ['Dash', .02, 1, .25], ['Size', .1, 3, 1], ['Rotate', -180, 180, 0], ['Audio', 0, 1, .3], ['Mask', 0, 2, 0], ['Feather', 0, 1, 0], ['Reveal', 0, 1, 1]];
}
function svgAnims() { return [['draw', 'Draw on'], ['dash', 'Travelling dash'], ['pulse', 'Pulse'], ['static', 'Static']]; }
const SVG_SAMPLE = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 400">
<g fill="none" stroke-width="3">
<circle cx="200" cy="200" r="150" stroke="#29f0ff"/>
<polygon points="200,60 321,270 79,270" stroke="#ff3df0"/>
<polygon points="200,340 79,130 321,130" stroke="#ffd23d"/>
<circle cx="200" cy="200" r="60" stroke="#7dff6a"/>
<path d="M200 50 Q260 200 200 350 Q140 200 200 50Z" stroke="#ffffff"/>
</g></svg>`;
const svgCache = new Map();
function svgData(clip) {
  const src = clip.svg || '';
  let e = svgCache.get(clip.id);
  if (!e || e.src !== src) { e = { src, data: svgParse(src) }; svgCache.set(clip.id, e); }
  return e.data;
}
/** Easing used by Draw on (same as native). */
function svgEase(t) { t = Math.min(1, Math.max(0, t)); return t * t * (3 - 2 * t); }
/** Per-path animation state: {f: drawn fraction, a: alpha, w: width scale, dash:[on,off]|null, off}. Shared rules with native. */
function svgPathAnim(anim, i, n, len, beat, v) {
  const cyc = Math.max(.25, v.Cycle), st = v.Stagger * i / Math.max(1, n);
  const ph = beat / cyc - st, loc = ph - Math.floor(ph);
  if (anim === 'draw') {
    const f = svgEase(loc / .7) * v.Reveal, a = 1 - svgEase((loc - .85) / .15);
    return { f, a, w: 1, dash: f < .999 ? [Math.max(.001, len * f), len + 1] : null, off: 0 };
  }
  if (anim === 'dash') {
    const d = Math.max(.5, len * v.Dash * v.Reveal);
    return { f: 1, a: 1, w: 1, dash: [d, Math.max(.5, len - d)], off: -loc * len };
  }
  if (anim === 'pulse') return { f: v.Reveal, a: 1, w: .4 + 1.6 * Math.exp(-loc * 5), dash: v.Reveal < .999 ? [Math.max(.001, len * v.Reveal), len + 1] : null, off: 0 };
  return { f: v.Reveal, a: 1, w: 1, dash: v.Reveal < .999 ? [Math.max(.001, len * v.Reveal), len + 1] : null, off: 0 };
}
/** Colour for the stage: dark colours (black icons) are drawn white so they show on the black stage. */
function svgStageColor(c, white) {
  if (white || !c) return [1, 1, 1];
  const l = .2126 * c[0] + .7152 * c[1] + .0722 * c[2];
  return l < .08 ? [1, 1, 1] : [c[0], c[1], c[2]];
}
/** Size of the SVG canvas for an output aspect (long side 1280). */
function svgCanvasSize(ar) { return ar >= 1 ? [1280, Math.max(64, Math.round(1280 / ar))] : [Math.max(64, Math.round(1280 * ar)), 1280]; }
/** Draws the clip's paths for this beat into a 2D canvas (black background). Mirrors MediaManager.svgTexture. */
function drawSVGCanvas(cv, data, anim, v, beat, low) {
  const x = cv.getContext('2d'), W = cv.width, H = cv.height;
  x.setTransform(1, 0, 0, 1, 0, 0); x.globalAlpha = 1; x.setLineDash([]); x.shadowBlur = 0;
  x.fillStyle = '#000'; x.fillRect(0, 0, W, H);
  if (!data) return;
  const vb = data.vb, s = Math.min(W * .9 / vb[2], H * .9 / vb[3]) * v.Size;
  x.translate(W / 2, H / 2); x.rotate(v.Rotate * Math.PI / 180); x.scale(s, s); x.translate(-(vb[0] + vb[2] / 2), -(vb[1] + vb[3] / 2));
  const white = v.Hue >= 0 || v.Mask >= .5;
  const lw = v.Width * (1 + v.Audio * low * 2) / s;
  x.lineJoin = 'round'; x.lineCap = 'round';
  let idx = 0;
  for (const sh of data.shapes) {
    const anims = sh.subs.map(p => svgPathAnim(anim, idx++, data.count, p.len, beat, v));
    // Fill: the shape's fill colour; shapes without one (outlines) fill their closed paths with the stroke colour
    const fc = sh.fill || sh.stroke, fsubs = sh.fill ? sh.subs : sh.subs.filter(p => p.closed);
    if (v.Fill > .001 && fc && fsubs.length) {
      const col = svgStageColor(fc, white), fa = anims.reduce((a, k) => a + k.f * k.a, 0) / anims.length;
      x.globalAlpha = Math.min(1, v.Fill * fc[3] * fa);
      x.fillStyle = `rgb(${Math.round(col[0] * 255)},${Math.round(col[1] * 255)},${Math.round(col[2] * 255)})`;
      x.beginPath(); fsubs.forEach(p => { x.moveTo(p.pts[0], p.pts[1]); for (let k = 2; k < p.pts.length; k += 2) x.lineTo(p.pts[k], p.pts[k + 1]); x.closePath(); });
      x.fill(sh.evenodd ? 'evenodd' : 'nonzero');
    }
    const sc = sh.stroke || sh.fill; const col = svgStageColor(sc, white);
    x.strokeStyle = `rgb(${Math.round(col[0] * 255)},${Math.round(col[1] * 255)},${Math.round(col[2] * 255)})`;
    sh.subs.forEach((p, k) => {
      const an = anims[k]; if (an.f <= .001 || an.a <= .001) return;
      x.globalAlpha = Math.min(1, an.a * (sc ? sc[3] : 1));
      x.lineWidth = lw * an.w;
      x.setLineDash(an.dash || []); x.lineDashOffset = an.dash ? ((an.off % (an.dash[0] + an.dash[1])) + an.dash[0] + an.dash[1]) % (an.dash[0] + an.dash[1]) : 0;
      x.beginPath(); x.moveTo(p.pts[0], p.pts[1]); for (let q = 2; q < p.pts.length; q += 2) x.lineTo(p.pts[q], p.pts[q + 1]); if (p.closed) x.closePath();
      x.stroke();
    });
  }
  x.setLineDash([]); x.globalAlpha = 1; x.setTransform(1, 0, 0, 1, 0, 0);
}
function svgMedia(clip, dst) {
  let m = media.get(clip.id);
  const [W, H] = svgCanvasSize(dst.w / dst.h);
  if (!m || m.kind !== 'svg') { const c = document.createElement('canvas'); m = { kind: 'svg', canvas: c, tex: mediaTex(), w: W, h: H, key: null }; media.set(clip.id, m); }
  if (m.canvas.width !== W || m.canvas.height !== H) { m.canvas.width = W; m.canvas.height = H; m.w = W; m.h = H; m.key = null; }
  const defs = svgParamDefs(), v = {}; defs.forEach(d => v[d[0]] = effVal(clip, d));
  const anim = clip.anim || 'draw', data = svgData(clip);
  // static drawings are re-rendered only when something changes
  const key = anim === 'static' && !(v.Audio > 0) ? [clip.svg?.length, W, H, ...defs.map(d => v[d[0]].toFixed(3))].join('|') : null;
  if (key == null || key !== m.key) { drawSVGCanvas(m.canvas, data, anim, v, clock.phase, A.low || 0); upload(m.tex, m.canvas); m.key = key; }
  return { m, v };
}
function renderSVG(clip, dst) {
  const { m, v } = svgMedia(clip, dst);
  const p = new Float32Array(12); p[0] = v.Glow; p[1] = v.Hue; p[2] = Math.round(v.Mask); p[3] = v.Feather;
  draw(P.svg, dst, { uP: p }, { 0: m.tex });
}
function newSVGClip(text, name) {
  const c = newClip('svg', { name: name || 'SVG' }); c.svg = text || SVG_SAMPLE; return c;
}
/** Inspector controls for an SVG clip: animation chips, info, load / mask buttons. */
function svgInspector(b, clip) {
  const d = svgData(clip);
  b.appendChild(el('div', 'empty-note', d ? `${d.count} path${d.count === 1 ? '' : 's'} · ${d.points} points${d.truncated ? ' (trimmed to ' + SVG_MAX_POINTS + ')' : ''}` : 'This file has no paths Vektur VJ can draw.'));
  b.appendChild(el('div', 'libh', 'Animation'));
  const ac = el('div', 'chips');
  svgAnims().forEach(([k, n]) => { const c = el('button', 'chip' + ((clip.anim || 'draw') === k ? ' on' : ''), n); c.onclick = () => { clip.anim = k; dirty(); renderInspector(); }; ac.appendChild(c); });
  b.appendChild(ac);
  const row = el('div', 'chips');
  const load = el('button', 'chip', 'Load SVG…'); load.onclick = () => pickSVGFile(t => { clip.svg = t.text; if (!clip.name || clip.name === 'SVG') clip.name = t.name; dirty(); renderInspector(); });
  const mk = el('button', 'chip' + (effVal(clip, ['Mask', 0, 2, 0]) >= .5 ? ' on' : ''), 'Use as mask');
  mk.title = 'White inside the shapes, black outside, and the layer set to Multiply: the layers below show only through the shapes.';
  mk.onclick = () => {
    const on = effVal(clip, ['Mask', 0, 2, 0]) >= .5; clip.params.Mask = on ? 0 : 1;
    if (!on) { clip.params.Fill = Math.max(clip.params.Fill || 0, 1); const L = S.layers.find(l => l.clips.includes(clip)); if (L) L.blend = 3; }
    dirty(); renderInspector(); renderGrid();
  };
  const inv = el('button', 'chip' + (Math.round(effVal(clip, ['Mask', 0, 2, 0])) === 2 ? ' on' : ''), 'Invert mask');
  inv.onclick = () => { clip.params.Mask = Math.round(effVal(clip, ['Mask', 0, 2, 0])) === 2 ? 1 : 2; const L = S.layers.find(l => l.clips.includes(clip)); if (L) L.blend = 3; dirty(); renderInspector(); renderGrid(); };
  const sl = el('button', 'chip', 'Make output slices'); sl.title = 'Turn the closed shapes into Advanced Output slices.';
  sl.onclick = () => { const n = svgToSlices(clip.svg || '', clip.name); toast(n ? `${n} slice${n === 1 ? '' : 's'} added to Advanced Output` : 'No closed shapes to turn into slices'); };
  row.append(load, mk, inv, sl); b.appendChild(row);
  const hint = { draw: 'Each path draws itself on over Cycle beats; Stagger spreads the paths out.', dash: 'A dash runs along every path once per Cycle; Dash sets its length.', pulse: 'Line width kicks on every cycle.', static: 'Reveal sets how much of each path is drawn.' }[clip.anim || 'draw'];
  if (hint) b.appendChild(el('div', 'empty-note', hint + ' Mask: 0 off, 1 mask, 2 inverted (with Multiply blend).'));
}
function pickSVGFile(cb) {
  const inp = document.createElement('input'); inp.type = 'file'; inp.accept = '.svg,image/svg+xml';
  inp.onchange = () => { const f = inp.files[0]; if (!f) return; f.text().then(t => cb({ text: t, name: f.name.replace(/\.svg$/i, '') })); };
  inp.click();
}
