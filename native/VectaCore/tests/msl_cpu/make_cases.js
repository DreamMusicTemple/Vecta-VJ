// Builds the GLSL → Metal test corpus from the web build itself:
//   for every Code Lab template, ISF example and extra test shader it writes
//   cases/<name>.glsl   – the exact GLSL ES 3.00 the web build compiles
//   cases/<name>.json   – uniform values, sampler → test-texture mapping, repeat samplers
//   cases/<name>.ref    – the WebGL render (64×36 RGBA8, row 0 = bottom, as GL reads it)
// plus the shared test textures (cases/tex_*.bin, RGBA float32, row 0 = top like Metal).
// Usage: node make_cases.js <path to web/vecta-vj.html> <out dir>
const { chromium } = require('/opt/npm-tools/node_modules/playwright');
const fs = require('fs');
const [, , html, out] = process.argv;
const EXTRA = [
  { name: 'translator_torture', lang: 'shadertoy', kind: 'filter', src: `// exercises the translator
uniform float uAmt; // 0, 1, 0.7
const int N = 5;
const float PI = 3.14159265;
const vec3 W = vec3(0.299, 0.587, 0.114);
float gState = 0.0;
float tStart = 0.0;
struct Hit { float d; vec3 col; };
float sdCircle(vec2 p, float r);
Hit scene(vec2 p) {
  Hit h = Hit(1e9, vec3(0.0));
  for (int i = 0; i < N; i++) {
    float fi = float(i);
    vec2 c = vec2(cos(fi * 2.0 * PI / float(N) + tStart), sin(fi * 2.0 * PI / float(N))) * 0.3;
    float d = sdCircle(p - c, 0.08 + 0.02 * fi);
    if (d < h.d) { h.d = d; h.col = 0.5 + 0.5 * cos(vec3(0.0, 2.0, 4.0) + fi); }
  }
  gState += 1.0;
  return h;
}
float sdCircle(vec2 p, float r) { return length(p) - r; }
void accumulate(inout vec3 acc, in vec3 c, out float lum) { acc += c; lum = dot(c, W); }
mat2 rot(float a) { float s = sin(a), c = cos(a); return mat2(c, -s, s, c); }
void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;
  p = rot(0.3) * p;
  tStart = iTime * 0.5;
  Hit h = scene(p);
  vec3 acc = vec3(0.0); float lum;
  vec3 tex = texture(iChannel0, uv).rgb;
  accumulate(acc, mix(tex, h.col, smoothstep(0.01, 0.0, h.d) * uAmt), lum);
  float arr[3] = float[3](0.2, 0.5, 0.8);
  int k = int(mod(floor(uv.x * 9.0), 3.0));
  acc *= 0.6 + arr[k] * 0.5;
  mat3 m = mat3(1.0, 0.1, 0.0, 0.0, 1.0, 0.1, 0.1, 0.0, 1.0);
  acc = inverse(m) * (m * acc);
  vec4 tf = texelFetch(iChannel0, ivec2(fragCoord) / 2, 0);
  ivec2 ts = textureSize(iChannel0, 0);
  acc += tf.rgb * 0.1 * float(ts.x) / 64.0;
  float a = atan(p.y, p.x);
  acc += 0.05 * step(0.0, sin(a * 6.0)) * clamp(lum, 0.0, 1.0);
  acc = max(acc, 0.0) * (gState > 0.5 ? 1.0 : 0.0);
  fragColor = vec4(min(acc, vec3(1.0)), 1.0);
}
` },
  { name: 'drambo_style', lang: 'isf', src: `/*{
  "DESCRIPTION": "Drambo-style ISF test",
  "INPUTS": [
    { "NAME": "inputImage", "TYPE": "image" },
    { "NAME": "mode", "TYPE": "long", "VALUES": [0, 1, 2], "DEFAULT": 1 },
    { "NAME": "invert", "TYPE": "bool", "DEFAULT": true },
    { "NAME": "amount", "TYPE": "float", "DEFAULT": 0.6, "MIN": 0.0, "MAX": 1.0 },
    { "NAME": "tint", "TYPE": "color", "DEFAULT": [1.0, 0.5, 0.2, 1.0] },
    { "NAME": "center", "TYPE": "point2D", "DEFAULT": [0.5, 0.5] },
    { "NAME": "fft", "TYPE": "audioFFT" }
  ]
}*/
varying vec2 texOffset;
void main() {
  vec2 px = isf_FragNormCoord * RENDERSIZE;
  vec4 c = IMG_PIXEL(inputImage, px + vec2(1.0, 0.0));
  vec2 sz = IMG_SIZE(inputImage);
  float f = IMG_NORM_PIXEL(fft, vec2(isf_FragNormCoord.x, 0.5)).r;
  if (mode == 1) c.rgb = mix(c.rgb, tint.rgb * f * 2.0, amount);
  if (invert) c.rgb = 1.0 - c.rgb;
  c.rgb *= smoothstep(0.7, 0.0, distance(isf_FragNormCoord, center)) + 0.2 * sz.x / 64.0;
  gl_FragColor = vec4(c.rgb, 1.0);
}
` },
];
(async () => {
  fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch({ executablePath: '/opt/pw-browsers/chromium-1194/chrome-linux/chrome', args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const p = await b.newPage();
  await p.goto('file://' + html); await p.waitForTimeout(1200);
  const res = await p.evaluate((EXTRA) => {
    const W = 64, H = 36;
    // deterministic test textures (GL upload order: row 0 = bottom)
    const mk = (w, h, f) => { const d = new Uint8Array(w * h * 4); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const v = f(x, y); for (let c = 0; c < 4; c++) d[(y * w + x) * 4 + c] = v[c]; } return { w, h, d: Array.from(d) }; };
    const texes = {
      grad: mk(64, 36, (x, y) => [x * 4, y * 7, (x * y) % 256, 255]),
      audio: mk(256, 2, (x, y) => y === 0 ? [Math.round(255 * Math.abs(Math.sin(x * .05)) * (1 - x / 300)), 0, 0, 255] : [128 + Math.round(100 * Math.sin(x * .2)), 0, 0, 255]),
      noise: mk(256, 256, (x, y) => { let s = (x * 73856093 ^ y * 19349663) >>> 0; s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0; return [s & 255, (s >> 8) & 255, (s >> 16) & 255, 255]; }),
      spec: mk(64, 1, (x) => [Math.round(255 * Math.abs(Math.sin(x * .3)) * (1 - x / 80)), 0, 0, 255]),
      wave: mk(256, 1, (x) => [128 + Math.round(90 * Math.sin(x * .2)), 0, 0, 255]),
      black: mk(1, 1, () => [0, 0, 0, 255]),
    };
    const glt = {};
    const up = (k, rep) => { const t = texes[k]; const g = gl.createTexture(); gl.bindTexture(gl.TEXTURE_2D, g); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, t.w, t.h, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(t.d)); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR); const wr = rep ? gl.REPEAT : gl.CLAMP_TO_EDGE; gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, wr); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wr); return g; };
    const known = { iTime: [1.3], TIME: [1.3], iTimeDelta: [1 / 60], TIMEDELTA: [1 / 60], iFrame: [7], FRAMEINDEX: [7], PASSINDEX: [0], iFrameRate: [60], iMouse: [0, 0, 0, 0], iDate: [2026, 9, 16, 3600], DATE: [2026, 10, 16, 3600], iSampleRate: [44100], iResolution: [W, H, 1], RENDERSIZE: [W, H], iBPM: [128], iBeat: [5.25], iBar: [1.3125], iBeatPhase: [.25], iBarPhase: [.3125], iLow: [.6], iMid: [.4], iHigh: [.3], iLevel: [.5], iKick: [.7], iPitch: [.4], iChannelTime: [1.3, 1.3, 1.3, 1.3] };
    const cases = [];
    const stable = CODE_TEMPLATES.filter(t => t.key === 'polar' || t.key === 'glitch').map(t => ({ name: 'stablehash_' + t.key, lang: t.lang, kind: t.kind, src: t.src.replace(/43758\.5\d*/g, '3.7') }));
    const all = stable.concat(CODE_TEMPLATES).map(t => t.key ? ({ name: 'tpl_' + t.key, lang: t.lang, kind: t.kind, src: t.src }) : t)
      .concat(ISF_EXAMPLES.filter(e => !e.src.includes('PASSES')).map(e => ({ name: 'isf_' + e.id.replace(/-/g, '_'), lang: 'isf', src: e.src })))
      .concat(typeof PRESET_SHADERS === 'object' ? Object.entries(PRESET_SHADERS).filter(([k]) => k !== 'nebula360' /* sin-hash of large values: GPU-dependent, tested via stablehash_ */).map(([k, v]) => ({ name: 'preset_' + k, lang: 'shadertoy', kind: v.kind, src: v.src })).concat([{ name: 'stablehash_preset_nebula360', lang: 'shadertoy', kind: 'generator', src: PRESET_SHADERS.nebula360.src.replace(/43758\.5\d*/g, '3.7') }]) : [])
      .concat(EXTRA);
    for (const sh of all) {
      const entry = { name: sh.name, src: sh.src, lang: sh.lang, kind: sh.kind, channels: DEFAULT_CHANNELS.slice() };
      const parsed = parseShader(entry);
      const glsl = parsed.lang === 'shadertoy' ? stFragmentSource(parsed) : isfFragmentSource(parsed);
      const c = compileShaderEntry(entry);
      const defs = c.defs; const vals = {};
      // uniforms → values
      const nU = gl.getProgramParameter(c.prog, gl.ACTIVE_UNIFORMS); gl.useProgram(c.prog);
      const tg = target(W, H); gl.useProgram(c.prog); const samplers = {}; const repeat = []; let unit = 0; const dbg = []; gl.getError();
      const chanTex = { input: 'grad', audio: 'audio', feedback: 'black', noise: 'noise', none: 'black' };
      for (let i = 0; i < nU; i++) {
        const info = gl.getActiveUniform(c.prog, i); const name = info.name.replace('[0]', ''); const loc = gl.getUniformLocation(c.prog, info.name);
        if (info.type === gl.SAMPLER_2D) {
          let k = 'black';
          const m = name.match(/^iChannel(\d)$/); if (m) k = chanTex[parsed.channels[+m[1]]];
          const inp = parsed.inputs.find(x => x.name === name);
          if (inp) k = inp.type === 'image' ? 'grad' : inp.type === 'audioFFT' ? 'spec' : inp.type === 'audio' ? 'wave' : 'black';
          if (k === 'noise') repeat.push(name);
          samplers[name] = k; gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, up(k, k === 'noise')); gl.uniform1i(loc, unit); unit++;
          continue;
        }
        let v = known[name];
        if (!v && name === 'iChannelResolution') v = parsed.channels.flatMap(ch => { const t = texes[chanTex[ch]]; return [t.w, t.h, 1]; });
        if (!v && /^_(\w+)_imgSize$/.test(name)) { const nm = name.match(/^_(\w+)_imgSize$/)[1]; const inp = parsed.inputs.find(x => x.name === nm); const t = texes[inp ? (inp.type === 'image' ? 'grad' : inp.type === 'audioFFT' ? 'spec' : inp.type === 'audio' ? 'wave' : 'black') : 'black']; v = [t.w, t.h]; }
        if (!v) {
          const d = defs.filter(d => d[0] === name || d[0].startsWith(name + '.'));
          v = d.length ? d.map(x => x[3]) : [0.37];
        }
        vals[name] = v;
        const t = info.type;
        if (t === gl.FLOAT) gl.uniform1fv(loc, new Float32Array(v.length > 1 ? v : [v[0]]));
        else if (t === gl.FLOAT_VEC2) gl.uniform2fv(loc, new Float32Array(v)); else if (t === gl.FLOAT_VEC3) gl.uniform3fv(loc, new Float32Array(v)); else if (t === gl.FLOAT_VEC4) gl.uniform4fv(loc, new Float32Array(v));
        else if (t === gl.INT || t === gl.BOOL) gl.uniform1i(loc, Math.round(v[0]));
        const e = gl.getError(); if (e) dbg.push(name + ':' + e + ':' + t);
      }
      gl.bindFramebuffer(gl.FRAMEBUFFER, tg.fb); gl.viewport(0, 0, W, H); gl.bindVertexArray(vao); gl.drawArrays(gl.TRIANGLES, 0, 3);
      const px = new Uint8Array(W * H * 4); gl.readPixels(0, 0, W, H, gl.RGBA, gl.UNSIGNED_BYTE, px);
      cases.push({ name: sh.name, glsl, vals, samplers, repeat, ref: Array.from(px), err: gl.getError() + ' ' + dbg.join(',') });
    }
    // textures as RGBA float, row 0 = top (Metal)
    const metalTex = {}; for (const k in texes) { const t = texes[k]; const f = []; for (let y = t.h - 1; y >= 0; y--) for (let x = 0; x < t.w; x++) for (let c = 0; c < 4; c++) f.push(t.d[(y * t.w + x) * 4 + c] / 255); metalTex[k] = { w: t.w, h: t.h, f }; }
    return { cases, metalTex };
  }, EXTRA);
  for (const k in res.metalTex) { const t = res.metalTex[k]; const buf = Buffer.alloc(8 + t.f.length * 4); buf.writeInt32LE(t.w, 0); buf.writeInt32LE(t.h, 4); t.f.forEach((v, i) => buf.writeFloatLE(v, 8 + i * 4)); fs.writeFileSync(`${out}/tex_${k}.bin`, buf); }
  for (const c of res.cases) {
    fs.writeFileSync(`${out}/${c.name}.glsl`, c.glsl);
    fs.writeFileSync(`${out}/${c.name}.json`, JSON.stringify({ vals: c.vals, samplers: c.samplers, repeat: c.repeat }, null, 1));
    fs.writeFileSync(`${out}/${c.name}.ref`, Buffer.from(c.ref));
    console.log(c.name, 'glErr', c.err);
  }
  await b.close();
})();
