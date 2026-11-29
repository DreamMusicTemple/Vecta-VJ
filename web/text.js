/* ============================================================ TEXT ENGINE
   Text clips: 25 fonts (24 bundled SIL OFL fonts + system), fill / outline / glow / gradient,
   tracking, and animations. GPU animations run in the text shader (SYS_GLSL.text);
   Typewriter, Decode and Lyrics change the string itself, so they re-render the canvas.
   The canvas holds the fill in red and the outline in green; the shader colours them. */
function textParamDefs() {
  return [['Size', .1, 3, .55], ['Hue', -1, 1, .08], ['Hue 2', -1, 1, -1], ['Glow', 0, 1, .35], ['Speed', 0, 4, 1],
    ['Amount', 0, 1, .5], ['Pulse', 0, 1, .5], ['Outline', 0, 1, 0], ['Tracking', -.1, .5, .02]];
}
function mediaParamDefs() { return [['Size', .1, 3, 1], ['Hue', -1, 1, -1], ['Pulse', 0, 1, 0]]; }
function clipDefs(c) {
  if (c.kind === 'gen') return GENS[c.gen] ? GENS[c.gen].params : [];
  if (c.kind === 'text') return textParamDefs();
  if (c.kind === 'patch') return [];
  return mediaParamDefs();
}
function textAnims() {
  return [['static', 'Static'], ['wave', 'Wave'], ['glitch', 'Glitch'], ['marquee', 'Marquee'], ['flicker', 'Flicker'], ['zoom', 'Beat zoom'],
    ['tilt', 'Tilt 3D'], ['wipe', 'Wipe'], ['type', 'Typewriter'], ['decode', 'Decode'], ['lyrics', 'Lyrics']];
}
const TEXT_ANIM_KEYS = ['static', 'wave', 'glitch', 'marquee', 'flicker', 'zoom', 'tilt', 'wipe', 'type', 'decode', 'lyrics'];
function textPresets() {
  return [
    { name: 'Neon Title', text: 'DREAM MUSIC TEMPLE', font: 'orbitron', anim: 'static', params: { Hue: .9, 'Hue 2': .55, Glow: .8, Outline: .9, Tracking: .12, Size: .6 } },
    { name: 'Glitch Logo', text: 'VEKTUR VJ', font: 'tektur', anim: 'glitch', params: { Hue: .5, Amount: .7, Glow: .4, Size: .7, Tracking: .05 } },
    { name: 'Decode', text: 'SYSTEM ONLINE', font: 'sharetech', anim: 'decode', params: { Hue: .36, Glow: .5, Speed: 1.2, Tracking: .1 } },
    { name: 'Lyrics', text: 'First line of the song\nSecond line\nThird line\nChorus!', font: 'exo2', anim: 'lyrics', params: { Hue: -1, Glow: .3, Amount: .5, Size: .5 } },
    { name: 'Retro Wave', text: 'NIGHT DRIVE', font: 'monoton', anim: 'tilt', params: { Hue: .85, 'Hue 2': .08, Glow: .7, Amount: .6, Size: .65 } },
    { name: 'Marquee', text: 'ALL NIGHT LONG  •  ', font: 'audiowide', anim: 'marquee', params: { Hue: .12, Speed: 1, Glow: .3, Size: 1 } },
  ];
}
/** Built-in fonts, then the fonts imported into this set (web/fonts-import.js). */
function textFontList() { return typeof userFontList === 'function' ? TEXT_FONTS.concat(userFontList()) : TEXT_FONTS; }
function textFont(key) { const f = textFontList().find(x => x[0] === key) || TEXT_FONTS[0]; return f; }
function textHash(n) { n = Math.sin(n * 12.9898) * 43758.5453; return n - Math.floor(n); }
const DECODE_GLYPHS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789#$%&*+=<>/\\';
/** The string a text clip shows right now (animations that change characters). */
function textShown(clip) {
  const txt = String(clip.text ?? ''), anim = clip.anim || 'static';
  const sp = effVal(clip, ['Speed', 0, 4, 1]), amt = effVal(clip, ['Amount', 0, 1, .5]);
  if (anim === 'lyrics') {
    const lines = txt.split('\n').filter(l => l.trim()); if (!lines.length) return '';
    const bpl = [1, 2, 4, 8, 16][Math.round(clamp(amt, 0, 1) * 4)];
    return lines[Math.floor(Math.max(0, clock.phase) / bpl) % lines.length];
  }
  if (anim === 'type' || anim === 'decode') {
    const n = txt.length, rate = 2 + sp * 10, period = n / rate + 2.5;
    const t = ((Math.abs(clip.t) % period) + period) % period;
    if (anim === 'type') { const k = Math.min(n, Math.floor(t * rate)); return txt.slice(0, k) + (k < n && Math.floor(t * 4) % 2 ? '_' : ''); }
    const tick = Math.floor(t * 20); let out = '';
    for (let i = 0; i < n; i++) {
      const ch = txt[i];
      if (ch === ' ' || ch === '\n' || t * rate > i + 4) { out += ch; continue; }
      out += DECODE_GLYPHS[Math.floor(textHash(i * 31.7 + tick * 7.3) * DECODE_GLYPHS.length)];
    }
    return out;
  }
  return txt;
}
/** Draws `shown` into a 1280×720 canvas: fill → red, outline → green. Same layout rules as the native build. */
function drawTextCanvas(cv, shown, fontKey, outline, tracking) {
  const x = cv.getContext('2d'); const W = cv.width, H = cv.height;
  x.globalCompositeOperation = 'source-over'; x.fillStyle = '#000'; x.fillRect(0, 0, W, H);
  const f = textFont(fontKey); const fam = f[2];
  const lines = String(shown).split('\n');
  const font = s => (f[0] === 'system' ? '700 ' : '') + s + 'px ' + fam + ',system-ui,sans-serif';
  let fs = 150; x.font = font(fs);
  const lineW = (l, s) => { let w = 0; for (const ch of l) w += x.measureText(ch).width; return w + tracking * s * Math.max(0, [...l].length - 1); };
  const widest = Math.max(1, ...lines.map(l => lineW(l, fs)));
  fs = Math.floor(fs * Math.min(1, 1180 / widest, 660 / (lines.length * fs * 1.18)));
  x.font = font(fs); x.textBaseline = 'middle';
  const fillA = 1 - (outline > .5 ? Math.min(1, (outline - .5) / .5) : 0);
  const lw = Math.max(1.5, outline * fs * .07);
  for (const pass of ['fill', 'stroke']) {
    if (pass === 'stroke') { if (outline <= .001) break; x.globalCompositeOperation = 'lighter'; x.strokeStyle = '#00ff00'; x.lineWidth = lw; x.lineJoin = 'round'; }
    else x.fillStyle = `rgb(${Math.round(255 * fillA)},0,0)`;
    lines.forEach((l, i) => {
      let cx = W / 2 - lineW(l, fs) / 2; const cy = H / 2 + (i - (lines.length - 1) / 2) * fs * 1.18;
      for (const ch of l) { if (pass === 'fill') x.fillText(ch, cx, cy); else x.strokeText(ch, cx, cy); cx += x.measureText(ch).width + tracking * fs; }
    });
  }
  x.globalCompositeOperation = 'source-over';
}
function textMedia(clip) {
  let m = media.get(clip.id);
  if (!m) { const c = document.createElement('canvas'); c.width = 1280; c.height = 720; m = { kind: 'text', canvas: c, tex: mediaTex(), w: 1280, h: 720, key: null }; media.set(clip.id, m); }
  const shown = textShown(clip), ol = effVal(clip, ['Outline', 0, 1, 0]), tr = effVal(clip, ['Tracking', -.1, .5, .02]);
  const fk = clip.font || 'chakra';
  const key = shown + '|' + fk + '|' + ol.toFixed(2) + '|' + tr.toFixed(3);
  if (m.key !== key) {
    const fam = textFont(fk)[2];
    if (document.fonts && fk !== 'system' && !document.fonts.check('100px ' + fam)) document.fonts.load('100px ' + fam).then(() => { m.key = null; }).catch(() => { });
    drawTextCanvas(m.canvas, shown, fk, ol, tr); upload(m.tex, m.canvas); m.key = key;
  }
  return m;
}
function renderText(clip, dst) {
  const m = textMedia(clip);
  const defs = textParamDefs(); const v = defs.map(d => effVal(clip, d));
  const p = new Float32Array(8); for (let i = 0; i < 7; i++) p[i] = v[i]; p[7] = (m.w / m.h) / (dst.w / dst.h);
  draw(P.text, dst, { uP: p, uMode: Math.max(0, TEXT_ANIM_KEYS.indexOf(clip.anim || 'static')), uT: clip.t }, { 0: m.tex });
}
function applyTextPreset(c, pr) { c.text = pr.text; c.font = pr.font; c.anim = pr.anim; c.name = pr.name; c.params = Object.fromEntries(textParamDefs().map(d => [d[0], d[3]])); Object.assign(c.params, pr.params); return c; }
/** Inspector controls for a text clip: text, font, animation. */
function textInspector(b, clip) {
  const ta = el('textarea', 'tin txtarea'); ta.value = clip.text ?? ''; ta.rows = 3; ta.setAttribute('aria-label', 'Text (one line per lyric line)');
  ta.oninput = () => { clip.text = ta.value; dirty(); }; b.appendChild(ta);
  b.appendChild(el('div', 'libh', 'Font'));
  const fc = el('div', 'chips fontchips');
  TEXT_FONTS.forEach(([k, n, fam]) => { const c = el('button', 'chip' + ((clip.font || 'chakra') === k ? ' on' : ''), n); c.style.fontFamily = fam + ',system-ui'; c.onclick = () => { clip.font = k; dirty(); renderInspector(); }; fc.appendChild(c); });
  if (typeof userFontChips === 'function') userFontChips(fc, clip);
  b.appendChild(fc);
  if (typeof userFontNote === 'function') userFontNote(b);
  b.appendChild(el('div', 'libh', 'Animation'));
  const ac = el('div', 'chips');
  textAnims().forEach(([k, n]) => { const c = el('button', 'chip' + ((clip.anim || 'static') === k ? ' on' : ''), n); c.onclick = () => { clip.anim = k; clip.t = 0; dirty(); renderInspector(); }; ac.appendChild(c); });
  b.appendChild(ac);
  const hint = { lyrics: 'One line per row; Amount sets beats per line (1, 2, 4, 8, 16).', type: 'Speed sets typing rate; restarts when triggered.', decode: 'Characters scramble then lock in; Speed sets the rate.', glitch: 'Amount sets how much it breaks up.', tilt: 'Amount sets the tilt; Speed the swing.', marquee: 'Speed sets the scroll.' }[clip.anim];
  if (hint) b.appendChild(el('div', 'empty-note', hint));
}
