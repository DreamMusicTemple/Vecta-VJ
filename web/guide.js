/* ============================================================ USER GUIDE (content: tools/manual.py → MANUAL) */
function guideInline(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/`([^`]+)`/g, '<code>$1</code>').replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>').replace(/\*([^*]+)\*/g, '<i>$1</i>');
}
function openGuide(chapter) {
  const modal = $('#guideModal'), sh = $('#guideSheet'); sh.innerHTML = '';
  const h = el('h2'); h.innerHTML = 'User guide<span class="spacer"></span>';
  const exp = el('button', 'cbtn', 'Expand all'), col = el('button', 'cbtn', 'Collapse all'), x = el('button', 'cbtn', 'Done');
  x.onclick = () => modal.classList.remove('open'); h.append(exp, col, x); sh.appendChild(h);
  const q = el('input', 'tin'); q.placeholder = 'Search the guide'; q.setAttribute('aria-label', 'Search the guide'); sh.appendChild(q);
  const toc = el('details', 'gtoc'); toc.open = true; toc.innerHTML = '<summary>Contents</summary>'; const tl = el('ol'); toc.appendChild(tl); sh.appendChild(toc);
  const chapters = [];
  MANUAL.forEach((c, i) => {
    const d = el('details', 'gch'); d.id = 'g' + i;
    const s = el('summary'); s.innerHTML = `<b>${i + 1}. ${guideInline(c.title)}</b><small>${guideInline(c.summary)}</small>`; d.appendChild(s);
    const body = el('div', 'gbody'); let sub = null;
    const host = () => sub || body;
    c.blocks.forEach(([k, v]) => {
      if (k === 'h') { sub = el('details', 'gsub'); sub.open = true; const ss = el('summary'); ss.innerHTML = guideInline(v); sub.appendChild(ss); body.appendChild(sub); return; }
      if (k === 'p') { const p = el('p'); p.innerHTML = guideInline(v); host().appendChild(p); }
      else if (k === 'list') { const u = el('ul'); v.forEach(it => { const li = el('li'); li.innerHTML = guideInline(it); u.appendChild(li); }); host().appendChild(u); }
      else if (k === 'code') { const pre = el('pre', 'gcode'); pre.textContent = v; host().appendChild(pre); }
      else if (k === 'table') { const t = el('table', 'gtable'); v.forEach((r, ri) => { const tr = el('tr'); r.forEach(cell => { const td = el(ri === 0 ? 'th' : 'td'); td.innerHTML = guideInline(cell); tr.appendChild(td); }); t.appendChild(tr); }); const w = el('div', 'gtwrap'); w.appendChild(t); host().appendChild(w); }
    });
    d.appendChild(body); sh.appendChild(d); chapters.push(d);
    const li = el('li'); const a = el('button', 'glink', c.title); a.onclick = () => { d.open = true; d.scrollIntoView({ behavior: 'smooth', block: 'start' }); }; li.appendChild(a); tl.appendChild(li);
  });
  exp.onclick = () => chapters.forEach(d => d.open = true);
  col.onclick = () => chapters.forEach(d => d.open = false);
  q.oninput = () => { const t = q.value.trim().toLowerCase(); chapters.forEach(d => { const hit = !t || d.textContent.toLowerCase().includes(t); d.style.display = hit ? '' : 'none'; if (t && hit) d.open = true; }); toc.style.display = t ? 'none' : ''; };
  modal.classList.add('open');
  if (chapter != null && chapters[chapter]) { chapters[chapter].open = true; setTimeout(() => chapters[chapter].scrollIntoView({ block: 'start' }), 50); }
}
