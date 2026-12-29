// Shared timeline helpers for the animated Reels. Everything is a pure function of time t (seconds).
const clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const prog = (t, a, b) => clamp((t - a) / (b - a));
const eo = x => 1 - Math.pow(1 - x, 3);                    // ease out
const eio = x => x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
const back = x => { const c1 = 1.70158, c3 = c1 + 1; return 1 + c3 * Math.pow(x - 1, 3) + c1 * Math.pow(x - 1, 2); };
const lerp = (a, b, x) => a + (b - a) * x;
const $ = s => document.querySelector(s);
const $$ = s => [...document.querySelectorAll(s)];
function css(el, o) { if (typeof el === 'string') el = $(el); if (el) Object.assign(el.style, o); }
// Pop in: opacity and an overshooting scale from time a over d seconds.
function pop(el, t, a, d = .35) { const x = prog(t, a, a + d); css(el, { opacity: clamp(x * 2), transform: `scale(${lerp(.6, 1, back(x))})` }); }
// The touch indicator: moves along keyframes [[time, x, y], …] and taps at the given times.
function finger(t, keys, taps = []) {
  const f = $('#finger'), r = $('#ripple');
  if (t < keys[0][0] || t > keys[keys.length - 1][0] + .25) { css(f, { opacity: 0 }); css(r, { opacity: 0 }); return; }
  let x = keys[0][1], y = keys[0][2];
  for (let i = 1; i < keys.length; i++) {
    const [t0, x0, y0] = keys[i - 1], [t1, x1, y1] = keys[i];
    if (t >= t0) { const k = eio(prog(t, t0, t1)); x = lerp(x0, x1, k); y = lerp(y0, y1, k); }
  }
  let s = 1, ro = 0, rs = .4;
  for (const tap of taps) {
    const d = t - tap;
    if (d > -.12 && d < .12) s = 1 - .22 * (1 - Math.abs(d) / .12);
    if (d >= 0 && d < .45) { ro = .7 * (1 - d / .45); rs = .4 + 1.8 * eo(d / .45); }
  }
  const fade = Math.min(prog(t, keys[0][0], keys[0][0] + .2), 1 - prog(t, keys[keys.length - 1][0], keys[keys.length - 1][0] + .25));
  css(f, { opacity: fade, left: x + 'px', top: y + 'px', transform: `translate(-50%,-50%) scale(${s})` });
  css(r, { opacity: ro, left: x + 'px', top: y + 'px', transform: `translate(-50%,-50%) scale(${rs})` });
}
// Words of a line pop in one after another.
function words(sel, t, a, gap = .11) { $$(sel + ' .w').forEach((w, i) => pop(w, t, a + i * gap, .3)); }
function splitWords(el) { el.innerHTML = el.innerHTML.split(/(\s+|<br>)/).map(p => p.trim() && p !== '<br>' ? `<span class="w">${p}</span>` : p).join(''); }
