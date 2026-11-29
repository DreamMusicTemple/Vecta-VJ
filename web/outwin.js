/* ============================================================ OUTPUT WINDOWS
   1. Floating output: a movable, resizable output monitor over the interface (drag the title bar, pull the corner),
      with Full screen and Pop out buttons. Double-tap the Output monitor to go straight to full screen.
   2. Pop-out window: a separate browser window (resize it, put it on a second screen, make it full screen).
      "Sound here" moves the audio into that window (useful when sharing or recording just that window).
   Same idea as the iPad app's floating output and Output window (native/Shared/UI/OutputWindows.swift). */
const OUTW = { float: null, fctx: null, pop: null, pctx: null, popAudio: false, stream: null };
/** Every sound in the app goes through A.out → speakers; the pop-out can take it over. */
function audioOut() {
  if (!A.ctx) return null;
  if (!A.out) { A.out = A.ctx.createGain(); A.out.connect(A.ctx.destination); }
  return A.out;
}
function outRoute(toPop) {
  const o = audioOut(); if (!o) return;
  try { o.disconnect(); } catch (e) { }
  if (toPop) { if (!OUTW.stream) OUTW.stream = A.ctx.createMediaStreamDestination(); o.connect(OUTW.stream); }
  else o.connect(A.ctx.destination);
  if (typeof REC !== 'undefined' && REC.dest) o.connect(REC.dest); // keep the recording's sound
  OUTW.popAudio = !!toPop;
}
function copyOutput(glc, OW, OH) {
  if (OUTW.fctx) { const c = OUTW.fctx.canvas; if (c.width !== OW) { c.width = OW; c.height = OH; } OUTW.fctx.drawImage(glc, 0, 0, OW, OH, 0, 0, OW, OH); }
  if (OUTW.pop && !OUTW.pop.closed && OUTW.pctx) { const c = OUTW.pctx.canvas; if (c.width !== OW) { c.width = OW; c.height = OH; } OUTW.pctx.drawImage(glc, 0, 0, OW, OH, 0, 0, OW, OH); }
  else if (OUTW.pop && OUTW.pop.closed) { OUTW.pop = null; OUTW.pctx = null; if (OUTW.popAudio) outRoute(false); }
}
function goFullscreen(elm) {
  const f = elm.requestFullscreen || elm.webkitRequestFullscreen;
  if (f) { try { const r = f.call(elm); if (r && r.catch) r.catch(() => elm.classList.add('pseudofs')); } catch (e) { elm.classList.add('pseudofs'); } }
  else elm.classList.add('pseudofs'); // iPhone-style browsers without element full screen: fill the viewport instead
}
function exitFullscreen(elm) {
  elm.classList.remove('pseudofs');
  const d = elm.ownerDocument; if (d.fullscreenElement || d.webkitFullscreenElement) (d.exitFullscreen || d.webkitExitFullscreen).call(d);
}
function toggleFloatingOutput(show) {
  if (show === undefined) show = !OUTW.float;
  if (!show) { if (OUTW.float) OUTW.float.remove(); OUTW.float = null; OUTW.fctx = null; return; }
  if (OUTW.float) return;
  const w = el('div', 'floatout'); w.setAttribute('role', 'dialog'); w.setAttribute('aria-label', 'Floating output');
  const bar = el('div', 'fohead'); bar.innerHTML = '<b>Output</b><span class="spacer"></span>';
  const btn = (t, label, fn) => { const b = el('button', 'cbtn', t); b.setAttribute('aria-label', label); b.title = label; b.onclick = e => { e.stopPropagation(); fn(); }; bar.appendChild(b); return b; };
  btn('⛶', 'Full screen', () => goFullscreen(w));
  btn('↗', 'Pop out into its own window', () => openPopOutput());
  btn('✕', 'Close', () => toggleFloatingOutput(false));
  const cv = el('canvas'); cv.ondblclick = () => goFullscreen(w);
  const grip = el('div', 'fogrip'); grip.setAttribute('aria-label', 'Resize');
  const exitB = el('button', 'cbtn foexit', 'Exit full screen'); exitB.onclick = () => exitFullscreen(w);
  w.append(bar, cv, grip, exitB); document.body.appendChild(w);
  OUTW.float = w; OUTW.fctx = cv.getContext('2d');
  // move
  bar.addEventListener('pointerdown', e => {
    if (e.target.closest('button')) return; bar.setPointerCapture(e.pointerId);
    const r = w.getBoundingClientRect(), sx = e.clientX, sy = e.clientY;
    bar.onpointermove = ev => { w.style.left = clamp(r.left + ev.clientX - sx, 0, innerWidth - 80) + 'px'; w.style.top = clamp(r.top + ev.clientY - sy, 0, innerHeight - 40) + 'px'; };
    bar.onpointerup = () => { bar.onpointermove = null; };
  });
  // resize (keeps 16:9)
  grip.addEventListener('pointerdown', e => {
    e.preventDefault(); grip.setPointerCapture(e.pointerId);
    const r = w.getBoundingClientRect(), sx = e.clientX;
    grip.onpointermove = ev => { const nw = clamp(r.width + ev.clientX - sx, 220, innerWidth - r.left); w.style.width = nw + 'px'; };
    grip.onpointerup = () => { grip.onpointermove = null; };
  });
}
function openPopOutput() {
  if (OUTW.pop && !OUTW.pop.closed) { OUTW.pop.focus(); return; }
  const pw = window.open('', 'VectaVJOutput', 'popup=yes,width=960,height=580,resizable=yes');
  if (!pw) { toast('Pop-up blocked — showing the floating output instead'); toggleFloatingOutput(true); return; }
  const d = pw.document; d.title = 'Vektur VJ · Output';
  d.body.innerHTML = '';
  const st = d.createElement('style');
  st.textContent = `html,body{margin:0;height:100%;background:#000;overflow:hidden;font:14px system-ui,sans-serif}
    canvas{position:absolute;inset:0;width:100%;height:100%;object-fit:contain}
    .bar{position:absolute;top:10px;right:10px;display:flex;gap:6px;transition:opacity .4s}
    .bar button{height:36px;padding:0 12px;border:1px solid #555;border-radius:6px;background:rgba(20,20,20,.8);color:#eee;font:inherit}
    .bar button.on{background:#f7931e;color:#000;border-color:#f7931e}
    body.idle .bar{opacity:0} body.idle{cursor:none}`;
  d.head.appendChild(st);
  const c = d.createElement('canvas'); d.body.appendChild(c);
  const bar = d.createElement('div'); bar.className = 'bar'; d.body.appendChild(bar);
  const mk = (t, fn) => { const b = d.createElement('button'); b.textContent = t; b.onclick = fn; bar.appendChild(b); return b; };
  const au = d.createElement('audio'); au.autoplay = true; d.body.appendChild(au);
  const snd = mk('🔊 Sound here', () => {
    if (OUTW.popAudio) { outRoute(false); au.srcObject = null; snd.classList.remove('on'); snd.textContent = '🔊 Sound here'; return; }
    audioEnsure(); outRoute(true); au.srcObject = OUTW.stream.stream; au.play().catch(() => { });
    snd.classList.add('on'); snd.textContent = '🔊 Sound in this window';
  });
  mk('⛶ Full screen', () => { const f = d.documentElement.requestFullscreen || d.documentElement.webkitRequestFullscreen; if (d.fullscreenElement) d.exitFullscreen(); else if (f) f.call(d.documentElement); });
  c.ondblclick = () => { if (d.fullscreenElement) d.exitFullscreen(); else d.documentElement.requestFullscreen && d.documentElement.requestFullscreen(); };
  let idle = 0; const wake = () => { d.body.classList.remove('idle'); clearTimeout(idle); idle = setTimeout(() => d.body.classList.add('idle'), 2500); };
  d.addEventListener('pointermove', wake); d.addEventListener('pointerdown', wake); wake();
  pw.addEventListener('beforeunload', () => { if (OUTW.popAudio) outRoute(false); });
  OUTW.pop = pw; OUTW.pctx = c.getContext('2d');
}
function wireOutputWindows() {
  $('#outWinBtn').onclick = () => toggleFloatingOutput();
  $('#outWinBtn').setAttribute('aria-label', 'Floating output window (pop out or full screen from there)');
  const outCv = $('#outCv'); if (outCv) outCv.addEventListener('dblclick', () => { toggleFloatingOutput(true); goFullscreen(OUTW.float); });
}
