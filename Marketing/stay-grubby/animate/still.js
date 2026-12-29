// Renders stills of a scene page at given times, for checking: node still.js r01.html out-prefix 1 3.5 9.8
const { chromium } = require('playwright'); const path = require('path');
(async () => { const [html, pre, ...ts] = process.argv.slice(2); const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1080, height: 1920 } });
  await p.goto('file://' + path.resolve(html)); await p.waitForFunction(() => [...document.images].every(i => i.complete));
  for (const t of ts) { await p.evaluate(t => render(+t), t); await p.screenshot({ path: `${pre}-${t}.jpg`, type: 'jpeg', quality: 70 }); } await b.close(); })();
