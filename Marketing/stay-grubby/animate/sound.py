"""Original sound for the animated Reels: a short warm music bed, tap/pop/whoosh effects and the voice, mixed to one WAV.

Everything here is synthesized from scratch (numpy), so there is no third-party music or sample to license.
The voice is a placeholder from Kokoro (Apache-2.0 model) until Guy's own recordings replace it.
Usage: python sound.py plan.json out.wav   (plan: {"secs", "bpm", "taps": [...], "pops": [...], "whoosh": [...], "voice": [[t, wav], ...]})
"""
import json, sys
import numpy as np, soundfile as sf

SR = 48000
rng = np.random.default_rng(7)

def env(n, a=.005, r=.3):
    t = np.arange(n) / SR
    return np.minimum(1, t / a) * np.exp(-t / r)

def tone(f, secs, harm=(1, .5, .25, .12), r=.9):
    t = np.arange(int(secs * SR)) / SR
    w = sum(h * np.sin(2 * np.pi * f * (i + 1) * t) for i, h in enumerate(harm))
    return w * env(len(t), .01, r) * (1 + .15 * np.sin(2 * np.pi * 5 * t))  # soft tremolo, electric-piano feel

def lowpass(x, k):
    return np.convolve(x, np.ones(k) / k, mode="same")

def music(secs, bpm):
    out = np.zeros(int(secs * SR)); beat = 60 / bpm
    # I–vi–IV–V in C, voiced low and warm
    chords = [[261.6, 329.6, 392.0], [220.0, 261.6, 329.6], [174.6, 220.0, 261.6], [196.0, 246.9, 293.7]]
    bar = 4 * beat; i = 0; t = 0.0
    while t < secs:
        for f in chords[i % 4]:
            for hit in (0, 2.5 * beat):
                s = int((t + hit) * SR); n = tone(f, 1.6 * beat, r=.7) * .09
                out[s:s + len(n)] += n[:max(0, len(out) - s)]
        b = tone(chords[i % 4][0] / 2, bar * .9, harm=(1, .3), r=1.2) * .16; s = int(t * SR); out[s:s + len(b)] += b[:max(0, len(out) - s)]
        t += bar; i += 1
    # kick on 1 and 3, brushed hat on the off-beats
    k = 0.0
    while k < secs:
        n = int(.18 * SR); tt = np.arange(n) / SR
        kick = np.sin(2 * np.pi * (50 + 90 * np.exp(-tt * 30)) * tt) * np.exp(-tt * 18) * .35
        s = int(k * SR); out[s:s + n] += kick[:max(0, len(out) - s)]
        h = int((k + beat / 2) * SR); hn = int(.05 * SR); hat = (rng.standard_normal(hn) - lowpass(rng.standard_normal(hn), 4)) * env(hn, .001, .015) * .05
        out[h:h + hn] += hat[:max(0, len(out) - h)]
        k += beat
    fade = np.minimum(1, np.minimum(np.arange(len(out)) / (.4 * SR), (len(out) - np.arange(len(out))) / (.8 * SR)))
    return lowpass(out, 3) * fade

def tap():
    n = int(.05 * SR); t = np.arange(n) / SR
    return (np.sin(2 * np.pi * 1900 * t) * .5 + rng.standard_normal(n) * .3) * np.exp(-t * 160) * .6

def pop():
    n = int(.12 * SR); t = np.arange(n) / SR
    return np.sin(2 * np.pi * (500 + 900 * t / .12) * t) * env(n, .002, .04) * .45

def whoosh(d=.45):
    n = int(d * SR); x = rng.standard_normal(n); k = np.linspace(40, 4, n).astype(int)
    y = np.array([x[max(0, i - k[i]):i + 1].mean() for i in range(n)])
    return y * np.sin(np.pi * np.arange(n) / n) ** 2 * .5

def place(out, clip, at):
    s = int(at * SR); e = min(len(out), s + len(clip)); out[s:e] += clip[:e - s]

def main(plan_path, out_path):
    p = json.loads(open(plan_path).read()); secs = p["secs"]
    bed = music(secs, p.get("bpm", 92)); fx = np.zeros_like(bed); vo = np.zeros_like(bed)
    for t in p.get("taps", []): place(fx, tap(), t)
    for t in p.get("pops", []): place(fx, pop(), t)
    for t in p.get("whoosh", []): place(fx, whoosh(), t)
    for t, wav in p.get("voice", []):
        v, sr = sf.read(wav)
        if v.ndim > 1: v = v.mean(1)
        if sr != SR: v = np.interp(np.arange(0, len(v), sr / SR), np.arange(len(v)), v)
        place(vo, v / (np.abs(v).max() + 1e-9) * .8, t)
    # duck the music under the voice
    lvl = lowpass(np.abs(vo), int(.25 * SR)); duck = 1 - .6 * np.clip(lvl / (lvl.max() + 1e-9) * 3, 0, 1)
    mix = bed * duck * .8 + fx + vo
    mix = mix / max(1, np.abs(mix).max() / .95)
    sf.write(out_path, np.stack([mix, mix], 1), SR)

if __name__ == "__main__":
    main(*sys.argv[1:3])
