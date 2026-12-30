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
// ---- Shared scene pieces (Story/Reel safe: text and taps stay between y 250 and 1540) ----
// Hook line: words pop in from a, the line lifts away at b.
function hook(t, sel, a, b) { words(sel, t, a, .14); css(sel, { opacity: 1 - prog(t, b, b + .3), transform: `translateY(${-200 * eio(prog(t, b, b + .4))}px)` }); }
// Labels above the screen: [[selector, in, out], …]
function labels(t, list) { list.forEach(([s, a, b]) => css(s, { opacity: Math.min(prog(t, a, a + .3), 1 - prog(t, b - .25, b)), transform: `translateY(${30 * (1 - eo(prog(t, a, a + .3)))}px)` })); }
// The phone screen slides up at a and away at b.
function screenMove(t, a, b, sel = '#screen') { css(sel, { transform: `translateY(${(1 - eo(prog(t, a, a + .6))) * 1700 + eio(prog(t, b, b + .5)) * 1800}px)` }); }
// End card from a.
function endCard(t, a) { css('#end', { opacity: prog(t, a, a + .4) }); css('#end img', { transform: `scale(${lerp(.8, 1, back(prog(t, a + .2, a + .7)))})` });
  css('#endline', { opacity: prog(t, a + .4, a + .8), transform: `translateY(${40 * (1 - eo(prog(t, a + .4, a + .8)))}px)` }); }
// Rise in: opacity + slide up over d from a.
function rise(el, t, a, d = .45, dy = 60) { const k = eo(prog(t, a, a + d)); css(el, { opacity: k, transform: `translateY(${dy * (1 - k)}px)` }); }
// Count a number up from 0 between a and b.
function count(el, t, a, b, digits = 1) { if (typeof el === 'string') el = $(el); el.textContent = (+el.dataset.v * eo(prog(t, a, b))).toFixed(digits); }
// Tap feedback: a quick press-in scale for an element at time tap.
function press(el, t, tap) { const d = t - tap; css(el, { transform: `scale(${d > 0 && d < .18 ? .93 : 1})` }); }
// ---- Quick ads: the same page plays one stretch (?from=&to=) and ends on a short end card (?line=, ?url=). ----
function adWrap() {
  const q = new URLSearchParams(location.search); if (!q.get('from')) return;
  const f = +q.get('from'), to = +q.get('to'), len = to - f, orig = window.render;
  if (q.get('line')) { $('#endline').innerHTML = q.get('line') + ' <span class="tag">#stayGRUBBY</span>'; css('#endline', { fontSize: '100px' }); }
  if (q.get('url') !== null) $('#end .url').textContent = q.get('url');
  window.DURATION = len + 1.8;
  window.render = T => {
    if (T < len) { orig(f + T); css('#end', { opacity: 0 }); return; }
    orig(to); endCard(T, len); css('#finger', { opacity: 0 }); css('#ripple', { opacity: 0 });
  };
}
