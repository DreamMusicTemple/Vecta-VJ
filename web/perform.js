/* ============================================================ PERFORM
   Live helpers: 🎲 Randomise any source's or effect's parameters (↶ undoes the last roll). Stepped parameters
   (Variant, Style, Backdrop, Count…) land on whole numbers; Audio and Mix are left alone so a roll never mutes the
   music link or bypasses an effect. Same rules as VJStore+Perform.swift. */
const RAND_STEP = /^(Variant|Style|Backdrop|Mode|Count|Copies|Sides|Segments|Levels|Phosphor|Input|Shape|Shape A|Shape B|Pattern|Scheme|Nodes|Rings|Moons|Spokes|Blocks)$/;
const RAND_KEEP = /^(Audio|Mix)$/;
let randUndo = null;
function randomizeParams(obj, defs) {
  randUndo = { obj, prev: Object.assign({}, obj.params) };
  defs.forEach(d => {
    if (RAND_KEEP.test(d[0])) return;
    let v = d[1] + Math.random() * (d[2] - d[1]);
    if (RAND_STEP.test(d[0])) v = Math.round(v);
    obj.params[d[0]] = v;
  });
  dirty();
}
function undoRandomize() { if (!randUndo) return false; randUndo.obj.params = randUndo.prev; randUndo = null; dirty(); return true; }
/** 🎲 and ↶ buttons for a card header. */
function randomButtons(obj, defs) {
  const r = el('button', 'cbtn', '🎲'); r.title = 'Randomise the parameters'; r.setAttribute('aria-label', 'Randomise parameters');
  r.onclick = () => { randomizeParams(obj, defs); renderInspector(); };
  const u = el('button', 'cbtn', '↶'); u.title = 'Undo the last randomise'; u.setAttribute('aria-label', 'Undo randomise');
  u.disabled = !(randUndo && randUndo.obj === obj); u.onclick = () => { if (undoRandomize()) renderInspector(); };
  return [r, u];
}
