"""#stayGRUBBY Reels and carousels: scenes → PNG (headless Chrome) → MP4 (ffmpeg).

Owner request, December 29, 2026: "be very aggressive with social media marketing … posts, some video reels, like
everything you can make. I just want to see them before, so we can work up a bank of approved things." Nothing here
posts anywhere; every piece is reviewed by the owner first (see BANK.md).

Rules carried over from the campaign (README.md): the tag is always exactly #stayGRUBBY; each hook or end line comes
from Marketing/stay-grubby-lines.json; pictures use only the owner's own photos, screenshots of his own pages, or
drawn screens where his name is the only one shown. Reels are silent on purpose: add a trending sound in Instagram
(or Buffer's Instagram audio search) when scheduling.

Run: python3 Marketing/stay-grubby/reels.py [prefix]   →  reels/R01.mp4 …, carousels/C01-1.png …
"""
import json
import subprocess
import sys

import build
import visuals
from build import TAG, esc, mark

HERE = build.HERE
REELS, CAROUSELS, WORK = HERE / "reels", HERE / "carousels", HERE / "build" / "reels"
FPS, FADE = 30, 0.35
BANK = json.loads((HERE / "bank.json").read_text())


def hook(text):
    """A slogan line: must be in the shared list and keep the tag exact."""
    build.check(text)
    build.in_bank({"lead": text})
    return esc(text).replace("? ", "?<br>", 1)


def scene(s, fmt):
    """One frame. fmt is reel (1080×1920) or slide (1080×1350)."""
    kind, style = s["kind"], s.get("style", "cream")
    build.check(json.dumps(s, ensure_ascii=False))
    label = f'<p class="label">{esc(s["label"]).replace("? ", "?<br>", 1)}</p>' if s.get("label") else ""
    if kind == "hook":
        body = (f'{mark(style)}<p class="big">{hook(s["line"])} <span class="tag">{TAG}</span></p>'
                + (f'<p class="sub">{esc(s["sub"])}</p>' if s.get("sub") else "") + '<div class="rule"></div>')
    elif kind == "photo":
        body = (f'<div class="bleed" style="background-image:url(\'{build.photo(s["photo"])}\')"></div>'
                f'<div class="scrim"></div>{label}' + (f'<p class="score">{esc(s["score"])}</p>' if s.get("score") else ""))
        style = "photo-full"
    elif kind == "shot":
        shot = build.screenshot(s["screen"])
        cls = "phone-shot" if build.is_full(shot) else "cut-shot"
        body = f'{label}<figure class="{cls}"><img src="{shot.as_uri()}" alt=""></figure>'
    elif kind == "app":
        body = f'{label}<div class="appwrap">{visuals.VISUALS[s["visual"]]()}</div><p class="src">{esc(visuals.source(s["visual"]))}</p>'
    elif kind == "note":
        body = f'{label}<div class="note"><p>{esc(s["text"])}</p></div>'
    elif kind == "end":
        body = (f'{mark(style, "mark big")}<p class="big">{hook(s["line"])} <span class="tag">{TAG}</span></p>'
                '<p class="url">staygrubby.com</p>')
    else:
        raise ValueError(kind)
    return f'<main class="c reel {fmt} {kind} {style}">{body}</main>'


def page(body, size):
    w, h = size
    return build.page(body, size).replace("</head>", f'<link rel="stylesheet" href="{(HERE / "reels.css").as_uri()}"></head>')


def render(name, body, size, out):
    WORK.mkdir(parents=True, exist_ok=True)
    out.parent.mkdir(parents=True, exist_ok=True)
    html = WORK / f"{name}.html"
    html.write_text(page(body, size))
    subprocess.run([build.CHROME, "--headless=new", "--no-sandbox", "--disable-gpu", "--hide-scrollbars",
                    "--allow-file-access-from-files", "--virtual-time-budget=1500", f"--window-size={size[0]},{size[1]}",
                    f"--screenshot={out}", html.as_uri()], check=True, capture_output=True)


def reel(r):
    """Stills with a slow push-in, joined by short crossfades."""
    stills = []
    for i, s in enumerate(r["scenes"]):
        png = WORK / f'{r["id"]}-{i:02d}.png'
        render(f'{r["id"]}-{i:02d}', scene(s, "reel"), (1080, 1920), png)
        stills.append((png, float(s.get("secs", 2.2))))
    args, chains = [], []
    for i, (png, secs) in enumerate(stills):
        frames = int(round((secs + FADE) * FPS))
        args += ["-i", str(png)]  # one still; zoompan turns it into exactly `frames` frames
        chains.append(f"[{i}:v]scale=1188:2112,zoompan=z='min(1+0.0009*on,1.06)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)'"
                      f":d={frames}:s=1080x1920:fps={FPS},format=yuv420p,setsar=1[v{i}]")
    last, offset = "v0", stills[0][1]
    for i in range(1, len(stills)):
        chains.append(f"[{last}][v{i}]xfade=transition=fade:duration={FADE}:offset={offset:.2f}[x{i}]")
        last, offset = f"x{i}", offset + stills[i][1]
    REELS.mkdir(exist_ok=True)
    out = REELS / f'{r["id"]}.mp4'
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", *args, "-filter_complex", ";".join(chains), "-map", f"[{last}]",
                    "-c:v", "libx264", "-preset", "medium", "-crf", "24", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                    "-r", str(FPS), str(out)], check=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(stills[0][0]), "-vf", "scale=540:960",
                    str(REELS / f'{r["id"]}-cover.jpg')], check=True)
    print("Reel", out.name, f"{offset:.1f}s")


def carousel(c):
    for i, s in enumerate(c["slides"], 1):
        render(f'{c["id"]}-{i}', scene(s, "slide"), (1080, 1350), CAROUSELS / f'{c["id"]}-{i}.png')
    print("Carousel", c["id"], len(c["slides"]), "slides")


def main(prefix=""):
    for r in BANK["reels"]:
        if r["id"].startswith(prefix):
            reel(r)
    for c in BANK["carousels"]:
        if c["id"].startswith(prefix):
            carousel(c)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "")
