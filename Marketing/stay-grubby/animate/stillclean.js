// Clean stills for posts (no finger, no ripple): node stillclean.js r10.html outdir 10.2 14.6 ...
const { chromium } = require('playwright'); const path = require('path');
(async () => { const [html, dir, ...ts] = process.argv.slice(2); const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1080, height: 1920 } });
  await p.goto('file://' + path.resolve(html)); await p.waitForFunction(() => [...document.images].every(i => i.complete));
  for (const t of ts) { await p.evaluate(t => { render(+t); for (const s of ['#finger', '#ripple']) { const e = document.querySelector(s); if (e) e.style.opacity = 0; } }, t);
    await p.screenshot({ path: `${dir}/${path.basename(html, '.html')}-${t}.png` }); } await b.close(); })();
