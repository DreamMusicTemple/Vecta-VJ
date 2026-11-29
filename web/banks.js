/* ============================================================ BANKS & MEDIA LIBRARY
   Files you import (WAV, MP3, FLAC, AIFF, M4A · MOV, MP4, M4V · JPEG, PNG, HEIC · GIF · .fs/.isf/.glsl/.frag shaders)
   are sorted into categories and kept on this device. Banks group them with saved clips, shaders and code scripts
   (modifiers): VJ Artist banks (the built-in DMT Cymatics bank and artist packs you import) and your own user banks.
   Every bank can be renamed, re-categorised, exported as a .vjbank file and imported on another device — the same
   file opens in the iPad app (native/Shared/Store/Banks.swift).
   Media clips remember their file (clip.file), so they come back after a reload instead of showing as missing. */
const BANK_SECTIONS = [['all', 'All'], ['clip', 'Clips'], ['video', 'Video'], ['image', 'Images & GIFs'], ['audio', 'Audio'], ['shader', 'Shaders'], ['script', 'Code scripts']];
const MEDIA_EXT = {
  audio: ['wav', 'mp3', 'flac', 'aif', 'aiff', 'm4a', 'aac', 'caf'], video: ['mov', 'mp4', 'm4v'], image: ['jpg', 'jpeg', 'png', 'heic', 'webp'], gif: ['gif'],
  shader: ['fs', 'isf', 'glsl', 'frag'], svg: ['svg'],
};
const BANK_ACCEPT = Object.values(MEDIA_EXT).flat().map(e => '.' + e).join(',') + ',.vjbank,audio/*,video/*,image/*';
function fileExt(name) { const m = /\.([^.]+)$/.exec(name || ''); return m ? m[1].toLowerCase() : ''; }
/** Category of an imported file: 'audio' | 'video' | 'image' | 'gif' | 'svg' | 'shader' | 'bank' | null. */
function classifyFile(name, mime) {
  const e = fileExt(name);
  if (e === 'vjbank') return 'bank';
  for (const k in MEDIA_EXT) if (MEDIA_EXT[k].includes(e)) return k;
  if (mime) { if (mime === 'image/svg+xml') return 'svg'; if (mime === 'image/gif') return 'gif'; if (mime.startsWith('audio')) return 'audio'; if (mime.startsWith('video')) return 'video'; if (mime.startsWith('image')) return 'image'; }
  return null;
}
const itemSection = it => it.type === 'gif' || it.type === 'svg' ? 'image' : it.type;

/* ---------- storage: IndexedDB (files can be large); falls back to memory if unavailable */
const BANKS = { db: null, list: [], mem: new Map(), ready: null, view: null, filter: 'all' };
function idb() {
  if (BANKS.ready) return BANKS.ready;
  BANKS.ready = new Promise(res => {
    try {
      const r = indexedDB.open('vectavj', 1);
      r.onupgradeneeded = () => { const d = r.result; if (!d.objectStoreNames.contains('files')) d.createObjectStore('files'); if (!d.objectStoreNames.contains('banks')) d.createObjectStore('banks', { keyPath: 'id' }); };
      r.onsuccess = () => { BANKS.db = r.result; res(BANKS.db); };
      r.onerror = () => res(null);
    } catch (e) { res(null); }
  });
  return BANKS.ready;
}
function idbReq(store, mode, fn) {
  return idb().then(d => new Promise(res => {
    if (!d) return res(fn(null));
    try { const tx = d.transaction(store, mode); const st = tx.objectStore(store); const r = fn(st); if (r && 'onsuccess' in r) { r.onsuccess = () => res(r.result); r.onerror = () => res(null); } else tx.oncomplete = () => res(r); } catch (e) { res(null); }
  }));
}
function fileKey(name) { return uid() + '-' + String(name || 'file').replace(/[^\w.-]+/g, '_').slice(-60); }
async function filePut(key, blob, name) { BANKS.mem.set(key, { blob, name }); await idbReq('files', 'readwrite', st => st && st.put({ blob, name, type: blob.type }, key)); return key; }
async function fileGet(key) { if (BANKS.mem.has(key)) return BANKS.mem.get(key); const r = await idbReq('files', 'readonly', st => st && st.get(key)); if (r) BANKS.mem.set(key, r); return r || null; }
async function fileDelete(key) { BANKS.mem.delete(key); await idbReq('files', 'readwrite', st => st && st.delete(key)); }
async function banksLoad() { const r = await idbReq('banks', 'readonly', st => st && st.getAll()); BANKS.list = (r || []).sort((a, b) => (a.created || 0) - (b.created || 0)); return BANKS.list; }
function bankSave(b) { b.updated = Date.now(); return idbReq('banks', 'readwrite', st => st && st.put(JSON.parse(JSON.stringify(b)))); }
function bankDeleteStore(id) { return idbReq('banks', 'readwrite', st => st && st.delete(id)); }

/* ---------- banks */
function newBank(name, category = 'user') { const b = { id: 'b' + uid(), name: name || 'My bank', category, artist: '', items: [], created: Date.now() }; BANKS.list.push(b); bankSave(b); return b; }
function userBanks() { return BANKS.list.filter(b => b.category !== 'artist'); }
function defaultBank() { return BANKS.list.find(b => b.id === BANKS.view && !b.readonly) || userBanks()[0] || newBank('My media'); }
/** Built-in, read-only VJ Artist bank: DMT Cymatics presets, ISF examples and Code Lab templates. */
function factoryBank() {
  return {
    id: 'factory-dmt', name: 'DMT Cymatics', category: 'artist', artist: 'DMT Cymatics', readonly: true,
    items: [
      ...PRESETS.map((p, i) => ({ id: 'fp' + i, type: 'clip', name: p.name, preset: i })),
      ...ISF_EXAMPLES.map(x => ({ id: 'fx-' + x.id, type: 'shader', name: x.name, entry: { name: x.name, src: x.src } })),
      ...CODE_TEMPLATES.filter(t => !t.key.startsWith('blank')).map(t => ({ id: 'ft-' + t.key, type: 'shader', name: t.name, entry: { name: t.name, src: t.src, lang: 'shadertoy', kind: t.kind } })),
      ...MODIFIER_KINDS.map(([k, n]) => ({ id: 'fm-' + k, type: 'script', name: n, modifier: Object.assign({ name: n, kind: k }, modifierDefaults(k)) })),
    ],
  };
}
function allBanks() { return [factoryBank(), ...BANKS.list]; }
function bankById(id) { return allBanks().find(b => b.id === id); }
function addItem(bank, item) { if (bank.readonly) return toast('That bank is read-only — save to one of your banks'); item.id = item.id || 'i' + uid(); bank.items.push(item); bankSave(bank); if (libSection === 'banks') renderLib(); return item; }

/* ---------- import files into a bank */
async function importIntoBank(files, bank) {
  bank = bank || defaultBank(); let n = 0, skipped = 0;
  for (const f of files) {
    const kind = classifyFile(f.name, f.type);
    if (kind === 'bank') { await importBankFile(f); continue; }
    if (!kind) { skipped++; continue; }
    const name = f.name.replace(/\.[^.]+$/, '').slice(0, 40);
    if (kind === 'shader') { const src = await f.text(); const st = !/^\s*\/\*\s*\{/.test(src); addItem(bank, { type: 'shader', name, entry: st ? { name, src, lang: 'shadertoy', kind: /\biChannel0\b/.test(src) ? 'filter' : 'generator' } : { name, src } }); n++; continue; }
    if (kind === 'svg') { const text = await f.text(); if (!svgParse(text)) { skipped++; continue; } addItem(bank, { type: 'svg', name, svg: text }); n++; continue; }
    const key = await filePut(fileKey(f.name), f, f.name);
    addItem(bank, { type: kind, name, file: key, mime: f.type || '', size: f.size }); n++;
  }
  toast(`${n} item${n === 1 ? '' : 's'} added to “${bank.name}”${skipped ? ` · ${skipped} unsupported file${skipped === 1 ? '' : 's'} skipped` : ''}`);
  BANKS.view = bank.id; if (libSection === 'banks') renderLib();
}

/* ---------- media clips backed by stored files */
async function attachStored(clip) {
  if (!clip.file) return false;
  const r = await fileGet(clip.file); if (!r) { clip.missing = true; return false; }
  const f = r.blob instanceof File ? r.blob : new File([r.blob], r.name || clip.file, { type: r.blob.type || r.type || '' });
  const keepName = clip.name; attachFile(clip, f); if (keepName) clip.name = keepName;
  gridDirty = true; return true;
}
/** Imported once via the file picker: keep the file so the clip survives a reload. */
async function storeClipFile(clip, f) { clip.file = await filePut(fileKey(f.name), f, f.name); dirty(); }
async function restoreStoredMedia() { for (const L of S.layers) for (const c of L.clips) if (c && c.kind === 'media' && c.file) await attachStored(c); renderInspector(); }

/** Animated GIFs: decoded with ImageDecoder where the browser has it (Chrome, Edge, Safari 17.4+); otherwise the first frame. */
async function decodeGif(m, blob) {
  if (!('ImageDecoder' in window)) return;
  try {
    const dec = new ImageDecoder({ data: await blob.arrayBuffer(), type: 'image/gif' }); await dec.tracks.ready;
    const n = dec.tracks.selectedTrack.frameCount, frames = []; let total = 0;
    for (let i = 0; i < Math.min(n, 400); i++) { const r = await dec.decode({ frameIndex: i }); const bmp = await createImageBitmap(r.image); const d = (r.image.duration || 100000) / 1e6; r.image.close(); frames.push({ bmp, t: total, d }); total += d; }
    if (frames.length > 1) { m.frames = frames; m.total = total; m.kind = 'gif'; m.cur = -1; m.w = frames[0].bmp.width; m.h = frames[0].bmp.height; }
  } catch (e) { }
}
function gifUpload(m, t) {
  const tt = ((t % m.total) + m.total) % m.total; let i = m.frames.findIndex(f => tt >= f.t && tt < f.t + f.d); if (i < 0) i = 0;
  if (i !== m.cur) { upload(m.tex, m.frames[i].bmp); m.cur = i; }
}

/* ---------- using items */
async function useBankItem(it, bank, useAudio) {
  if (it.type === 'clip') {
    if (it.preset != null) return loadIntoSel(presetClip(PRESETS[it.preset]));
    const c = JSON.parse(JSON.stringify(it.clip)); c.id = uid(); (c.fx || []).forEach(f => f.id = uid()); c.t = 0;
    loadIntoSel(c); if (c.kind === 'media') await attachStored(c); return;
  }
  if (it.type === 'video' && useAudio) { const r = await fileGet(it.file); if (!r) return toast('That file is no longer on this device'); return loadTrack(new File([r.blob], r.name || it.name, { type: r.blob.type || it.mime || '' })); }
  if (it.type === 'video' || it.type === 'image' || it.type === 'gif') { const c = newClip('media', { name: it.name }); c.file = it.file; c.name = it.name; loadIntoSel(c); if (!await attachStored(c)) toast('That file is no longer on this device'); return; }
  if (it.type === 'audio') {
    const r = await fileGet(it.file); if (!r) return toast('That file is no longer on this device');
    actionSheet(it.name, 'Audio file', [
      ['Load as the track (timeline, tempo detection, scene sync)', () => loadTrack(new File([r.blob], r.name || it.name, { type: r.blob.type }))],
      ['Use as the live audio input (loops)', () => setAudioSource('file', new File([r.blob], r.name || it.name, { type: r.blob.type }))],
    ]); return;
  }
  if (it.type === 'svg') { loadIntoSel(newSVGClip(it.svg, it.name)); return; }
  if (it.type === 'shader') { const id = 'isf-' + uid(); const err = addShaderToSet(Object.assign({ id }, it.entry, { name: it.name })); if (err) openCodeLab(id); else useShader(id); return; }
  if (it.type === 'script') { const md = Object.assign(JSON.parse(JSON.stringify(it.modifier)), { id: 'm' + uid(), name: it.name }); (S.modifiers = S.modifiers || []).push(md); dirty(); openModifierEditor(md.id); toast(`${it.name} added — pick it from any parameter's ~ button`); }
}
function saveClipToBank(clip) { pickBank('Save “' + clip.name + '” to…', b => addItem(b, { type: 'clip', name: clip.name, clip: JSON.parse(serializeClip(clip)) }) && toast('Saved to ' + b.name)); }
function serializeClip(c) { return JSON.stringify(c, (k, v) => k === 't' || k === 'missing' ? undefined : v); }
function pickBank(title, onPick) {
  actionSheet(title, null, [
    ...userBanks().map(b => [b.name, () => onPick(b)]),
    ['+ New bank…', () => { const n = prompt('Bank name', 'My bank'); if (n != null) onPick(newBank(n.trim() || 'My bank')); }],
  ]);
}
function itemMenu(it, bank) {
  const ro = bank.readonly;
  actionSheet(it.name, `${bank.name} · ${BANK_SECTIONS.find(s => s[0] === itemSection(it))?.[1] || it.type}`, [
    ['Use', () => useBankItem(it, bank)],
    it.type === 'video' && ['Use its audio as the track', () => useBankItem(it, bank, true)],
    !ro && ['Rename…', () => { const n = prompt('Name', it.name); if (n != null && n.trim()) { it.name = n.trim().slice(0, 60); bankSave(bank); renderLib(); } }],
    ['Copy to bank…', () => pickBank('Copy “' + it.name + '” to…', b => { if (b.id !== bank.id) addItem(b, Object.assign(JSON.parse(JSON.stringify(it)), { id: null })); })],
    !ro && ['Move to bank…', () => pickBank('Move “' + it.name + '” to…', b => { if (b.id === bank.id) return; addItem(b, Object.assign(JSON.parse(JSON.stringify(it)), { id: null })); bank.items = bank.items.filter(x => x !== it); bankSave(bank); renderLib(); })],
    !ro && ['Delete from bank', () => { if (!confirm(`Delete “${it.name}” from ${bank.name}?`)) return; bank.items = bank.items.filter(x => x !== it); bankSave(bank); if (it.file && !BANKS.list.some(b => b.items.some(x => x.file === it.file))) fileDelete(it.file); renderLib(); }, true],
  ]);
}
function bankMenu(bank) {
  const ro = bank.readonly;
  actionSheet(bank.name, bank.category === 'artist' ? 'VJ Artist bank' + (bank.artist ? ' · ' + bank.artist : '') : 'User bank', [
    !ro && ['Rename…', () => { const n = prompt('Bank name', bank.name); if (n != null && n.trim()) { bank.name = n.trim().slice(0, 40); bankSave(bank); renderLib(); } }],
    !ro && [bank.category === 'artist' ? 'Make it a user bank' : 'Make it a VJ Artist bank…', () => { if (bank.category === 'artist') bank.category = 'user'; else { const a = prompt('Artist name', bank.artist || ''); if (a == null) return; bank.category = 'artist'; bank.artist = a.trim(); } bankSave(bank); renderLib(); }],
    ['Export bank (.vjbank)…', () => exportBank(bank)],
    ro && ['Copy into a new user bank', () => { const b = newBank(bank.name + ' (copy)'); bank.items.forEach(it => b.items.push(Object.assign(JSON.parse(JSON.stringify(it)), { id: 'i' + uid() }))); bankSave(b); BANKS.view = b.id; renderLib(); }],
    !ro && ['Delete bank', async () => { if (!confirm(`Delete the bank “${bank.name}” and its ${bank.items.length} items?`)) return; BANKS.list = BANKS.list.filter(b => b !== bank); await bankDeleteStore(bank.id); for (const it of bank.items) if (it.file && !BANKS.list.some(b => b.items.some(x => x.file === it.file))) await fileDelete(it.file); BANKS.view = null; renderLib(); }, true],
  ]);
}

/* ---------- .vjbank = ZIP (bank.json + files/…) */
function zipBinary(entries) {
  const enc = new TextEncoder(), crcT = makeZip.t || (makeZip.t = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; }));
  const crc = b => { let c = 0xFFFFFFFF; for (let i = 0; i < b.length; i++) c = crcT[(c ^ b[i]) & 255] ^ (c >>> 8); return (c ^ 0xFFFFFFFF) >>> 0; };
  const parts = [], central = []; let off = 0;
  for (const [name, data] of entries) {
    const nb = enc.encode(name), c = crc(data);
    const lh = new DataView(new ArrayBuffer(30)); lh.setUint32(0, 0x04034b50, true); lh.setUint16(4, 20, true); lh.setUint32(14, c, true); lh.setUint32(18, data.length, true); lh.setUint32(22, data.length, true); lh.setUint16(26, nb.length, true);
    parts.push(new Uint8Array(lh.buffer), nb, data);
    const ch = new DataView(new ArrayBuffer(46)); ch.setUint32(0, 0x02014b50, true); ch.setUint16(4, 20, true); ch.setUint16(6, 20, true); ch.setUint32(16, c, true); ch.setUint32(20, data.length, true); ch.setUint32(24, data.length, true); ch.setUint16(28, nb.length, true); ch.setUint32(42, off, true);
    central.push(new Uint8Array(ch.buffer), nb); off += 30 + nb.length + data.length;
  }
  const cs = central.reduce((a, b) => a + b.length, 0), end = new DataView(new ArrayBuffer(22));
  end.setUint32(0, 0x06054b50, true); end.setUint16(8, entries.length, true); end.setUint16(10, entries.length, true); end.setUint32(12, cs, true); end.setUint32(16, off, true);
  return new Blob([...parts, ...central, new Uint8Array(end.buffer)], { type: 'application/zip' });
}
/** Reads a ZIP (stored or deflated entries). Returns Map name → Uint8Array. */
async function unzip(buf) {
  const u = new Uint8Array(buf), dv = new DataView(buf), out = new Map();
  let e = u.length - 22; while (e >= 0 && dv.getUint32(e, true) !== 0x06054b50) e--; if (e < 0) throw new Error('Not a .vjbank / zip file');
  const n = dv.getUint16(e + 10, true); let p = dv.getUint32(e + 16, true); const dec = new TextDecoder();
  for (let i = 0; i < n; i++) {
    const method = dv.getUint16(p + 10, true), csize = dv.getUint32(p + 20, true), nl = dv.getUint16(p + 28, true), xl = dv.getUint16(p + 30, true), cl = dv.getUint16(p + 32, true), lo = dv.getUint32(p + 42, true);
    const name = dec.decode(u.subarray(p + 46, p + 46 + nl)); p += 46 + nl + xl + cl;
    const ds = lo + 30 + dv.getUint16(lo + 26, true) + dv.getUint16(lo + 28, true), raw = u.subarray(ds, ds + csize);
    if (name.endsWith('/')) continue;
    if (method === 0) out.set(name, raw.slice());
    else if (method === 8) out.set(name, new Uint8Array(await new Response(new Blob([raw]).stream().pipeThrough(new DecompressionStream('deflate-raw'))).arrayBuffer()));
  }
  return out;
}
async function exportBank(bank) {
  const b = JSON.parse(JSON.stringify(bank)); delete b.readonly; b.format = 'vectavj-bank'; b.version = 1;
  const entries = [];
  for (const it of b.items) if (it.file) { const r = await fileGet(it.file); if (r) { entries.push(['files/' + it.file, new Uint8Array(await r.blob.arrayBuffer())]); } }
  entries.unshift(['bank.json', new TextEncoder().encode(JSON.stringify(b, null, 1))]);
  downloadBlob(zipBinary(entries), (bank.name || 'bank').replace(/[^\w-]+/g, '_') + '.vjbank');
  toast(`Exported “${bank.name}”`);
}
async function importBankFile(f) {
  try {
    const files = await unzip(await f.arrayBuffer()); const j = files.get('bank.json'); if (!j) throw new Error('bank.json missing');
    const b = JSON.parse(new TextDecoder().decode(j));
    const nb = { id: BANKS.list.some(x => x.id === b.id) ? 'b' + uid() : (b.id || 'b' + uid()), name: b.name || f.name.replace(/\.[^.]+$/, ''), category: b.category === 'artist' ? 'artist' : 'user', artist: b.artist || '', items: [], created: Date.now() };
    for (const it of b.items || []) {
      if (it.file) { const data = files.get('files/' + it.file); if (!data) continue; const key = (await fileGet(it.file)) ? fileKey(it.file) : it.file; await filePut(key, new Blob([data], { type: it.mime || '' }), it.file); it.file = key; }
      it.id = 'i' + uid(); nb.items.push(it);
    }
    BANKS.list.push(nb); await bankSave(nb); BANKS.view = nb.id;
    toast(`Imported ${nb.category === 'artist' ? 'VJ Artist bank' : 'bank'} “${nb.name}” (${nb.items.length} items)`); if (libSection === 'banks') renderLib();
  } catch (e) { toast('Could not import: ' + e.message); }
}

/* ---------- library panel: Banks */
function renderBanksLib(lib) {
  const head = (t) => lib.appendChild(el('div', 'libh', t));
  const btn = (t, fn, cls) => { const b = el('button', 'litem' + (cls ? ' ' + cls : ''), t); b.onclick = fn; lib.appendChild(b); return b; };
  const bank = BANKS.view && bankById(BANKS.view);
  if (!bank) {
    lib.appendChild(el('div', 'libtarget', `Into: ${S.layers[S.sel.l]?.name || '-'} · Scene ${S.sel.c + 1}`));
    btn('+ New bank…', () => { const n = prompt('Bank name', 'My bank'); if (n != null) { const b = newBank(n.trim() || 'My bank'); BANKS.view = b.id; renderLib(); } });
    btn('Import files or a .vjbank…', () => $('#bankIn').click());
    const row = b => { const r = btn('', () => { BANKS.view = b.id; BANKS.filter = 'all'; renderLib(); }); r.innerHTML = '<span style="flex:1;overflow:hidden;text-overflow:ellipsis;white-space:nowrap"></span><small></small>'; r.children[0].textContent = b.name; r.children[1].textContent = b.items.length + ' items'; r.oncontextmenu = e => { e.preventDefault(); bankMenu(b); }; const m = el('button', 'cbtn', '⋯'); m.setAttribute('aria-label', 'Bank options'); m.onclick = e => { e.stopPropagation(); bankMenu(b); }; r.appendChild(m); };
    head('VJ Artist banks'); allBanks().filter(b => b.category === 'artist').forEach(row);
    head('User banks'); const ub = userBanks(); if (!ub.length) lib.appendChild(el('div', 'empty-note', 'No banks yet. Import video, images, GIFs, audio or shaders, or save clips from the grid (hold a clip → Save to a bank).')); ub.forEach(row);
    lib.appendChild(el('div', 'empty-note', 'Supported files — audio: WAV, MP3, FLAC, AIFF, M4A · video: MOV, MP4, M4V · images: JPEG, PNG, HEIC, GIF (animated) · shaders: .fs .isf .glsl .frag · banks: .vjbank'));
    return;
  }
  btn('‹ All banks', () => { BANKS.view = null; renderLib(); });
  const t = el('div', 'libtarget'); t.textContent = `${bank.name} · ${bank.category === 'artist' ? 'VJ Artist' + (bank.artist ? ' · ' + bank.artist : '') : 'User bank'}${bank.readonly ? ' · read-only' : ''}`; lib.appendChild(t);
  const ch = el('div', 'chips'); BANK_SECTIONS.forEach(([k, n]) => { const c = bank.items.filter(it => k === 'all' || itemSection(it) === k).length; if (k !== 'all' && !c) return; const b = el('button', 'chip' + (BANKS.filter === k ? ' on' : ''), `${n} ${c}`); b.onclick = () => { BANKS.filter = k; renderLib(); }; ch.appendChild(b); }); lib.appendChild(ch);
  if (!bank.readonly) {
    btn('+ Import files into this bank…', () => { BANKS.view = bank.id; $('#bankIn').click(); });
    btn('+ Add selected clip', () => { const c = selClip(); if (!c) return toast('Select a clip first'); addItem(bank, { type: 'clip', name: c.name, clip: JSON.parse(serializeClip(c)) }); });
    btn('+ Add shaders / modifiers from this set…', () => actionSheet('Add to ' + bank.name, null, [
      ...Object.keys(S.shaders).map(id => ['Shader: ' + S.shaders[id].name, () => addItem(bank, { type: 'shader', name: S.shaders[id].name, entry: shaderEntry(S.shaders[id]) })]),
      ...(S.modifiers || []).map(md => ['Modifier: ' + md.name, () => addItem(bank, { type: 'script', name: md.name, modifier: JSON.parse(JSON.stringify(md)) })]),
    ]));
  }
  btn('Bank options…', () => bankMenu(bank));
  const items = bank.items.filter(it => BANKS.filter === 'all' || itemSection(it) === BANKS.filter);
  BANK_SECTIONS.slice(1).forEach(([k, n]) => {
    const list = items.filter(it => itemSection(it) === k); if (!list.length) return; head(n);
    list.forEach(it => { const r = btn('', () => useBankItem(it, bank)); r.innerHTML = '<span style="flex:1;overflow:hidden;text-overflow:ellipsis;white-space:nowrap"></span><small></small>'; r.children[0].textContent = it.name; r.children[1].textContent = it.type === 'gif' ? 'GIF' : it.type === 'svg' ? 'SVG' : it.type === 'script' ? 'modifier' : it.type === 'shader' ? (it.entry?.lang === 'shadertoy' ? 'GLSL' : 'ISF') : (fileExt(it.name + '.' + (it.mime || '').split('/')[1]) || it.type);
      if (it.file && it.mime) r.children[1].textContent = (it.mime.split('/')[1] || it.type).toUpperCase().replace('QUICKTIME', 'MOV').replace('MPEG', 'MP3').replace('X-WAV', 'WAV').replace('WAVE', 'WAV');
      r.oncontextmenu = e => { e.preventDefault(); itemMenu(it, bank); };
      const m = el('button', 'cbtn', '⋯'); m.setAttribute('aria-label', 'Item options'); m.onclick = e => { e.stopPropagation(); itemMenu(it, bank); }; r.appendChild(m); });
  });
  if (!items.length) lib.appendChild(el('div', 'empty-note', 'Nothing here yet.'));
}
function wireBanks() {
  const inp = document.createElement('input'); inp.type = 'file'; inp.id = 'bankIn'; inp.multiple = true; inp.accept = BANK_ACCEPT; inp.hidden = true; document.body.appendChild(inp);
  inp.onchange = e => { const fs = [...e.target.files]; e.target.value = ''; if (fs.length) importIntoBank(fs, BANKS.view && bankById(BANKS.view) && !bankById(BANKS.view).readonly ? bankById(BANKS.view) : null); };
  banksLoad().then(() => { restoreStoredMedia(); if (libSection === 'banks') renderLib(); });
}
