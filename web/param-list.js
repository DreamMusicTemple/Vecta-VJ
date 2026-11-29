/* ============================================================ PARAMETER & MIDI CC LIST (Settings)
   The fixed MIDI implementation, your MIDI Learn mappings (removable) and every Vektur Spectra and Vektur Pulse
   parameter with its range and the MIDI control mapped to it. Searchable; exportable as CSV. Same as the iPad app. */
const MIDI_FIXED = [
  ['Synth notes', "Notes on the synth's MIDI channel (SOUND → MIDI channel, default 1) play Vektur Spectra"],
  ['Pitch bend', 'Synth pitch bend (range set in the synth)'],
  ['CC 1', 'Mod wheel (synth vibrato / mod matrix source)'],
  ['CC 2 · CC 11 · CC 74', 'Breath, expression and CC 74: synth mod-matrix sources'],
  ['CC 64', 'Sustain pedal (synth)'],
  ['CC 120 · CC 123', 'All sound off · all notes off (synth)'],
  ['Drum notes', 'Channel 10 (or the drum MIDI channel): 36 track 1 · 38 track 2 · 42 track 3 · 46 track 4 · 39 track 5 · 45 track 6'],
  ['Ch 1 notes 36–67', 'Scenes 1–32'],
  ['Ch 2–16 notes 36–67', 'Layer 1–15 clips 1–32 · note 35 stops that layer'],
  ['Ch 1 Program Change', 'Scene'],
  ['Ch 1 CC 20–27', 'Layer 1–8 opacity (trigger template)'],
  ['Ch 1 CC 28 · 29 · 30 · 31', 'Crossfader · master · master speed · hue (trigger template)'],
  ['Ch 1 CC 70–85', 'Macros 1–16 (trigger template)'],
  ['Ch 1 CC 102–109 · 110', 'Layer 1–8 speed · saturation (trigger template)'],
  ['Ch 1 CC 111 · 112', 'Scenes play/stop · track play/pause (trigger template)'],
  ['MIDI clock', 'Tempo sync (Settings → Tempo sync) with start / stop'],
];
const PL = { find: '' };
function plRange(q) {
  if (q[9] && q[9].length) return q[9].join(' / ');
  const f = v => Number.isInteger(v) ? String(v) : v.toFixed(2);
  return `${f(q[4])} … ${f(q[5])}` + (q[8] ? ' ' + q[8] : '');
}
function plMapped() { const r = {}; for (const [k, p] of Object.entries(prefs.midiMap)) (r[p] = r[p] || []).push(midiKeyName(k)); return r; }
function plRows() {
  const m = plMapped();
  const row = (prefix, brand, q) => ({ id: prefix + q[0], section: brand + ' · ' + q[2], name: q[1], key: q[0], range: plRange(q), midi: (m[prefix + q[0]] || []).join(', ') });
  return SPECTRA_PARAMS.map(q => row('synth:', SPECTRA_NAME, q)).concat(DRUM_PARAMS.map(q => row('drums:', DRUM_NAME, q)));
}
function openParamList() {
  let m = $('#paramModal');
  if (!m) { m = el('div', 'modal'); m.id = 'paramModal'; m.appendChild(el('div', 'sheet plsheet')); m.onclick = e => { if (e.target === m) m.classList.remove('open'); }; }
  document.body.appendChild(m); m.classList.add('open'); renderParamList();
}
function renderParamList() {
  const sh = $('#paramModal .sheet'); sh.innerHTML = '';
  const h = el('h2'); h.appendChild(el('span', null, 'Parameter & MIDI CC list')); h.appendChild(el('span', 'spacer'));
  const x = el('button', 'cbtn', 'Close'); x.onclick = () => $('#paramModal').classList.remove('open'); h.appendChild(x); sh.appendChild(h);
  const top = el('div', 'row pltop');
  const fi = el('input'); fi.type = 'search'; fi.placeholder = 'Find a parameter or CC'; fi.value = PL.find; fi.setAttribute('aria-label', 'Find a parameter or CC');
  fi.oninput = () => { PL.find = fi.value; paintRows(); };
  top.appendChild(fi);
  const ex = el('button', 'cbtn', 'Export list (CSV)'); ex.onclick = paramListCSV; top.appendChild(ex);
  if (Object.keys(prefs.midiMap).length) { const cl = el('button', 'cbtn', 'Clear all mappings'); cl.onclick = () => { if (!confirm('Remove every MIDI mapping?')) return; prefs.midiMap = {}; savePrefs(); renderParamList(); }; top.appendChild(cl); }
  sh.appendChild(top);
  sh.appendChild(el('h4', null, 'MIDI implementation'));
  const fx = el('div', 'pltable'); MIDI_FIXED.forEach(([a, b]) => { fx.appendChild(el('b', null, a)); fx.appendChild(el('span', null, b)); fx.appendChild(el('i')); }); sh.appendChild(fx);
  sh.appendChild(el('h4', null, 'Your MIDI mappings (MIDI Learn)'));
  const mm = Object.entries(prefs.midiMap).sort((a, b) => a[0] < b[0] ? -1 : 1);
  if (!mm.length) sh.appendChild(el('div', 'about', 'None yet. Turn on MIDI Learn in Settings, tap a control, then move a knob, fader or pad.'));
  else {
    const t = el('div', 'pltable'); mm.forEach(([k, p]) => {
      t.appendChild(el('b', null, midiKeyName(k))); t.appendChild(el('span', null, p));
      const rm = el('button', 'plrm', '×'); rm.title = 'Remove this mapping'; rm.setAttribute('aria-label', 'Remove mapping ' + midiKeyName(k)); rm.onclick = () => { delete prefs.midiMap[k]; savePrefs(); renderParamList(); }; t.appendChild(rm);
    }); sh.appendChild(t);
  }
  const ph = el('h4'); sh.appendChild(ph);
  const pt = el('div', 'pltable plparams'); sh.appendChild(pt);
  function paintRows() {
    const q = PL.find.trim().toLowerCase(), rows = plRows().filter(r => !q || (r.section + ' ' + r.name + ' ' + r.key + ' ' + r.midi).toLowerCase().includes(q));
    ph.textContent = `Parameters (${rows.length})`; pt.innerHTML = '';
    rows.forEach(r => { pt.appendChild(el('b', null, r.name)); pt.appendChild(el('span', null, `${r.section} · ${r.range}`)); pt.appendChild(el('i', 'plcc', r.midi)); });
  }
  paintRows();
}
function paramListCSV() {
  const q = s => '"' + String(s).replace(/"/g, '""') + '"';
  const lines = ['Section,Parameter,Key,Range,MIDI'];
  MIDI_FIXED.forEach(([a, b]) => lines.push([q('MIDI implementation'), q(a), q(''), q(b), q(a)].join(',')));
  plRows().forEach(r => lines.push([q(r.section), q(r.name), q(r.key), q(r.range), q(r.midi)].join(',')));
  Object.entries(prefs.midiMap).filter(([, p]) => !/^(synth|drums):/.test(p)).forEach(([k, p]) => lines.push([q('Your mappings'), q(p), q(p), q(''), q(midiKeyName(k))].join(',')));
  downloadText(lines.join('\n'), 'Vektur VJ parameters and MIDI.csv', 'text/csv');
}
(function plCSS() {
  const st = document.createElement('style');
  st.textContent = `#paramModal{z-index:70}.plsheet{width:min(56rem,96vw)}
.pltop{display:flex;gap:.4rem;flex-wrap:wrap;align-items:center}.pltop input{flex:1 1 14rem;min-height:2.4rem;padding:0 .7rem;border-radius:.45rem;border:1px solid var(--line);background:var(--panel2);color:var(--text);font:inherit}
.pltable{display:grid;grid-template-columns:minmax(9rem,13rem) 1fr auto;gap:.25rem .8rem;align-items:baseline;font-size:.8rem}
.pltable b{font-family:ui-monospace,monospace;font-weight:600}.pltable span{color:var(--muted)}.pltable .plcc{font-style:normal;font-family:ui-monospace,monospace;color:var(--accent)}
.plparams b{font-family:inherit}.plrm{all:unset;cursor:pointer;color:var(--muted);padding:0 .4rem;font-size:1rem}.plrm:hover{color:var(--text)}`;
  document.head.appendChild(st);
})();
