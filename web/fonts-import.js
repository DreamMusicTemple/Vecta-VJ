/* ============================================================ IMPORTED FONTS — your own fonts for text clips
   TTF, OTF, WOFF or WOFF2, up to 5 MB each and 24 per set. They are stored inside the set (S.fonts = [{ key, name,
   fmt, data: base64 }]) so an exported set opens with its fonts anywhere, including the iPad app (same JSON). The
   browser's own autosave keeps the font bytes in IndexedDB instead of localStorage (which is small). Each font is
   registered as a FontFace named "VJU <key>" and listed after the built-in fonts in the text clip's font picker. */
const UFONT = { reg: new Map(), busy: false, sig: '' };   // key → 'loading' | 'ok' | 'bad'
const UFONT_MAX = 24, UFONT_BYTES = 5000000, UFONT_TYPES = ['ttf', 'otf', 'woff', 'woff2'];

function userFonts() { if (!Array.isArray(S.fonts)) S.fonts = []; return S.fonts; }
function userFontList() { return (Array.isArray(S.fonts) ? S.fonts : []).map(f => [f.key, f.name, '"VJU ' + f.key + '"']); }
function ufontKey(bytes) { let h = 0x811c9dc5; for (let i = 0; i < bytes.length; i++) { h ^= bytes[i]; h = Math.imul(h, 0x01000193) >>> 0; } return 'u' + h.toString(16).padStart(8, '0'); }
function ufontB64(bytes) { let s = ''; for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000)); return btoa(s); }
function ufontBytes(b64) { const s = atob(b64); const u = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) u[i] = s.charCodeAt(i); return u; }
function ufontInvalidate() { if (typeof media !== 'undefined') media.forEach(m => { if (m && m.kind === 'text') m.key = null; }); }
async function ufontRegister(f) {
  if (UFONT.reg.has(f.key)) return UFONT.reg.get(f.key) === 'ok';
  UFONT.reg.set(f.key, 'loading');
  try { const ff = new FontFace('VJU ' + f.key, ufontBytes(f.data)); await ff.load(); document.fonts.add(ff); UFONT.reg.set(f.key, 'ok'); ufontInvalidate(); return true; }
  catch (e) { UFONT.reg.set(f.key, 'bad'); return false; }
}
/** The set's fonts → registered faces, bytes restored from (or saved to) IndexedDB. Runs once a second; cheap when nothing changed. */
async function fontsSync() {
  const list = userFonts(), sig = list.map(f => f.key + (f.data ? '+' : '-')).join(',');
  if (UFONT.busy || sig === UFONT.sig) return;
  UFONT.busy = true;
  try {
    for (const f of list) {
      if (!f.data) { const r = await fileGet('font:' + f.key); if (r && r.blob) f.data = ufontB64(new Uint8Array(await r.blob.arrayBuffer())); }
      else if (!(await fileGet('font:' + f.key))) await filePut('font:' + f.key, new Blob([ufontBytes(f.data)]), f.name);
      if (f.data) await ufontRegister(f);
    }
    UFONT.sig = list.map(f => f.key + (f.data ? '+' : '-')).join(',');
    if (S.tab === 'clip' && typeof renderInspector === 'function') { const c = selClip && selClip(); if (c && c.kind === 'text') renderInspector(); }
  } finally { UFONT.busy = false; }
}
setInterval(() => { try { fontsSync(); } catch (e) { } }, 1000);

/** The set without font bytes, for the browser's autosave (the bytes live in IndexedDB). */
function serializeForStorage() {
  const f = S.fonts, ds = S.drumSamples, strip = a => a.map(x => ({ key: x.key, name: x.name, fmt: x.fmt }));
  const hasF = Array.isArray(f) && f.length, hasD = Array.isArray(ds) && ds.length;
  if (!hasF && !hasD) return serialize();
  if (hasF) S.fonts = strip(f); if (hasD) S.drumSamples = strip(ds);   // imported fonts and drum samples: bytes in IndexedDB
  try { return serialize(); } finally { if (hasF) S.fonts = f; if (hasD) S.drumSamples = ds; }
}

async function importFontFile(file, clip) {
  const ext = (file.name.split('.').pop() || '').toLowerCase();
  if (!UFONT_TYPES.includes(ext)) { toast('Choose a TTF, OTF, WOFF or WOFF2 font file'); return; }
  if (file.size > UFONT_BYTES) { toast('That font is larger than 5 MB'); return; }
  const list = userFonts(); if (list.length >= UFONT_MAX) { toast(`A set holds up to ${UFONT_MAX} imported fonts: remove one first`); return; }
  const bytes = new Uint8Array(await file.arrayBuffer()), key = ufontKey(bytes);
  const dup = list.find(f => f.key === key); if (dup) { toast(dup.name + ' is already in this set'); return; }
  const name = file.name.replace(/\.[^.]+$/, '').replace(/[_-]+/g, ' ').trim().slice(0, 40) || 'Font';
  const f = { key, name, fmt: ext, data: ufontB64(bytes) };
  if (!(await ufontRegister(f))) { UFONT.reg.delete(key); toast("That file isn't a font this browser can use (TTF, OTF, WOFF or WOFF2)"); return; }
  list.push(f); await filePut('font:' + key, new Blob([bytes], { type: 'font/' + ext }), name);
  if (clip && clip.kind === 'text') clip.font = key;
  dirty(); renderInspector(); toast('Font imported — it is saved inside the set');
}
function pickFontFile(clip) {
  const inp = document.createElement('input'); inp.type = 'file'; inp.accept = '.ttf,.otf,.woff,.woff2,font/ttf,font/otf,font/woff,font/woff2';
  inp.onchange = () => { const f = inp.files && inp.files[0]; if (f) importFontFile(f, clip); };
  inp.click();
}
function removeFont(key) {
  const f = userFonts().find(x => x.key === key); if (!f || !confirm(`Remove ${f.name} from this set? Text clips using it go back to the default font.`)) return;
  S.fonts = userFonts().filter(x => x.key !== key);
  S.layers.forEach(L => L.clips.forEach(c => { if (c && c.font === key) delete c.font; }));
  dirty(); renderInspector();
}
/** Text clip inspector: imported fonts after the built-in ones, then Import font…; × on a chip removes that font. */
function userFontChips(fc, clip) {
  userFonts().forEach(f => {
    const c = el('button', 'chip ufont' + (clip.font === f.key ? ' on' : '')); c.style.fontFamily = '"VJU ' + f.key + '",system-ui';
    c.appendChild(el('span', null, f.name)); const x = el('i', 'ufx', '×'); x.title = 'Remove from the set'; c.appendChild(x);
    c.onclick = e => { if (e.target === x) { removeFont(f.key); return; } clip.font = f.key; dirty(); renderInspector(); };
    fc.appendChild(c);
  });
  const imp = el('button', 'chip', 'Import font…'); imp.title = 'Add a TTF, OTF, WOFF or WOFF2 font to this set'; imp.onclick = () => pickFontFile(clip); fc.appendChild(imp);
}
function userFontNote(b) {
  if (userFonts().length) b.appendChild(el('div', 'clhelp', 'Imported fonts are saved inside the set; × removes one. Only import fonts you are licensed to use.'));
}
(function ufontCSS() {
  const st = document.createElement('style');
  st.textContent = `.chip.ufont{border-style:dashed}.chip.ufont .ufx{font-style:normal;margin-left:.45rem;opacity:.6;padding:0 .15rem}.chip.ufont .ufx:hover{opacity:1}`;
  document.head.appendChild(st);
})();
