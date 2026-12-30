// Prints the on-stage centre of elements at time t, for placing the finger: node where.js r12.html 4.0 '#rankit' '#cont'
const { chromium } = require('playwright'); const path = require('path');
(async () => { const [html, t, ...sels] = process.argv.slice(2); const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1080, height: 1920 } });
  await p.goto('file://' + path.resolve(html));
  const out = await p.evaluate(([t, sels]) => { render(+t); return sels.map(s => { const e = document.querySelector(s); if (!e) return s + ' missing';
    // measure without transforms on the element itself
    const r = e.getBoundingClientRect(); return `${s} ${Math.round(r.x + r.width / 2)},${Math.round(r.y + r.height / 2)}`; }); }, [t, sels]);
  console.log(out.join('\n')); await b.close(); })();
