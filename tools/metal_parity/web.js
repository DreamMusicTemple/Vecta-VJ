// WebGL side of the Metal parity test: renders each case at 64x36 and dumps pixels (top row first).
const { chromium } = require('/opt/npm-tools/node_modules/playwright'); const fs = require('fs');
(async () => {
  const [, , page, casesFile, out] = process.argv; const cases = JSON.parse(fs.readFileSync(casesFile, 'utf8'));
  const b = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] }); const p = await b.newPage();
  await p.goto('file://' + page); await p.waitForTimeout(1200);
  const res = await p.evaluate((cases) => {
    const W = 64, H = 36; frameTime = 3.7; clock.phase = 5.3; clock.pulse = .4; A.low = .5; A.mid = .3; A.high = .2; A.level = .4;
    const read = (tg) => { const d = new Uint8Array(W * H * 4); gl.bindFramebuffer(gl.FRAMEBUFFER, tg.fb); gl.readPixels(0, 0, W, H, gl.RGBA, gl.UNSIGNED_BYTE, d); const o = []; for (let y = H - 1; y >= 0; y--) for (let i = 0; i < W * 4; i++) o.push(d[y * W * 4 + i]); return o; };
    const input = target(W, H); draw(P['g_plasma'], input, { uT: 2.1, uP: pArr({ params: {}, mods: {} }, GENS.plasma.params) }, {});
    const black = target(W, H); gl.bindFramebuffer(gl.FRAMEBUFFER, black.fb); gl.clearColor(0, 0, 0, 1); gl.clear(gl.COLOR_BUFFER_BIT);
    const inPx = read(input); const outs = [];
    for (const c of cases) {
      const tg = target(W, H); const defs = c.kind === 'gen' ? GENS[c.key].params : FX[c.key].params;
      const obj = { params: c.params, mods: {} }; const u = pArr(obj, defs);
      if (c.kind === 'gen') draw(P['g_' + c.key], tg, { uT: c.t, uP: u }, {});
      else draw(P['f_' + c.key], tg, { uT: c.t, uP: u }, { 0: input.tex, 1: black.tex });
      outs.push({ name: c.name, P: Array.from(u), px: read(tg) }); freeTarget(tg);
    }
    return { inPx, outs };
  }, cases);
  fs.writeFileSync(out, JSON.stringify(res)); await b.close();
})();
