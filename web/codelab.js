/* ============================================================ CODE LAB — shaders as sources and effects
   Two languages: ISF (GLSL + JSON header: Drambo, VDMX, isf.video, Synesthesia, Resolume Wire) and
   Shadertoy-style GLSL (mainImage, iTime, iResolution, iChannel0–3). Controls are uniforms; transport and
   audio uniforms (iBPM, iBeat, iBar, iLow… iKick) are available to both. Live coding keeps the last working
   program on screen while you type. Shaders export as .fs/.glsl or as FFGL plugin source (desktop).
   Same rules as native/Shared/Model/ISF.swift + Engine/MetalShaderHost.swift. The native app runs this file
   unchanged in JavaScriptCore for FFGL export (tools/codelab_native.js copies it into the app bundle). */
function parseISF(src) {
  const m = src.match(/^\s*\/\*([\s\S]*?)\*\//);
  if (!m) throw new Error('Missing the ISF JSON header comment /*{ … }*/ at the top of the file.');
  let meta; try { meta = JSON.parse(m[1]); } catch (e) { throw new Error('ISF JSON header: ' + e.message); }
  const inputs = (meta.INPUTS || []).filter(i => i && i.NAME).map(i => ({ name: i.NAME, type: i.TYPE || 'float', def: i.DEFAULT, min: i.MIN, max: i.MAX, values: i.VALUES, labels: i.LABELS }));
  const passes = Array.isArray(meta.PASSES) && meta.PASSES.length ? meta.PASSES : [{}];
  return { meta, code: src.slice(m.index + m[0].length), inputs, passes, kind: inputs.some(i => i.type === 'image' && i.name === 'inputImage') ? 'filter' : 'generator' };
}
function isfReplaceImgMacros(code) {
  const names = ['IMG_THIS_NORM_PIXEL', 'IMG_THIS_PIXEL', 'IMG_NORM_PIXEL', 'IMG_PIXEL', 'IMG_SIZE'];
  let out = '', i = 0;
  while (i < code.length) {
    let hit = null;
    if (code[i] === 'I' && !/\w/.test(code[i - 1] || '')) for (const nm of names) if (code.startsWith(nm, i) && !/\w/.test(code[i + nm.length] || '')) { hit = nm; break; }
    if (!hit) { out += code[i++]; continue; }
    let j = i + hit.length; while (/\s/.test(code[j] || '')) j++;
    if (code[j] !== '(') { out += code[i++]; continue; }
    let depth = 0, k = j, cur = ''; const args = [];
    for (; k < code.length; k++) {
      const ch = code[k];
      if (ch === '(') { depth++; if (depth === 1) continue; }
      else if (ch === ')') { depth--; if (depth === 0) break; }
      else if (ch === ',' && depth === 1) { args.push(cur); cur = ''; continue; }
      cur += ch;
    }
    args.push(cur);
    const a = args.map(s => s.trim()), img = a[0];
    let rep;
    if (hit === 'IMG_SIZE') rep = `_${img}_imgSize`;
    else if (hit === 'IMG_THIS_PIXEL' || hit === 'IMG_THIS_NORM_PIXEL') rep = `texture(${img}, isf_FragNormCoord)`;
    else if (hit === 'IMG_NORM_PIXEL') rep = `texture(${img}, ${isfReplaceImgMacros(a[1] || 'isf_FragNormCoord')})`;
    else rep = `texture(${img}, (${isfReplaceImgMacros(a[1] || 'gl_FragCoord.xy')}) / _${img}_imgSize)`;
    out += rep; i = k + 1;
  }
  return out;
}
const ISF = { progs: new Map(), state: new Map() };
const num = (v, d) => (typeof v === 'number' && isFinite(v) ? v : d);
/* Shadertoy built-ins and Vecta transport/audio uniforms (available to every code shader). */
const ST_BUILTINS = ['iResolution', 'iTime', 'iTimeDelta', 'iFrame', 'iFrameRate', 'iMouse', 'iDate', 'iSampleRate', 'iChannel0', 'iChannel1', 'iChannel2', 'iChannel3', 'iChannelResolution', 'iChannelTime'];
const VJ_UNIFORMS = ['iBPM', 'iBeat', 'iBar', 'iBeatPhase', 'iBarPhase', 'iLow', 'iMid', 'iHigh', 'iLevel', 'iKick', 'iPitch'];
const CHANNEL_KINDS = [['input', 'Input'], ['audio', 'Audio'], ['feedback', 'Feedback'], ['noise', 'Noise'], ['none', 'None']];
const DEFAULT_CHANNELS = ['input', 'audio', 'feedback', 'noise'];

/** Controls declared in GLSL: `uniform float uWarp; // 0, 2, 0.5` → slider (min, max, default).
 *  int → stepped slider, bool → toggle, vec2 → X/Y, vec3/vec4 with "color" in the comment → R/G/B(/A), else X/Y/Z(/W). */
function parseControls(code) {
  const out = [], re = /^[ \t]*uniform\s+(float|int|bool|vec2|vec3|vec4)\s+([A-Za-z_]\w*)\s*;[ \t]*(?:\/\/(.*))?$/mg;
  let m;
  while ((m = re.exec(code))) {
    const [, type, name, comment = ''] = m;
    if (ST_BUILTINS.includes(name) || VJ_UNIFORMS.includes(name)) continue;
    const nums = (comment.match(/-?\d*\.?\d+(?:e-?\d+)?/gi) || []).map(Number);
    const color = /colou?r/i.test(comment);
    const mn = nums[0] ?? 0, mx = nums[1] ?? 1;
    if (type === 'float') out.push({ name, type: 'float', min: mn, max: mx > mn ? mx : mn + 1, def: nums[2] ?? mn });
    else if (type === 'int') out.push({ name, type: 'long', min: mn, max: mx > mn ? mx : mn + 1, def: nums[2] ?? mn });
    else if (type === 'bool') out.push({ name, type: 'bool', def: nums[0] ? 1 : 0 });
    else if (type === 'vec2') out.push({ name, type: 'point2D', min: [mn, mn], max: [mx, mx], def: [nums[2] ?? (mn + mx) / 2, nums[3] ?? nums[2] ?? (mn + mx) / 2] });
    else if (color) { const n = type === 'vec3' ? 3 : 4; out.push({ name, type: n === 3 ? 'color3' : 'color', def: nums.length >= n ? nums.slice(0, n) : Array(n).fill(1) }); }
    else { const n = type === 'vec3' ? 3 : 4; out.push({ name, type, min: mn, max: mx > mn ? mx : mn + 1, def: nums.length >= 3 ? nums.slice(2, 2 + n).concat(Array(n).fill(nums[2])).slice(0, n) : Array(n).fill((mn + mx) / 2) }); }
  }
  return out;
}
function parseShadertoy(src, kind, channels) {
  const ch = DEFAULT_CHANNELS.map((d, i) => (channels && CHANNEL_KINDS.some(c => c[0] === channels[i])) ? channels[i] : d);
  return { lang: 'shadertoy', meta: {}, code: src, inputs: parseControls(src), passes: [{}], kind: kind === 'filter' ? 'filter' : 'generator', channels: ch };
}
function parseShader(sh) { return sh.lang === 'shadertoy' ? parseShadertoy(sh.src, sh.kind, sh.channels) : Object.assign(parseISF(sh.src), { lang: 'isf' }); }
function isfParamDefs(p) {
  const defs = [];
  for (const i of p.inputs) {
    if (i.type === 'float') { const mn = num(i.min, 0), mx = num(i.max, 1); defs.push([i.name, mn, mx, num(i.def, mn)]); }
    else if (i.type === 'long') { const v = Array.isArray(i.values) && i.values.length ? i.values : [num(i.min, 0), num(i.max, 1)]; defs.push([i.name, Math.min(...v), Math.max(...v), num(i.def, v[0])]); }
    else if (i.type === 'bool' || i.type === 'event') defs.push([i.name, 0, 1, i.def ? 1 : 0]);
    else if (i.type === 'point2D') { const d = Array.isArray(i.def) ? i.def : [.5, .5], mn = Array.isArray(i.min) ? i.min : [0, 0], mx = Array.isArray(i.max) ? i.max : [d[0] > 1 ? d[0] * 2 : 1, d[1] > 1 ? d[1] * 2 : 1]; defs.push([i.name + '.x', mn[0], mx[0], d[0]], [i.name + '.y', mn[1], mx[1], d[1]]); }
    else if (i.type === 'color' || i.type === 'color3') { const n = i.type === 'color' ? 4 : 3; const d = Array.isArray(i.def) ? i.def : [1, 1, 1, 1]; ['r', 'g', 'b', 'a'].slice(0, n).forEach((c, k) => defs.push([i.name + '.' + c, 0, 1, num(d[k], 1)])); }
    else if (i.type === 'vec3' || i.type === 'vec4') { const n = i.type === 'vec3' ? 3 : 4; ['x', 'y', 'z', 'w'].slice(0, n).forEach((c, k) => defs.push([i.name + '.' + c, i.min, i.max, num(i.def[k], i.min)])); }
  }
  return defs;
}
function vjDecl(code) { return VJ_UNIFORMS.filter(n => !new RegExp('uniform\\s+\\w+\\s+' + n + '\\b').test(code)).map(n => `uniform float ${n};\n`).join(''); }
function isfFragmentSource(p) {
  let decl = '';
  for (const i of p.inputs) {
    if (i.type === 'float') decl += `uniform float ${i.name};\n`;
    else if (i.type === 'long') decl += `uniform int ${i.name};\n`;
    else if (i.type === 'bool' || i.type === 'event') decl += `uniform bool ${i.name};\n`;
    else if (i.type === 'point2D') decl += `uniform vec2 ${i.name};\n`;
    else if (i.type === 'color') decl += `uniform vec4 ${i.name};\n`;
    else if (i.type === 'image' || i.type === 'audio' || i.type === 'audioFFT') decl += `uniform sampler2D ${i.name};\nuniform vec2 _${i.name}_imgSize;\n`;
  }
  const seen = new Set(p.inputs.map(i => i.name));
  for (const ps of p.passes) if (ps.TARGET && !seen.has(ps.TARGET)) { seen.add(ps.TARGET); decl += `uniform sampler2D ${ps.TARGET};\nuniform vec2 _${ps.TARGET}_imgSize;\n`; }
  let code = isfTranslateCode(p.code);
  return `#version 300 es\nprecision highp float;\nprecision highp int;\nin vec2 vUv;\nout vec4 isf_out;\n#define isf_FragNormCoord vUv\n` +
    `uniform float TIME;\nuniform float TIMEDELTA;\nuniform vec2 RENDERSIZE;\nuniform int PASSINDEX;\nuniform int FRAMEINDEX;\nuniform vec4 DATE;\n${decl}${vjDecl(code)}#line 1\n${code}`;
}
function isfTranslateCode(src) {
  const code = src
    .replace(/^\s*#version.*$/mg, '')
    .replace(/\bgl_FragColor\b/g, 'isf_out').replace(/\bgl_FragData\s*\[\s*0\s*\]/g, 'isf_out')
    .replace(/\btexture2DRect\b/g, 'texture').replace(/\btexture2D\b/g, 'texture').replace(/\btexture2DProj\b/g, 'textureProj')
    .replace(/\bvarying\b/g, 'in').replace(/\bvv_FragNormCoord\b/g, 'isf_FragNormCoord');
  return isfReplaceImgMacros(code);
}
/** Shadertoy / plain GLSL ES 3.00: mainImage(out vec4, in vec2), iTime, iResolution, iChannel0–3 … */
function stCleanCode(src) {
  return src.replace(/^\s*#version.*$/mg, '').replace(/^[ \t]*precision\s+\w+\s+(float|int|sampler2D)\s*;/mg, '')
    .replace(new RegExp('^[ \\t]*uniform\\s+\\w+\\s+(' + ST_BUILTINS.join('|') + ')\\s*(\\[\\s*4\\s*\\])?\\s*;.*$', 'mg'), '');
}
function stFragmentSource(p) {
  const code = stCleanCode(p.code);
  const hasMainImage = /\bvoid\s+mainImage\s*\(/.test(code), hasMain = /\bvoid\s+main\s*\(\s*(void)?\s*\)/.test(code);
  if (!hasMainImage && !hasMain) throw new Error('Add a mainImage(out vec4 fragColor, in vec2 fragCoord) function (Shadertoy style).');
  return '#version 300 es\nprecision highp float;\nprecision highp int;\nin vec2 vUv;\nout vec4 isf_out;\n' +
    'uniform vec3 iResolution;\nuniform float iTime;\nuniform float iTimeDelta;\nuniform int iFrame;\nuniform float iFrameRate;\nuniform vec4 iMouse;\nuniform vec4 iDate;\nuniform float iSampleRate;\n' +
    'uniform sampler2D iChannel0;\nuniform sampler2D iChannel1;\nuniform sampler2D iChannel2;\nuniform sampler2D iChannel3;\nuniform vec3 iChannelResolution[4];\nuniform float iChannelTime[4];\n' +
    vjDecl(code) + (hasMainImage ? '' : '#define gl_FragColor isf_out\n#define fragColor isf_out\n') +
    '#line 1\n' + code + (hasMainImage ? '\nvoid main(){ vec4 c=vec4(0.,0.,0.,1.); mainImage(c, gl_FragCoord.xy); isf_out=vec4(c.rgb,1.); }\n' : '\n');
}
function compileShaderEntry(sh) {
  const p = parseShader(sh);
  const fs = p.lang === 'shadertoy' ? stFragmentSource(p) : isfFragmentSource(p);
  const mk = (type, s) => { const x = gl.createShader(type); gl.shaderSource(x, s); gl.compileShader(x); if (!gl.getShaderParameter(x, gl.COMPILE_STATUS)) { const log = gl.getShaderInfoLog(x); gl.deleteShader(x); throw new Error(log); } return x; };
  const vs = mk(gl.VERTEX_SHADER, VS), f = mk(gl.FRAGMENT_SHADER, fs);
  const prog = gl.createProgram(); gl.attachShader(prog, vs); gl.attachShader(prog, f); gl.linkProgram(prog);
  gl.deleteShader(vs); gl.deleteShader(f);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) { const e = gl.getProgramInfoLog(prog); gl.deleteProgram(prog); throw new Error(e); }
  const u = {}; const n = gl.getProgramParameter(prog, gl.ACTIVE_UNIFORMS);
  for (let i = 0; i < n; i++) { const info = gl.getActiveUniform(prog, i); u[info.name.replace('[0]', '')] = gl.getUniformLocation(prog, info.name); }
  return { prog, u, parsed: p, defs: isfParamDefs(p) };
}
/** Back-compat name used by tests and the ISF importer. */
function compileISF(src) { return compileShaderEntry({ src }); }
/** Error lines → [{line, msg}] (WebGL "ERROR: 0:12: …" and GL ES drivers' "0(12) : error …"). */
function shaderErrorLines(log) {
  const out = []; String(log || '').split('\n').forEach(l => { const m = l.match(/(?:ERROR:\s*\d+:(\d+):|^\s*\d+\((\d+)\)\s*:)\s*(.*)/); if (m) out.push({ line: +(m[1] || m[2]), msg: m[3].trim() }); });
  return out;
}
/** (Re)compiles a set shader. With keepOld (live coding), a failed compile leaves the last good program running. */
function registerISF(id, keepOld = false) {
  const sh = S.shaders[id]; if (!sh) return 'missing';
  const old = ISF.progs.get(id);
  let c;
  try { c = compileShaderEntry(sh); }
  catch (e) {
    if (keepOld && old && old.prog) { old.error = e.message; return e.message; }
    if (old && old.prog) gl.deleteProgram(old.prog);
    ISF.progs.set(id, { error: e.message }); delete FX['isf:' + id]; delete GENS['isf:' + id]; return e.message;
  }
  if (old && old.prog) gl.deleteProgram(old.prog);
  ISF.progs.set(id, c); sh.kind = c.parsed.kind;
  sh.name = sh.name || c.parsed.meta.DESCRIPTION || 'Shader';
  delete FX['isf:' + id]; delete GENS['isf:' + id];
  if (c.parsed.kind === 'filter') FX['isf:' + id] = { name: sh.name, cat: 'Code & ISF', params: c.defs, isf: id };
  else GENS['isf:' + id] = { name: sh.name, color: '#FFFFFF', params: c.defs, isf: id };
  // keep instance buffers when only parameters / code changed (no flash during live coding)
  for (const k of [...ISF.state.keys()]) if (k.startsWith(id + '/')) { const st = ISF.state.get(k); const want = c.parsed.passes.filter(p => p.TARGET).map(p => p.TARGET).sort().join(); if (Object.keys(st.targets).sort().join() !== want) { Object.values(st.targets).forEach(t => { freeTarget(t.cur); freeTarget(t.back); }); freeTarget(st.fb); ISF.state.delete(k); } }
  if (!FX_CATS.includes('Code & ISF')) FX_CATS.push('Code & ISF');
  return null;
}
function isfInstanceState(key, parsed, w, h) {
  let st = ISF.state.get(key);
  if (st && (st.w !== w || st.h !== h)) { Object.values(st.targets).forEach(t => { freeTarget(t.cur); freeTarget(t.back); }); freeTarget(st.fb); st = null; }
  if (!st) {
    st = { w, h, frame: 0, targets: {}, fb: null, last: frameTime };
    for (const ps of parsed.passes) if (ps.TARGET && !st.targets[ps.TARGET]) st.targets[ps.TARGET] = { persistent: !!ps.PERSISTENT, cur: target(w, h), back: ps.PERSISTENT ? target(w, h) : null };
    ISF.state.set(key, st);
  }
  return st;
}
let isfBlack = null, codeAudioTex = null, codeNoiseTex = null, codeAudioFrame = -1;
const codeAudioBuf = new Uint8Array(512);
/** Shadertoy-style sound texture: 256×2, row 0 = spectrum (y≈0.25), row 1 = waveform (y≈0.75). */
function updateCodeAudioTex() {
  if (!codeAudioTex) { codeAudioTex = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, codeAudioTex); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1); gl.texImage2D(gl.TEXTURE_2D, 0, gl.R8, 256, 2, 0, gl.RED, gl.UNSIGNED_BYTE, codeAudioBuf); [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER].forEach(k => gl.texParameteri(gl.TEXTURE_2D, k, gl.LINEAR)); [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T].forEach(k => gl.texParameteri(gl.TEXTURE_2D, k, gl.CLAMP_TO_EDGE)); }
  if (codeAudioFrame === frameTime) return; codeAudioFrame = frameTime;
  for (let i = 0; i < 256; i++) { const f = i / 255 * 63, k = Math.floor(f), t = f - k; codeAudioBuf[i] = A.spec[k] * (1 - t) + A.spec[Math.min(63, k + 1)] * t; codeAudioBuf[256 + i] = A.waveTex[i]; }
  gl.bindTexture(gl.TEXTURE_2D, codeAudioTex); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1); gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, 256, 2, gl.RED, gl.UNSIGNED_BYTE, codeAudioBuf);
}
function noiseTexture() {
  if (codeNoiseTex) return codeNoiseTex;
  const d = new Uint8Array(256 * 256 * 4); let s = 1234567; for (let i = 0; i < d.length; i++) { s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0; d[i] = s & 255; }
  codeNoiseTex = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, codeNoiseTex); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, 256, 256, 0, gl.RGBA, gl.UNSIGNED_BYTE, d);
  [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER].forEach(k => gl.texParameteri(gl.TEXTURE_2D, k, gl.LINEAR)); [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T].forEach(k => gl.texParameteri(gl.TEXTURE_2D, k, gl.REPEAT));
  return codeNoiseTex;
}
/** Values shared by every code shader: transport + audio. */
function vjUniformValues() {
  const ph = Math.max(0, clock.phase);
  return { iBPM: S.bpm, iBeat: ph, iBar: ph / 4, iBeatPhase: ph % 1, iBarPhase: (ph / 4) % 1, iLow: A.low, iMid: A.mid, iHigh: A.high, iLevel: A.level, iKick: clock.pulse, iPitch: A.pitchN || 0 };
}
function renderISF(id, obj, src, dst, time) {
  const c = ISF.progs.get(id);
  if (!c || !c.prog) { if (src) { draw(P.blit, dst, null, { 0: src.tex }); return; } gl.bindFramebuffer(gl.FRAMEBUFFER, dst.fb); gl.viewport(0, 0, dst.w, dst.h); gl.clearColor(0, 0, 0, 1); gl.clear(gl.COLOR_BUFFER_BIT); return; }
  if (!isfBlack) isfBlack = mediaTex();
  const p = c.parsed, u = c.u, st = isfInstanceState(id + '/' + obj.id, p, dst.w, dst.h);
  const vals = {}; c.defs.forEach(d => vals[d[0]] = effVal(obj, d));
  const t = time != null ? time : frameTime, now = new Date();
  const dt = st.frame ? Math.max(0, t - st.last) : 1 / 60; st.last = t;
  const vj = vjUniformValues();
  const st2 = p.lang === 'shadertoy';
  if (st2 && p.channels.includes('feedback') && !st.fb) st.fb = target(dst.w, dst.h);
  if (st2 && p.channels.includes('audio')) updateCodeAudioTex();
  for (let pi = 0; pi < p.passes.length; pi++) {
    const ps = p.passes[pi], tgt = ps.TARGET ? st.targets[ps.TARGET] : null;
    const out = tgt ? (tgt.persistent ? tgt.back : tgt.cur) : dst;
    gl.bindFramebuffer(gl.FRAMEBUFFER, out.fb); gl.viewport(0, 0, out.w, out.h); gl.useProgram(c.prog);
    let unit = 0;
    const bindTex = (name, tex, w, h) => { if (!u[name]) return; gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, tex); gl.uniform1i(u[name], unit); unit++; if (u['_' + name + '_imgSize']) gl.uniform2f(u['_' + name + '_imgSize'], w, h); };
    for (const k in vj) if (u[k]) gl.uniform1f(u[k], vj[k]);
    if (st2) {
      if (u.iResolution) gl.uniform3f(u.iResolution, out.w, out.h, 1); if (u.iTime) gl.uniform1f(u.iTime, t); if (u.iTimeDelta) gl.uniform1f(u.iTimeDelta, dt);
      if (u.iFrame) gl.uniform1i(u.iFrame, st.frame); if (u.iFrameRate) gl.uniform1f(u.iFrameRate, 60); if (u.iMouse) gl.uniform4f(u.iMouse, 0, 0, 0, 0);
      if (u.iDate) gl.uniform4f(u.iDate, now.getFullYear(), now.getMonth(), now.getDate(), now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds());
      if (u.iSampleRate) gl.uniform1f(u.iSampleRate, 44100);
      const res = [];
      p.channels.forEach((k, ci) => {
        let tex = isfBlack, w = 1, h = 1;
        if (k === 'input' && src) { tex = src.tex; w = src.w; h = src.h; }
        else if (k === 'audio') { tex = codeAudioTex; w = 256; h = 2; }
        else if (k === 'feedback' && st.fb) { tex = st.fb.tex; w = st.fb.w; h = st.fb.h; }
        else if (k === 'noise') { tex = noiseTexture(); w = 256; h = 256; }
        res.push(w, h, 1); bindTex('iChannel' + ci, tex, w, h);
      });
      if (u.iChannelResolution) gl.uniform3fv(u.iChannelResolution, new Float32Array(res));
      if (u.iChannelTime) gl.uniform1fv(u.iChannelTime, new Float32Array([t, t, t, t]));
    } else {
      if (u.TIME) gl.uniform1f(u.TIME, t); if (u.TIMEDELTA) gl.uniform1f(u.TIMEDELTA, dt);
      if (u.RENDERSIZE) gl.uniform2f(u.RENDERSIZE, out.w, out.h); if (u.PASSINDEX) gl.uniform1i(u.PASSINDEX, pi);
      if (u.FRAMEINDEX) gl.uniform1i(u.FRAMEINDEX, st.frame);
      if (u.DATE) gl.uniform4f(u.DATE, now.getFullYear(), now.getMonth() + 1, now.getDate(), now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds());
    }
    for (const i of p.inputs) {
      const n = i.name, L = u[n];
      if (i.type === 'float') { if (L) gl.uniform1f(L, vals[n]); }
      else if (i.type === 'long') { if (L) gl.uniform1i(L, Math.round(vals[n])); }
      else if (i.type === 'bool') { if (L) gl.uniform1i(L, vals[n] > .5 ? 1 : 0); }
      else if (i.type === 'event') { if (L) gl.uniform1i(L, (vals[n] > .5 || clock.pulse > .92) ? 1 : 0); }
      else if (i.type === 'point2D') { if (L) gl.uniform2f(L, vals[n + '.x'], vals[n + '.y']); }
      else if (i.type === 'color') { if (L) gl.uniform4f(L, vals[n + '.r'], vals[n + '.g'], vals[n + '.b'], vals[n + '.a']); }
      else if (i.type === 'color3') { if (L) gl.uniform3f(L, vals[n + '.r'], vals[n + '.g'], vals[n + '.b']); }
      else if (i.type === 'vec3') { if (L) gl.uniform3f(L, vals[n + '.x'], vals[n + '.y'], vals[n + '.z']); }
      else if (i.type === 'vec4') { if (L) gl.uniform4f(L, vals[n + '.x'], vals[n + '.y'], vals[n + '.z'], vals[n + '.w']); }
      else if (i.type === 'image') bindTex(n, n === 'inputImage' && src ? src.tex : isfBlack, src ? src.w : 1, src ? src.h : 1);
      else if (i.type === 'audio') bindTex(n, waveTex, 256, 1);
      else if (i.type === 'audioFFT') bindTex(n, specTex, 64, 1);
    }
    for (const name in st.targets) { const T2 = st.targets[name]; bindTex(name, T2.cur.tex, T2.cur.w, T2.cur.h); }
    gl.bindVertexArray(vao); gl.drawArrays(gl.TRIANGLES, 0, 3);
    if (tgt && tgt.persistent) { const s2 = tgt.cur; tgt.cur = tgt.back; tgt.back = s2; }
  }
  const last = p.passes[p.passes.length - 1];
  if (last.TARGET) draw(P.blit, dst, null, { 0: st.targets[last.TARGET].cur.tex });
  if (st.fb) draw(P.blit, st.fb, null, { 0: dst.tex });
  st.frame++;
}
const ISF_EXAMPLES = [
  { id: 'ex-audio-tunnel', name: 'ISF Audio Tunnel', src: `/*{
  "DESCRIPTION": "Audio tunnel - ISF generator example",
  "CREDIT": "Dream Music Temple",
  "ISFVSN": "2",
  "CATEGORIES": ["Generator"],
  "INPUTS": [
    { "NAME": "speed", "TYPE": "float", "DEFAULT": 1.0, "MIN": 0.0, "MAX": 4.0 },
    { "NAME": "rings", "TYPE": "float", "DEFAULT": 12.0, "MIN": 2.0, "MAX": 40.0 },
    { "NAME": "tint", "TYPE": "color", "DEFAULT": [1.0, 0.48, 0.1, 1.0] },
    { "NAME": "fft", "TYPE": "audioFFT" }
  ]
}*/
void main() {
  vec2 p = (isf_FragNormCoord - 0.5) * vec2(RENDERSIZE.x / RENDERSIZE.y, 1.0);
  float r = length(p), a = atan(p.y, p.x);
  float z = 0.4 / max(r, 0.001) + TIME * speed;
  float level = IMG_NORM_PIXEL(fft, vec2(fract(a / 6.2831 + 0.5), 0.5)).r;
  float ring = smoothstep(0.35, 0.5, abs(fract(z * rings * 0.1) - 0.5) * 2.0);
  vec3 col = tint.rgb * ring * (0.3 + level * 2.0) * min(1.0, r * 4.0);
  gl_FragColor = vec4(col, 1.0);
}
` },
  { id: 'ex-gyroid-3d', name: 'ISF Gyroid 3D', src: `/*{
  "DESCRIPTION": "Raymarched gyroid (3D) - ISF generator example",
  "ISFVSN": "2",
  "CATEGORIES": ["Generator", "3D"],
  "INPUTS": [
    { "NAME": "speed", "TYPE": "float", "DEFAULT": 0.6, "MIN": 0.0, "MAX": 3.0 },
    { "NAME": "thickness", "TYPE": "float", "DEFAULT": 0.03, "MIN": 0.005, "MAX": 0.2 },
    { "NAME": "hue", "TYPE": "float", "DEFAULT": 0.55, "MIN": 0.0, "MAX": 1.0 }
  ]
}*/
vec3 hsv(vec3 c) { vec3 p = abs(fract(c.xxx + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0); return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y); }
float map(vec3 p) { return abs(dot(sin(p), cos(p.yzx))) / 1.5 - thickness; }
void main() {
  vec2 uv = (isf_FragNormCoord - 0.5) * vec2(RENDERSIZE.x / RENDERSIZE.y, 1.0);
  vec3 ro = vec3(0.0, 0.0, TIME * speed);
  vec3 rd = normalize(vec3(uv, 1.0));
  float t = 0.0, g = 0.0;
  for (int i = 0; i < 80; i++) {
    vec3 p = ro + rd * t;
    float d = map(p * 2.0) * 0.5;
    g += 0.01 / (0.02 + abs(d));
    if (d < 0.001) break;
    t += d;
    if (t > 20.0) break;
  }
  vec3 col = hsv(vec3(hue + t * 0.03, 0.6, 1.0)) * (g * 0.05) * exp(-t * 0.12);
  gl_FragColor = vec4(col, 1.0);
}
` },
  { id: 'ex-rgb-kaleido', name: 'ISF RGB Kaleido', src: `/*{
  "DESCRIPTION": "RGB kaleidoscope - ISF filter example",
  "ISFVSN": "2",
  "CATEGORIES": ["Filter"],
  "INPUTS": [
    { "NAME": "inputImage", "TYPE": "image" },
    { "NAME": "segments", "TYPE": "float", "DEFAULT": 6.0, "MIN": 2.0, "MAX": 16.0 },
    { "NAME": "split", "TYPE": "float", "DEFAULT": 0.01, "MIN": 0.0, "MAX": 0.05 },
    { "NAME": "center", "TYPE": "point2D", "DEFAULT": [0.5, 0.5], "MIN": [0.0, 0.0], "MAX": [1.0, 1.0] }
  ]
}*/
vec2 kal(vec2 uv, float n) {
  vec2 p = uv - center; float r = length(p); float a = atan(p.y, p.x);
  float s = 6.28318 / n; a = mod(a, s); a = abs(a - s * 0.5);
  return center + r * vec2(cos(a), sin(a));
}
void main() {
  vec2 uv = kal(isf_FragNormCoord, floor(segments));
  float r = IMG_NORM_PIXEL(inputImage, uv + vec2(split, 0.0)).r;
  float g = IMG_NORM_PIXEL(inputImage, uv).g;
  float b = IMG_NORM_PIXEL(inputImage, uv - vec2(split, 0.0)).b;
  gl_FragColor = vec4(r, g, b, 1.0);
}
` },
  { id: 'ex-feedback', name: 'ISF Feedback (multi-pass)', src: `/*{
  "DESCRIPTION": "Feedback trails using a persistent buffer - ISF multi-pass filter example",
  "ISFVSN": "2",
  "CATEGORIES": ["Filter"],
  "INPUTS": [
    { "NAME": "inputImage", "TYPE": "image" },
    { "NAME": "decay", "TYPE": "float", "DEFAULT": 0.9, "MIN": 0.0, "MAX": 0.99 },
    { "NAME": "zoom", "TYPE": "float", "DEFAULT": 1.01, "MIN": 0.95, "MAX": 1.05 }
  ],
  "PASSES": [ { "TARGET": "trail", "PERSISTENT": true }, {} ]
}*/
void main() {
  vec2 uv = isf_FragNormCoord;
  if (PASSINDEX == 0) {
    vec4 prev = IMG_NORM_PIXEL(trail, (uv - 0.5) / zoom + 0.5) * decay;
    gl_FragColor = max(IMG_NORM_PIXEL(inputImage, uv), prev);
  } else {
    gl_FragColor = IMG_NORM_PIXEL(trail, uv);
  }
}
` },
];
/* ---------- Code Lab templates (Shadertoy-style GLSL; controls are `uniform` lines with `// min, max, default`) */
const CODE_TEMPLATES = [
  { key: 'raymarch', name: 'Raymarch 3D', lang: 'shadertoy', kind: 'generator', src: `// Raymarched 3D shape — Vektur VJ Code Lab (Shadertoy-style GLSL)
// Controls: one uniform per line, comment = min, max, default (add "color" for colour pickers)
uniform float uSize;   // 0.2, 1.5, 0.8
uniform float uTwist;  // 0, 3, 1
uniform float uGlow;   // 0, 1, 0.5
uniform vec3 uTint;    // color 1.0, 0.45, 0.15

mat2 rot2(float a) { float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float sdBox(vec3 p, vec3 b) { vec3 q = abs(p) - b; return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0); }
float map(vec3 p) {
  p.xz *= rot2(iTime * 0.4);
  p.xy *= rot2(p.z * uTwist * 0.3 + iBeat * 0.25);
  float s = uSize * (1.0 + iKick * 0.25);
  return mix(length(p) - s, sdBox(p, vec3(s * 0.75)), 0.5 + 0.5 * sin(iTime * 0.7));
}
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  vec3 ro = vec3(0.0, 0.0, -3.0), rd = normalize(vec3(uv, 1.5));
  float t = 0.0, glow = 0.0;
  for (int i = 0; i < 90; i++) {
    float d = map(ro + rd * t);
    glow += 0.02 / (0.05 + abs(d));
    if (d < 0.001 || t > 10.0) break;
    t += d;
  }
  vec3 col = vec3(0.0);
  if (t < 10.0) {
    vec3 p = ro + rd * t; vec2 e = vec2(0.001, 0.0);
    vec3 n = normalize(vec3(map(p + e.xyy) - map(p - e.xyy), map(p + e.yxy) - map(p - e.yxy), map(p + e.yyx) - map(p - e.yyx)));
    float dif = clamp(dot(n, normalize(vec3(0.6, 0.8, -0.5))), 0.0, 1.0);
    col = uTint * (0.15 + dif) + pow(1.0 - abs(dot(n, rd)), 3.0) * 0.8;
  }
  col += uTint * glow * uGlow * 0.03 * (1.0 + iLow * 2.0);
  fragColor = vec4(col, 1.0);
}
` },
  { key: 'rings', name: 'Audio Rings', lang: 'shadertoy', kind: 'generator', src: `// Spectrum rings — iChannel1 = audio (row 0.25 = spectrum, row 0.75 = waveform, like Shadertoy)
uniform float uRings; // 4, 40, 18
uniform float uSpin;  // -2, 2, 0.3

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  float r = length(uv), a = atan(uv.y, uv.x) + iTime * uSpin;
  float band = floor(r * uRings) / uRings;
  float fft = texture(iChannel1, vec2(band, 0.25)).x;
  float wave = texture(iChannel1, vec2(fract(a / 6.2831), 0.75)).x;
  float ring = smoothstep(0.02, 0.0, abs(fract(r * uRings) - 0.5) - 0.4 + fft * 0.3);
  vec3 col = 0.5 + 0.5 * cos(6.2831 * (band + vec3(0.0, 0.33, 0.67)) + iBeat * 0.5);
  col *= ring * (0.3 + fft * 1.7);
  col += vec3(1.0) * smoothstep(0.01, 0.0, abs(r - 0.15 - (wave - 0.5) * 0.2)) * iLevel * 2.0;
  fragColor = vec4(col, 1.0);
}
` },
  { key: 'polar', name: 'Polar Noise', lang: 'shadertoy', kind: 'generator', src: `// Polar transform + noise field, zooming on the beat
uniform float uScale; // 1, 10, 4
uniform float uWarp;  // 0, 2, 0.8

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y); }
float fbm(vec2 p) { float v = 0.0, a = 0.5; for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.0; a *= 0.5; } return v; }

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  vec2 pol = vec2(atan(uv.y, uv.x) / 6.2831 + 0.5, length(uv));
  pol.y = log(pol.y + 1e-3) - iBeat * 0.25;
  float n = fbm(vec2(pol.x * uScale * 2.0, pol.y * uScale) + uWarp * fbm(pol * uScale + iTime * 0.2));
  vec3 col = 0.5 + 0.5 * cos(6.2831 * (n * 1.5 + vec3(0.0, 0.1, 0.2)) + iBar);
  col *= smoothstep(0.0, 0.3, length(uv)) * (0.6 + iLow);
  fragColor = vec4(col, 1.0);
}
` },
  { key: 'feedback', name: 'Feedback Warp', lang: 'shadertoy', kind: 'filter', src: `// Feedback loop: iChannel0 = input, iChannel2 = this effect's previous frame
uniform float uZoom;  // 0.9, 1.1, 1.02
uniform float uSwirl; // -1, 1, 0.15
uniform float uDecay; // 0, 0.99, 0.9

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 p = uv - 0.5; float r = length(p);
  float a = uSwirl * (0.5 - r) * (1.0 + iLow * 2.0);
  p = mat2(cos(a), -sin(a), sin(a), cos(a)) * p / uZoom;
  vec4 prev = texture(iChannel2, p + 0.5) * uDecay;
  vec4 cur = texture(iChannel0, uv);
  fragColor = max(cur, prev);
}
` },
  { key: 'glitch', name: 'Beat Glitch', lang: 'shadertoy', kind: 'filter', src: `// Glitch sweep + chromatic split fired by the kick (iKick)
uniform float uSplit; // 0, 0.05, 0.01
uniform float uSweep; // 0, 1, 0.6

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  float k = iKick * uSweep;
  float row = floor(uv.y * 40.0);
  float n = fract(sin(row * 91.7 + floor(iBeat * 4.0) * 13.1) * 43758.5);
  uv.x += (n > 1.0 - k * 0.6) ? (n - 0.5) * 0.2 * k : 0.0;
  float s = uSplit * (1.0 + k * 4.0);
  fragColor = vec4(texture(iChannel0, uv + vec2(s, 0.0)).r, texture(iChannel0, uv).g, texture(iChannel0, uv - vec2(s, 0.0)).b, 1.0);
}
` },
  { key: 'scan', name: 'Scanlines + Aberration', lang: 'shadertoy', kind: 'filter', src: `// Scanlines and chromatic aberration
uniform float uLines;  // 100, 900, 360
uniform float uAmount; // 0, 1, 0.5
uniform float uAberr;  // 0, 0.02, 0.004

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 d = (uv - 0.5) * uAberr * (1.0 + iHigh * 2.0);
  vec3 c = vec3(texture(iChannel0, uv + d).r, texture(iChannel0, uv).g, texture(iChannel0, uv - d).b);
  float s = 0.5 + 0.5 * sin(uv.y * uLines * 3.14159 + iTime * 2.0);
  fragColor = vec4(c * (1.0 - uAmount * (1.0 - s)), 1.0);
}
` },
  { key: 'blankgen', name: 'Empty source', lang: 'shadertoy', kind: 'generator', src: `// New source. Write mainImage; declare controls as uniforms.
uniform float uSpeed; // 0, 4, 1

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec3 col = 0.5 + 0.5 * cos(iTime * uSpeed + uv.xyx + vec3(0, 2, 4));
  fragColor = vec4(col * (0.6 + iKick * 0.4), 1.0);
}
` },
  { key: 'blankfx', name: 'Empty effect', lang: 'shadertoy', kind: 'filter', src: `// New effect. iChannel0 is the incoming video.
uniform float uMix; // 0, 1, 1

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec4 c = texture(iChannel0, uv);
  fragColor = vec4(mix(c.rgb, 1.0 - c.rgb, uMix), 1.0);
}
` },
];
function codeTemplates() {
  return CODE_TEMPLATES.concat([
    { key: 'isfgen', name: 'ISF generator', lang: 'isf', kind: 'generator', src: ISF_TEMPLATE_GEN },
    { key: 'isffx', name: 'ISF filter', lang: 'isf', kind: 'filter', src: ISF_TEMPLATE_FILTER },
  ]);
}
const ISF_TEMPLATE_GEN = ISF_EXAMPLES[0].src.replace('Audio tunnel - ISF generator example', 'My generator');
const ISF_TEMPLATE_FILTER = ISF_EXAMPLES[2].src.replace('RGB kaleidoscope - ISF filter example', 'My filter');
function isfLibraryLoad() { try { return JSON.parse(localStorage.getItem('vectavj.isf') || '[]'); } catch (e) { return []; } }
function isfLibrarySave(list) { try { localStorage.setItem('vectavj.isf', JSON.stringify(list)); } catch (e) { } }
function shaderEntry(e) { const o = { name: e.name, src: e.src }; if (e.lang === 'shadertoy') { o.lang = 'shadertoy'; o.kind = e.kind === 'filter' ? 'filter' : 'generator'; o.channels = (e.channels || DEFAULT_CHANNELS).slice(); } return o; }
function addShaderToSet(entry) {
  S.shaders[entry.id] = shaderEntry(entry);
  const err = registerISF(entry.id);
  if (!err) { const lib = isfLibraryLoad().filter(x => x.id !== entry.id); lib.unshift(Object.assign({ id: entry.id }, shaderEntry(S.shaders[entry.id]))); isfLibrarySave(lib.slice(0, 100)); }
  dirty(); return err;
}
/** Live coding: compile `entry` for shader `id`; on success it replaces the running program, on failure the old one keeps running. */
function tryUpdateShader(id, entry) {
  const prev = S.shaders[id]; S.shaders[id] = Object.assign(shaderEntry(entry), { name: entry.name || (prev && prev.name) });
  if (prev && prev.kind && S.shaders[id].lang === 'shadertoy') S.shaders[id].kind = prev.kind; // kind is fixed once used
  const err = registerISF(id, true);
  if (err) { if (prev) S.shaders[id] = prev; else delete S.shaders[id]; const c = ISF.progs.get(id); if (c && c.prog) delete c.error; return err; }
  dirty(); return null;
}
function useShader(id) {
  const sh = S.shaders[id], c = ISF.progs.get(id);
  if (!c || !c.prog) return openCodeLab(id);
  if (sh.kind === 'filter') { const t = fxTarget(); if (!t) return toast('Select a clip or layer first'); t.list.push(newFx('isf:' + id)); renderInspector(); toast(sh.name + ' → ' + t.label); }
  else { const clip = newClip('gen', { gen: 'isf:' + id, name: sh.name }); loadIntoSel(clip); }
  dirty();
}
function removeShader(id) {
  delete S.shaders[id]; const c = ISF.progs.get(id); if (c && c.prog) gl.deleteProgram(c.prog); ISF.progs.delete(id);
  delete FX['isf:' + id]; delete GENS['isf:' + id];
  const strip = list => list.filter(f => f.type !== 'isf:' + id);
  S.master.fx = strip(S.master.fx);
  S.layers.forEach(L => { L.fx = strip(L.fx); L.clips = L.clips.map(c => c && c.gen === 'isf:' + id ? null : (c && (c.fx = strip(c.fx)), c)); });
  gridDirty = true; renderInspector(); if (libSection === 'shaders') renderLib(); dirty();
}
/** .fs / .isf → ISF; .glsl / .frag / .txt without an ISF header → Shadertoy-style GLSL (effect if it reads iChannel0). */
function importISFFile(file) {
  file.text().then(src => {
    let name = file.name.replace(/\.[^.]+$/, ''); let entry;
    if (/^\s*\/\*\s*\{/.test(src)) {
      try { const p = parseISF(src); if (p.meta.DESCRIPTION && p.meta.DESCRIPTION.length < 40) name = p.meta.DESCRIPTION; } catch (e) { }
      entry = { name, src };
    } else entry = { name, src, lang: 'shadertoy', kind: /\biChannel0\b/.test(src) ? 'filter' : 'generator' };
    const id = 'isf-' + uid(); entry.id = id;
    const err = addShaderToSet(entry);
    if (err) { toast('Shader has errors — opened in Code Lab'); openCodeLab(id); return; }
    toast(`${name} imported (${S.shaders[id].kind})`); useShader(id); if (libSection === 'shaders') renderLib();
  });
}
function openISFEditor(id) { openCodeLab(id); }

/* ---------- Code Lab editor: docked under the monitors (output keeps running) or expanded full screen */
const codeLab = { id: null, expanded: false, live: true, timer: 0 };
function codeHeaderLines(sh) { if (sh.lang === 'shadertoy') return 0; const m = sh.src.match(/^\s*\/\*[\s\S]*?\*\//); return m ? m[0].split('\n').length - 1 : 0; }
function openCodeLab(id, tpl) {
  const existing = id && S.shaders[id];
  const draft = existing ? Object.assign({}, existing, { channels: (existing.channels || DEFAULT_CHANNELS).slice() })
    : Object.assign({ channels: DEFAULT_CHANNELS.slice() }, tpl || CODE_TEMPLATES[0]);
  if (!existing) draft.name = (tpl || CODE_TEMPLATES[0]).name;
  draft.lang = draft.lang || 'isf';
  codeLab.id = existing ? id : null;
  const modal = $('#isfModal'); modal.classList.add('codelab'); modal.classList.toggle('expanded', codeLab.expanded);
  const sh = $('#isfSheet'); sh.innerHTML = '';
  const h = el('h2'); h.innerHTML = 'Code Lab<span class="spacer"></span>';
  const exp = el('button', 'cbtn', codeLab.expanded ? 'Dock' : 'Expand'); exp.onclick = () => { codeLab.expanded = !codeLab.expanded; modal.classList.toggle('expanded', codeLab.expanded); exp.textContent = codeLab.expanded ? 'Dock' : 'Expand'; };
  const x = el('button', 'cbtn', 'Close'); x.onclick = () => modal.classList.remove('open');
  h.append(exp, x); sh.appendChild(h);
  const top = el('div', 'clrow');
  const nm = el('input', 'tin'); nm.value = draft.name; nm.setAttribute('aria-label', 'Name'); nm.style.flex = '1'; nm.oninput = () => { draft.name = nm.value; if (codeLab.id) { S.shaders[codeLab.id].name = nm.value; const d = FX['isf:' + codeLab.id] || GENS['isf:' + codeLab.id]; if (d) d.name = nm.value; dirty(); } };
  top.appendChild(nm);
  const seg = (opts, cur, onPick, disabled) => { const c = el('div', 'chips seg'); opts.forEach(([k, n]) => { const b = el('button', 'chip' + (cur === k ? ' on' : ''), n); b.disabled = !!disabled; b.onclick = () => { onPick(k); }; c.appendChild(b); }); return c; };
  top.appendChild(seg([['shadertoy', 'GLSL (Shadertoy)'], ['isf', 'ISF']], draft.lang, k => { if (draft.lang === k) return; if (codeLab.id) return toast('Language is fixed once a shader is in the set — start a new one'); const t = codeTemplates().find(t => t.lang === k && t.kind === (draft.kind || 'generator')) || codeTemplates().find(t => t.lang === k); Object.assign(draft, { lang: k, src: t.src }); openCodeLabDraft(draft); }));
  if (draft.lang === 'shadertoy') top.appendChild(seg([['generator', 'Source'], ['filter', 'Effect']], draft.kind || 'generator', k => { if (codeLab.id) return toast('Source / effect is fixed once used — start a new one'); draft.kind = k; openCodeLabDraft(draft); }));
  sh.appendChild(top);
  if (draft.lang === 'shadertoy') {
    const chr = el('div', 'clrow chans');
    for (let i = 0; i < 4; i++) {
      const lab = el('label', null, 'iChannel' + i); const s = el('select', 'tin'); s.setAttribute('aria-label', 'iChannel' + i);
      CHANNEL_KINDS.forEach(([k, n]) => { const o = el('option', null, n); o.value = k; if (draft.channels[i] === k) o.selected = true; s.appendChild(o); });
      s.onchange = () => { draft.channels[i] = s.value; schedule(0); };
      lab.appendChild(s); chr.appendChild(lab);
    }
    sh.appendChild(chr);
  }
  const wrap = el('div', 'codewrap'); const gut = el('pre', 'gutter'); const ta = el('textarea', 'code'); ta.value = draft.src; ta.spellcheck = false; ta.setAttribute('aria-label', 'Shader code');
  ta.setAttribute('autocapitalize', 'off'); ta.setAttribute('autocorrect', 'off');
  wrap.append(gut, ta); sh.appendChild(wrap);
  const log = el('pre', 'log'); sh.appendChild(log);
  const ctl = el('div', 'clctl'); sh.appendChild(ctl);
  let errLines = new Set();
  const paintGutter = () => { const n = ta.value.split('\n').length; let s = ''; for (let i = 1; i <= n; i++) s += (errLines.has(i) ? '● ' : '') + i + '\n'; gut.textContent = s; gut.scrollTop = ta.scrollTop; };
  ta.addEventListener('scroll', () => { gut.scrollTop = ta.scrollTop; });
  ta.addEventListener('keydown', e => { if (e.key === 'Tab') { e.preventDefault(); const a = ta.selectionStart; ta.setRangeText('  ', a, ta.selectionEnd, 'end'); schedule(); } if ((e.metaKey || e.ctrlKey) && e.key === 'Enter') { e.preventDefault(); schedule(0); } });
  const showResult = (err, c) => {
    errLines = new Set(); const off = codeHeaderLines(draft);
    if (err) { shaderErrorLines(err).forEach(e => errLines.add(e.line + off)); log.textContent = err.replace(/\u0000/g, '').trim() + (codeLab.id ? '\n(the last working version keeps running)' : ''); log.classList.add('err'); }
    else if (c) { log.classList.remove('err'); log.textContent = `Compiled ✓  ${c.parsed.kind === 'filter' ? 'effect' : 'source'} · ${c.defs.length} control${c.defs.length === 1 ? '' : 's'}${c.parsed.passes.length > 1 ? ' · ' + c.parsed.passes.length + ' passes' : ''}${codeLab.live && codeLab.id ? ' · live' : ''}`; }
    ctl.textContent = c ? (c.defs.length ? 'Controls: ' + c.defs.map(d => `${d[0]} ${+d[1].toFixed(3)}–${+d[2].toFixed(3)}`).join(' · ') : 'No controls — declare `uniform float name; // min, max, default`') : '';
    paintGutter();
  };
  const compileNow = () => {
    draft.src = ta.value;
    if (codeLab.id) { const err = tryUpdateShader(codeLab.id, draft); showResult(err, ISF.progs.get(codeLab.id)); if (!err) { renderInspector(); if (libSection === 'shaders') renderLib(); } return err; }
    try { const c = compileShaderEntry(draft); gl.deleteProgram(c.prog); showResult(null, c); return null; } catch (e) { showResult(e.message, null); return e.message; }
  };
  const schedule = (ms = 350) => { clearTimeout(codeLab.timer); if (!codeLab.live && ms) { paintGutter(); return; } codeLab.timer = setTimeout(compileNow, ms); };
  ta.addEventListener('input', () => { paintGutter(); schedule(); });
  const bar = el('div', 'chips');
  const liveB = el('button', 'chip' + (codeLab.live ? ' on' : ''), 'Live'); liveB.title = 'Recompile while typing; errors keep the last working version on screen';
  liveB.onclick = () => { codeLab.live = !codeLab.live; liveB.classList.toggle('on', codeLab.live); };
  const run = el('button', 'chip', 'Compile ⌘↵'); run.onclick = () => compileNow();
  bar.append(liveB, run);
  if (!codeLab.id) {
    const add = el('button', 'chip on', draft.kind === 'filter' || (draft.lang === 'isf' && /"inputImage"/.test(ta.value)) ? 'Add effect' : 'Add source');
    add.onclick = () => {
      draft.src = ta.value; const sid = 'isf-' + uid();
      const err = addShaderToSet(Object.assign({ id: sid }, draft, { name: nm.value.trim() || 'Shader' }));
      if (err) { delete S.shaders[sid]; ISF.progs.delete(sid); showResult(err, null); return; }
      codeLab.id = sid; useShader(sid); if (libSection === 'shaders') renderLib(); openCodeLab(sid);
    };
    bar.appendChild(add);
  } else {
    const use = el('button', 'chip', S.shaders[codeLab.id].kind === 'filter' ? 'Add to selected' : 'Load into slot'); use.onclick = () => useShader(codeLab.id); bar.appendChild(use);
  }
  const tsel = el('select', 'tin tsel'); tsel.setAttribute('aria-label', 'Templates'); tsel.appendChild(Object.assign(el('option', null, 'Templates…'), { value: '' }));
  codeTemplates().forEach(t => { const o = el('option', null, `${t.name} (${t.lang === 'isf' ? 'ISF' : 'GLSL'} ${t.kind === 'filter' ? 'effect' : 'source'})`); o.value = t.key; tsel.appendChild(o); });
  tsel.onchange = () => { const t = codeTemplates().find(t => t.key === tsel.value); tsel.value = ''; if (!t) return; if (codeLab.id && (t.lang !== draft.lang || (t.lang === 'shadertoy' && t.kind !== S.shaders[codeLab.id].kind))) return toast('That template is a different type — start a new shader for it'); ta.value = t.src; paintGutter(); schedule(0); };
  bar.appendChild(tsel);
  const ex = el('button', 'chip', 'Export ' + (draft.lang === 'isf' ? '.fs' : '.glsl')); ex.onclick = () => downloadBlob(new Blob([ta.value], { type: 'text/plain' }), (nm.value || 'shader').replace(/[^\w-]+/g, '_') + (draft.lang === 'isf' ? '.fs' : '.glsl')); bar.appendChild(ex);
  const ff = el('button', 'chip', 'Export FFGL…'); ff.onclick = () => { draft.src = ta.value; draft.name = nm.value; try { const files = ffglExport(draft); downloadBlob(makeZip(files), files.zipName); toast('FFGL plugin source exported'); } catch (e) { toast(e.message); } }; bar.appendChild(ff);
  if (codeLab.id) { const rm = el('button', 'chip', 'Remove'); rm.onclick = () => { if (!confirm('Remove this shader and any clips/effects using it?')) return; removeShader(codeLab.id); modal.classList.remove('open'); }; bar.appendChild(rm); }
  sh.appendChild(bar);
  const help = el('details', 'clhelp'); help.innerHTML = `<summary>Uniforms &amp; channels</summary><div>
<b>Shadertoy:</b> iResolution, iTime, iTimeDelta, iFrame, iFrameRate, iDate, iMouse, iChannel0–3, iChannelResolution · write <code>mainImage(out vec4 fragColor, in vec2 fragCoord)</code>.<br>
<b>Transport &amp; audio (all shaders):</b> iBPM, iBeat (beats since start), iBar, iBeatPhase, iBarPhase (0–1), iLow, iMid, iHigh, iLevel, iKick (beat pulse), iPitch (0–1).<br>
<b>Channels:</b> Input = incoming video (effects) · Audio = 256×2 sound texture (y 0.25 spectrum, y 0.75 waveform) · Feedback = this shader's previous frame · Noise = 256×256 RGBA noise.<br>
<b>Controls:</b> <code>uniform float uAmount; // 0, 1, 0.5</code> → slider (min, max, default). int, bool, vec2, vec3/vec4 also work; add "color" in the comment for colour controls. Every control can be audio-modulated, MIDI/OSC-mapped and assigned to a macro.</div>`;
  sh.appendChild(help);
  modal.classList.add('open');
  showResult(existing ? (ISF.progs.get(id)?.error || null) : null, existing ? ISF.progs.get(id) : null);
  if (!existing) schedule(0);
  function openCodeLabDraft(d) { codeLab.id = null; openCodeLab(null, d); }
}
function downloadBlob(blob, name) { const a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; document.body.appendChild(a); a.click(); setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000); }
/** Inspector card: the shader's code as a collapsible block, edited live in place or expanded into Code Lab. */
function codeBlockCard(host, id) {
  const sh = S.shaders[id]; if (!sh) return;
  const card = el('div', 'card codecard'); const h = el('div', 'chead'); const t = el('h3'); t.textContent = 'Code · ' + sh.name;
  const ed = el('button', 'cbtn', 'Expand'); ed.onclick = () => openCodeLab(id);
  h.append(t, ed); card.appendChild(h);
  const b = el('div', 'cbody');
  const ta = el('textarea', 'code mini'); ta.value = sh.src; ta.spellcheck = false; ta.setAttribute('aria-label', 'Shader code (live)');
  const lg = el('div', 'empty-note'); lg.textContent = ISF.progs.get(id)?.error ? 'Error — tap Expand for details' : 'Live: edits apply as you type';
  let tm = 0;
  ta.oninput = () => { clearTimeout(tm); tm = setTimeout(() => { const err = tryUpdateShader(id, Object.assign({}, S.shaders[id], { src: ta.value })); lg.textContent = err ? '✕ ' + (shaderErrorLines(err)[0] ? 'line ' + (shaderErrorLines(err)[0].line + codeHeaderLines(S.shaders[id])) + ': ' + shaderErrorLines(err)[0].msg : err.slice(0, 120)) + ' — last working version still running' : 'Compiled ✓ live'; lg.classList.toggle('err', !!err); }, 400); };
  b.append(ta, lg); card.appendChild(b); host.appendChild(card);
}

/* ---------- FFGL export: an FFGL 2.x "quickstart" plugin (Resolume Avenue / Arena, desktop) */
function ffglExport(sh) {
  const p = parseShader(sh);
  if (p.passes.length > 1) throw new Error('FFGL export supports single-pass shaders');
  const cls = 'VJ' + ((sh.name || 'Shader').replace(/[^A-Za-z0-9]+/g, ' ').trim().split(/\s+/).map(w => w[0].toUpperCase() + w.slice(1)).join('') || 'Shader').slice(0, 40);
  let hsh = 0; for (const ch of cls + sh.src.length) hsh = (hsh * 31 + ch.charCodeAt(0)) >>> 0;
  const ab = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; const pid = 'V' + [0, 1, 2].map(i => ab[(hsh >>> (i * 5)) % ab.length]).join('');
  const isFx = p.kind === 'filter', base = isFx ? 'Effect' : 'Source';
  const params = [], defines = [];
  const add = s => params.push('\t' + s + ';');
  for (const i of p.inputs) {
    const n = i.name;
    if (i.type === 'float') add(`AddParam( ParamRange::Create( "${n}", ${fl(num(i.def, num(i.min, 0)))}, { ${fl(num(i.min, 0))}, ${fl(num(i.max, 1))} } ) )`);
    else if (i.type === 'long') { const v = Array.isArray(i.values) && i.values.length ? i.values : [num(i.min, 0), num(i.max, 1)]; add(`AddParam( ParamRange::CreateInteger( "${n}_i", ${Math.round(num(i.def, v[0]))}, { ${fl(Math.min(...v))}, ${fl(Math.max(...v))} } ) )`); defines.push(`#define ${n} int(${n}_i)`); }
    else if (i.type === 'bool' || i.type === 'event') add(`AddParam( ParamBool::Create( "${n}", ${i.def ? 'true' : 'false'} ) )`);
    else if (i.type === 'point2D' || i.type === 'vec3' || i.type === 'vec4') {
      const comps = ['x', 'y', 'z', 'w'].slice(0, i.type === 'point2D' ? 2 : i.type === 'vec3' ? 3 : 4);
      const mn = Array.isArray(i.min) ? i.min : comps.map(() => num(i.min, 0)), mx = Array.isArray(i.max) ? i.max : comps.map(() => num(i.max, 1)), d = Array.isArray(i.def) ? i.def : comps.map(() => .5);
      comps.forEach((c, k) => add(`AddParam( ParamRange::Create( "${n}_${c}", ${fl(num(d[k], 0))}, { ${fl(num(mn[k], 0))}, ${fl(num(mx[k], 1))} } ) )`));
      defines.push(`#define ${n} vec${comps.length}(${comps.map(c => n + '_' + c).join(', ')})`);
    }
    else if (i.type === 'color') add(`AddHueColorParam( "${n}" )`);
    else if (i.type === 'color3') add(`AddRGBColorParam( "${n}" )`);
    else if (i.type === 'audio' || i.type === 'audioFFT') { defines.push(`#define ${n} vjFFTTex`, `#define _${n}_imgSize vec2(512.0, 1.0)`); }
    else if (i.type === 'image') { defines.push(`#define ${n} ${isFx ? 'inputTexture' : 'vjBlackTex'}`, `#define _${n}_imgSize resolution`); }
  }
  let body;
  const common = `in vec2 i_uv;\n${isFx ? 'uniform sampler2D inputTexture;\n' : ''}uniform sampler2D vjAudioTex;\nuniform sampler2D vjFFTTex;\nuniform sampler2D vjNoiseTex;\nuniform sampler2D vjBlackTex;\nuniform float vjLow;\nuniform float vjMid;\nuniform float vjHigh;\nuniform float vjLevel;\nuniform float vjKick;\nuniform float vjBeatClock;\n` +
    `#define iBPM bpm\n#define iBeat vjBeatClock\n#define iBar (vjBeatClock * 0.25)\n#define iBeatPhase fract(vjBeatClock)\n#define iBarPhase phase\n#define iLow vjLow\n#define iMid vjMid\n#define iHigh vjHigh\n#define iLevel vjLevel\n#define iKick vjKick\n#define iPitch 0.0\n`;
  if (p.lang === 'shadertoy') {
    const chMap = { input: isFx ? 'inputTexture' : 'vjBlackTex', audio: 'vjAudioTex', feedback: isFx ? 'inputTexture' : 'vjBlackTex', noise: 'vjNoiseTex', none: 'vjBlackTex' };
    const chRes = { input: 'vec3(resolution, 1.0)', audio: 'vec3(512.0, 2.0, 1.0)', feedback: 'vec3(resolution, 1.0)', noise: 'vec3(256.0, 256.0, 1.0)', none: 'vec3(1.0)' };
    const code = stCleanCode(sh.src).replace(/^[ \t]*uniform\s+(float|int|bool|vec2|vec3|vec4)\s+([A-Za-z_]\w*)\s*;.*$/mg, (m, t, n) => p.inputs.some(i => i.name === n) ? '// ' + m.trim() + '   (FFGL parameter)' : m);
    const hasMainImage = /\bvoid\s+mainImage\s*\(/.test(code);
    body = common + p.channels.map((k, i) => `#define iChannel${i} ${chMap[k]}`).join('\n') + '\n' +
      `#define iChannelResolution vec3[4](${p.channels.map(k => chRes[k]).join(', ')})\n#define iResolution vec3(resolution, 1.0)\n#define iTime time\n#define iTimeDelta deltaTime\n#define iFrame frame\n#define iFrameRate 60.0\n#define iMouse vec4(0.0)\n#define iDate vec4(0.0)\n#define iSampleRate 44100.0\n` +
      (hasMainImage ? '' : '#define gl_FragColor fragColor\n') + defines.join('\n') + '\n\n' + code +
      (hasMainImage ? '\n\nvoid main()\n{\n\tvec4 c = vec4( 0.0, 0.0, 0.0, 1.0 );\n\tmainImage( c, i_uv * resolution );\n\tfragColor = vec4( c.rgb, 1.0 );\n}\n' : '');
  } else {
    let code = isfTranslateCode(p.code).replace(/\bisf_out\b/g, 'fragColor');
    body = common + `#define TIME time\n#define TIMEDELTA deltaTime\n#define RENDERSIZE resolution\n#define PASSINDEX 0\n#define FRAMEINDEX frame\n#define DATE vec4(0.0)\n#define isf_FragNormCoord i_uv\n` + defines.join('\n') + '\n\n' + code;
  }
  const esc = body.includes(')"') ? body.replace(/\)"/g, ') "') : body;
  const H = `#pragma once
#include <FFGLSDK.h>

// ${sh.name} — exported from Vektur VJ Code Lab (Dream Music Temple)
class ${cls} : public ffglqs::${base}
{
public:
	${cls}();
	FFResult Init() override;
	void Update() override;
	FFResult Render( ProcessOpenGLStruct* pGL ) override;
	void Clean() override;

private:
	std::shared_ptr< ffglqs::ParamFFT > fft;
	GLuint audioTex = 0, fftTex = 0, noiseTex = 0, blackTex = 0;
	float lastBarBeat = 0.0f;
	int barCount = 0;
};
`;
  const C = `#include "${cls}.h"
#include <cmath>
#include <vector>
using namespace ffglex;
using namespace ffglqs;

// ${sh.name} — ${isFx ? 'effect' : 'source'} exported from Vektur VJ Code Lab.
// Build with the FFGL SDK (github.com/resolume/ffgl): see README.txt in this folder.
static PluginInstance p = ${base}::CreatePlugin< ${cls} >( { "${pid}", "${(sh.name || 'Vecta Shader').replace(/"/g, '').slice(0, 15)}" } );

static const std::string fshader = R"(
${esc}
)";

${cls}::${cls}()
{
	SetFragmentShader( fshader );
${params.join('\n')}
	fft = ParamFFT::Create( "VJ Audio" );
	AddParam( fft );
}

static GLuint makeTexture( GLint internalFormat, GLsizei w, GLsizei h, GLenum format, GLenum type, const void* data, GLint wrap )
{
	GLuint t = 0;
	glGenTextures( 1, &t );
	glBindTexture( GL_TEXTURE_2D, t );
	glTexImage2D( GL_TEXTURE_2D, 0, internalFormat, w, h, 0, format, type, data );
	glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR );
	glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR );
	glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, wrap );
	glTexParameteri( GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, wrap );
	glBindTexture( GL_TEXTURE_2D, 0 );
	return t;
}

FFResult ${cls}::Init()
{
	std::vector< float > zeros( 512 * 2, 0.0f );
	audioTex = makeTexture( GL_R32F, 512, 2, GL_RED, GL_FLOAT, zeros.data(), GL_CLAMP_TO_EDGE );
	fftTex   = makeTexture( GL_R32F, 512, 1, GL_RED, GL_FLOAT, zeros.data(), GL_CLAMP_TO_EDGE );
	std::vector< unsigned char > noise( 256 * 256 * 4 );
	unsigned int s = 1234567u;
	for( auto& v : noise ) { s ^= s << 13; s ^= s >> 17; s ^= s << 5; v = (unsigned char)( s & 255u ); }
	noiseTex = makeTexture( GL_RGBA8, 256, 256, GL_RGBA, GL_UNSIGNED_BYTE, noise.data(), GL_REPEAT );
	unsigned char black[ 4 ] = { 0, 0, 0, 255 };
	blackTex = makeTexture( GL_RGBA8, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, black, GL_CLAMP_TO_EDGE );
	return FF_SUCCESS;
}

void ${cls}::Update()
{
	Audio& audio = audioParams[ fft ];
	shader.Set( "vjLow", audio.GetBass() );
	shader.Set( "vjMid", audio.GetMed() );
	shader.Set( "vjHigh", audio.GetHigh() );
	shader.Set( "vjLevel", audio.GetVolume() );
	// continuous beat clock from the host's bar phase
	float b = barPhase * 4.0f;
	if( b + 0.5f < lastBarBeat ) barCount++;
	lastBarBeat = b;
	float beat = barCount * 4.0f + b;
	shader.Set( "vjBeatClock", beat );
	shader.Set( "vjKick", std::pow( 1.0f - ( beat - std::floor( beat ) ), 4.0f ) );
	// sound textures: row 0 = spectrum, row 1 = waveform (not provided by FFGL hosts, left at 0.5)
	std::vector< float > rows( 1024, 0.5f );
	size_t n = fft->fftData.size();
	for( size_t i = 0; i < 512; ++i ) rows[ i ] = n ? fft->fftData[ i * n / 512 ] : 0.0f;
	glBindTexture( GL_TEXTURE_2D, audioTex );
	glTexSubImage2D( GL_TEXTURE_2D, 0, 0, 0, 512, 2, GL_RED, GL_FLOAT, rows.data() );
	glBindTexture( GL_TEXTURE_2D, fftTex );
	glTexSubImage2D( GL_TEXTURE_2D, 0, 0, 0, 512, 1, GL_RED, GL_FLOAT, rows.data() );
	glBindTexture( GL_TEXTURE_2D, 0 );
	shader.Set( "vjAudioTex", 1 );
	shader.Set( "vjFFTTex", 2 );
	shader.Set( "vjNoiseTex", 3 );
	shader.Set( "vjBlackTex", 4 );
}

FFResult ${cls}::Render( ProcessOpenGLStruct* pGL )
{
	const GLuint textures[ 4 ] = { audioTex, fftTex, noiseTex, blackTex };
	for( int i = 0; i < 4; ++i )
	{
		glActiveTexture( GL_TEXTURE1 + i );
		glBindTexture( GL_TEXTURE_2D, textures[ i ] );
	}
	glActiveTexture( GL_TEXTURE0 );
	FFResult result = ${base}::Render( pGL );
	for( int i = 0; i < 4; ++i )
	{
		glActiveTexture( GL_TEXTURE1 + i );
		glBindTexture( GL_TEXTURE_2D, 0 );
	}
	glActiveTexture( GL_TEXTURE0 );
	return result;
}

void ${cls}::Clean()
{
	const GLuint textures[ 4 ] = { audioTex, fftTex, noiseTex, blackTex };
	glDeleteTextures( 4, textures );
	audioTex = fftTex = noiseTex = blackTex = 0;
}
`;
  const lib = 'ffgl-plugin-' + cls.toLowerCase();
  const CM = `add_library(${lib} STATIC)
add_library(ffgl::plugin::${cls.toLowerCase()} ALIAS ${lib})
target_sources(${lib} PRIVATE ${cls}.h ${cls}.cpp)
target_link_libraries(${lib} PRIVATE ffgl::sdk)

install(
    TARGETS     ${lib}
    EXPORT      ffgl--plugin-${cls.toLowerCase()}-targets
    DESTINATION \${CMAKE_INSTALL_LIBDIR}
)
`;
  const R = `${sh.name} — FFGL ${isFx ? 'effect' : 'source'} exported from Vektur VJ Code Lab

FFGL plugins are desktop plug-ins (Resolume Avenue / Arena and other FFGL hosts on macOS and Windows).
They can't be loaded on iPad, so Vektur VJ exports the source for you to build on a computer.

1. Get the FFGL SDK:  git clone https://github.com/resolume/ffgl
2. Copy this folder to ffgl/source/plugins/${cls}
3. Either add "add_subdirectory(${cls})" to ffgl/source/plugins/CMakeLists.txt, or add ${cls}.h and ${cls}.cpp
   to the plugin project in ffgl/build (Xcode on macOS, Visual Studio on Windows) the same way as the
   example plugins.
4. Build, then copy the .bundle (macOS) or .dll (Windows) into Resolume's Extra Effects folder.

Plugin ID: ${pid} (must be unique in your plugin folder — edit it in ${cls}.cpp if two plugins clash).

What maps across
- Controls become FFGL parameters (vec2/vec3 controls become one parameter per component).
- iTime, iResolution, iFrame, iBPM, iBeat, iBar, iBarPhase come from the host.
- iLow / iMid / iHigh / iLevel come from Resolume's audio (the "VJ Audio" FFT parameter: pick a source in Resolume).
- iChannel "Audio" is a 512×2 texture (spectrum in row 0). FFGL hosts provide no waveform, so row 1 is flat.
- iChannel "Feedback" is not available in FFGL; it reads the input (effects) or black (sources).
- iPitch is 0.
`;
  return { zipName: cls + '-FFGL.zip', files: [[cls + '/' + cls + '.h', H], [cls + '/' + cls + '.cpp', C], [cls + '/CMakeLists.txt', CM], [cls + '/README.txt', R]] };
}
function fl(v) { const s = String(+(+v).toFixed(6)); return (s.includes('.') || s.includes('e') ? s : s + '.0') + 'f'; }
/** Minimal ZIP (stored, no compression). */
function makeZip(pkg) {
  const files = pkg.files || pkg; const enc = new TextEncoder(); const parts = [], central = []; let off = 0;
  const crcT = makeZip.t || (makeZip.t = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; }));
  const crc = b => { let c = 0xFFFFFFFF; for (const x of b) c = crcT[(c ^ x) & 255] ^ (c >>> 8); return (c ^ 0xFFFFFFFF) >>> 0; };
  for (const [name, text] of files) {
    const data = enc.encode(text), nb = enc.encode(name), c = crc(data);
    const lh = new DataView(new ArrayBuffer(30)); lh.setUint32(0, 0x04034b50, true); lh.setUint16(4, 20, true); lh.setUint16(8, 0, true); lh.setUint32(14, c, true); lh.setUint32(18, data.length, true); lh.setUint32(22, data.length, true); lh.setUint16(26, nb.length, true);
    parts.push(new Uint8Array(lh.buffer), nb, data);
    const ch = new DataView(new ArrayBuffer(46)); ch.setUint32(0, 0x02014b50, true); ch.setUint16(4, 20, true); ch.setUint16(6, 20, true); ch.setUint32(16, c, true); ch.setUint32(20, data.length, true); ch.setUint32(24, data.length, true); ch.setUint16(28, nb.length, true); ch.setUint32(42, off, true);
    central.push(new Uint8Array(ch.buffer), nb); off += 30 + nb.length + data.length;
  }
  const csize = central.reduce((a, b) => a + b.length, 0);
  const end = new DataView(new ArrayBuffer(22)); end.setUint32(0, 0x06054b50, true); end.setUint16(8, files.length, true); end.setUint16(10, files.length, true); end.setUint32(12, csize, true); end.setUint32(16, off, true);
  return new Blob([...parts, ...central, new Uint8Array(end.buffer)], { type: 'application/zip' });
}
