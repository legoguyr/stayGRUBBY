// Frame-by-frame renderer for the #stayGRUBBY animated Reels (owner request, Dec 29, 2026: "more animated video …
// typing stuff in or tapping the ranking"). Each scene page defines window.DURATION and window.render(t); this
// drives Chromium frame by frame (deterministic, no real-time capture) and pipes JPEG frames into ffmpeg.
// Free tools only: Playwright's Chromium + ffmpeg.  Usage: node render.js r01.html ../reels/R01.mp4 [fps]
const { chromium } = require('playwright');
const { spawn } = require('child_process');
const path = require('path');

(async () => {
  const [html, out, fpsArg, query] = process.argv.slice(2);
  const fps = Number(fpsArg || 30);
  const exe = process.env.CHROME && !process.env.CHROME.includes('Google Chrome') ? process.env.CHROME : undefined;
  const browser = await chromium.launch(exe ? { executablePath: exe } : {});
  const page = await browser.newPage({ viewport: { width: 1080, height: 1920 }, deviceScaleFactor: 1 });
  await page.goto('file://' + path.resolve(html) + (query ? '?' + query : ''));
  await page.evaluate(() => document.fonts.ready);
  await page.waitForFunction(() => [...document.images].every(i => i.complete));
  const duration = await page.evaluate(() => window.DURATION);
  const ff = spawn('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', String(fps), '-c:v', 'mjpeg', '-i', '-',
    '-c:v', 'libx264', '-preset', 'medium', '-crf', '22', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], { stdio: ['pipe', 'inherit', 'inherit'] });
  const frames = Math.round(duration * fps);
  for (let i = 0; i < frames; i++) {
    await page.evaluate(t => window.render(t), i / fps);
    const buf = await page.screenshot({ type: 'jpeg', quality: 92 });
    if (!ff.stdin.write(buf)) await new Promise(r => ff.stdin.once('drain', r));
  }
  ff.stdin.end();
  await new Promise(r => ff.on('close', r));
  await browser.close();
  console.log(`Reel ${path.basename(out)} ${duration}s, ${frames} frames`);
})();
