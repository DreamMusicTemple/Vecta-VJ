#!/usr/bin/env node
/* SVG → Vektur VJ Advanced Output map (VekturOutputMap XML).
   Every closed shape in the SVG becomes a polygon slice, cut from and placed at the same spot of the output,
   so a stage drawing made in any vector app turns straight into a mapping. Uses the same code as the app
   (web/svg.js + web/mapping.js), so the slices match what "Slices from SVG…" makes inside Vektur VJ.

   node tools/svg2slices.js stage.svg [out.xml] [--width 1920] [--height 1080] [--fit]
     --fit   each slice shows the whole picture instead of the part under it
   Import the XML from Advanced Output › Import XML… (web and iPad). */
const fs = require('fs'), path = require('path'), vm = require('vm');
const args = process.argv.slice(2);
if (!args.length || args.includes('-h') || args.includes('--help')) {
  console.log('usage: node tools/svg2slices.js stage.svg [out.xml] [--width 1920] [--height 1080] [--fit]'); process.exit(args.length ? 0 : 1);
}
const opt = (k, d) => { const i = args.indexOf(k); return i >= 0 ? args.splice(i, 2)[1] : d; };
const W = Math.round(+opt('--width', 1920)), H = Math.round(+opt('--height', 1080));
const fit = args.includes('--fit'); if (fit) args.splice(args.indexOf('--fit'), 1);
const [inp, out] = args;
const root = path.join(__dirname, '..', 'web');
const ctx = { S: { output: null }, uid: (() => { let n = 0; return () => 'n' + (++n).toString(36).padStart(7, '0'); })(), dirty() { }, renderInspector() { }, console };
vm.createContext(ctx);
for (const f of ['svg.js', 'mapping.js']) vm.runInContext(fs.readFileSync(path.join(root, f), 'utf8'), ctx, { filename: f });
const text = fs.readFileSync(inp, 'utf8');
const n = vm.runInContext('svgToSlices', ctx)(text, path.basename(inp).replace(/\.svg$/i, ''));
if (!n) { console.error('No closed shapes found in ' + inp); process.exit(2); }
const map = ctx.S.output; if (fit) map.slices.forEach(s => s.mode = 'fit');
const xml = vm.runInContext('outputMapXML', ctx)(map, W, H);
if (out) { fs.writeFileSync(out, xml); console.error(`${n} slice${n === 1 ? '' : 's'} → ${out} (${W}×${H})`); } else process.stdout.write(xml);
