"""#stayGRUBBY line campaign renderer: lines.json → HTML → PNG (Instagram feed + Stories, App Store screenshots).

    python3 Marketing/stay-grubby/build.py          # everything
    python3 Marketing/stay-grubby/build.py feed-0   # outputs whose name starts with this

Renders with Google Chrome headless on macOS, or $CHROME / the preinstalled Chromium elsewhere.
Photos are the owner-approved Real Cooking photos (Marketing/real-cooking/photos). App Store frames show the
website's illustrative card with a DRAFT pill until a real screenshot exists at screens/<screen>.png.
"""
import html
import json
import os
import re
import struct
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
KIT, ROOT = HERE.parent, HERE.parent.parent
sys.path.insert(0, str(ROOT / "Website"))
import home  # noqa: E402  (the website's illustrative app cards)
sys.path.insert(0, str(HERE))
import visuals  # noqa: E402  (app-style visuals from the owner's own kitchen)

# One shared list of #stayGRUBBY lines (Marketing/stay-grubby-lines.json) feeds the website, socials and App Store.
SHARED = json.loads((KIT / "stay-grubby-lines.json").read_text())
TAG = SHARED["tag"]
assert TAG == home.BRAND_TAG == "#stayGRUBBY"
DATA = json.loads((HERE / "lines.json").read_text())
PHOTOS, SCREENS = KIT / "real-cooking" / "photos", HERE / "screens"
BUILD, EXPORT = HERE / "build", HERE / "export"
# Google Chrome on macOS (the kit's normal renderer); elsewhere $CHROME or the preinstalled Chromium.
CHROME = next((c for c in [os.environ.get("CHROME"), "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                           "/opt/pw-browsers/chromium/chrome-linux64/chrome", "/opt/pw-browsers/chromium-1243/chrome-linux64/chrome"]
               if c and Path(c).is_file()), "chrome")
CARDS = {"rank": home.rank_card, "versus": home.versus_card, "recipe": home.recipe_card, "paste": home.paste_card,
         "dish": home.kitchen_card, "pass": home.pass_card}


def check(text):
    """The brand tag never changes: any other #stay… spelling in campaign copy is an error."""
    for hit in re.findall(r"#stay\w*", text, flags=re.I):
        if hit != TAG:
            raise ValueError(f"Changed brand tag {hit!r} in: {text}")


def in_bank(p):
    """Every campaign line must come from the shared list, so the site and the socials speak with one voice."""
    tail = p.get("tail", "")
    ok = {"lead": p["lead"], "dish": tail} in SHARED["dish"] if tail else p["lead"] in SHARED["short"] + SHARED["problem"] + SHARED["feature"]
    if not ok:
        raise ValueError(f"Add this line to Marketing/stay-grubby-lines.json first: {p['lead']} {TAG} {tail}".strip())


def esc(text):
    return html.escape(text, quote=True)


def photo(name):
    hits = [p for ext in ("jpg", "jpeg", "png") for p in [PHOTOS / f"{name}.{ext}"] if p.is_file()]
    if not hits:
        raise FileNotFoundError(f"Missing owner photo {name} in {PHOTOS}")
    return hits[0].as_uri()


def mark(style, cls="mark"):
    color = "white" if style == "red" else "red"
    return f'<img class="{cls}" src="{(KIT / "brand" / f"wordmark-{color}.png").as_uri()}" alt="#stayGRUBBY">'


def line(p, extra=""):
    lead, tail = p["lead"], p.get("tail", "")
    check(lead + tail)
    in_bank(p)
    size = len(lead) + len(tail)
    cls = "xlong" if size > 44 else "long" if size > 20 else ""
    tail_html = f'<span class="tail">{esc(tail)}</span>' if tail else ""
    # A problem line breaks after its question, so the answer reads as its own beat: "Made it twice? / Rank both cooks."
    lead_html = esc(lead).replace("? ", "?<br>", 1)
    return (f'<p class="line {cls} {extra}"><span class="lead">{lead_html}</span> '
            f'<span class="tag">{TAG}</span>{tail_html}</p>')


def text_of(p):
    return " ".join(x for x in (p["lead"], TAG, p.get("tail", "")) if x)


def type_card(p, fmt):
    sticker = f'<div class="sticker">{esc(p["sticker"])}</div>' if p.get("sticker") else ""
    foot = "" if fmt == "story" else '<span class="url">staygrubby.com</span>'
    return (f'<main class="c {fmt} type {p["style"]}">{mark(p["style"])}<div class="mid">{line(p)}'
            f'<div class="rule"></div></div>{foot}{sticker}</main>')


def photo_card(p, fmt):
    sticker = f'<div class="sticker">{esc(p["sticker"])}</div>' if p.get("sticker") else ""
    foot = "" if fmt == "story" else f'<div class="foot">{mark("cream")}<span class="url">staygrubby.com</span></div>'
    return (f'<main class="c {fmt} photo"><div class="shot" style="background-image:url(\'{photo(p["photo"])}\')"></div>'
            f'<div class="copy">{line(p)}</div>{foot}{sticker}</main>')


def screenshot(*names):
    """A real app screenshot dropped into screens/ (png or jpg), first name that exists."""
    return next((f for n in names if n for ext in ("png", "jpg", "jpeg") for f in [SCREENS / f"{n}.{ext}"] if f.is_file()), None)


def is_full(shot):
    """A whole portrait iPhone screen (goes in a phone frame) vs. a cropped piece of one (shown as a cut-out).
    Reads the PNG/JPEG header so no imaging library is needed."""
    data = shot.read_bytes()
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", data[16:24])
    else:
        i = 2
        while data[i] == 0xFF and data[i + 1] not in (0xC0, 0xC2):
            i += 2 + struct.unpack(">H", data[i + 2:i + 4])[0]
        h, w = struct.unpack(">HH", data[i + 5:i + 9])
    return h / w > 2.05


def app_card(p, fmt):
    """The line on top, then the app: a real screenshot from screens/<visual>.png in a phone when the owner has supplied
    one, otherwise an app-style visual from his own kitchen (visuals.py) with its source."""
    shot = screenshot(p["visual"])
    cls = "phone-shot" if shot and is_full(shot) else "cut-shot"
    art = (f'<figure class="{cls}"><img src="{shot.as_uri()}" alt=""></figure>' if shot else
           f'{visuals.VISUALS[p["visual"]]()}<p class="src">{esc(visuals.source(p["visual"]))}</p>')
    return (f'<main class="c {fmt} appost {p["style"]}">{line(p)}<div class="stage">{art}</div>'
            f'<div class="foot2">{mark(p["style"])}<span class="url">staygrubby.com</span></div></main>')


def store_frame(p):
    check(p["headline"] + p["lead"])
    in_bank(p)
    shot = screenshot(p["screen"], p.get("visual"))
    if shot:
        screen = f'<img src="{shot.as_uri()}" alt=""{"" if is_full(shot) else " class=cut"}>'
    else:
        art = visuals.VISUALS[p["visual"]]() if p.get("visual") else CARDS[p["card"]]()
        screen = (f'<div class="ill">{art}</div>'
                  '<span class="draft">DRAFT · swap in a real screenshot</span>')
    return (f'<main class="c store {p["style"]}"><p class="kicker">{esc(p["eyebrow"])}</p><h1>{esc(p["headline"])}</h1>'
            f'<p class="line"><span class="lead">{esc(p["lead"]).replace("? ", "?<br>", 1)}</span> <span class="tag">{TAG}</span></p>'
            f'<div class="stage"><div class="device"><div class="screen">{screen}</div></div></div></main>')


def jobs():
    for p in DATA["posts"]:
        body = app_card(p, "feed") if p.get("visual") else photo_card(p, "feed") if p["style"] == "photo" else type_card(p, "feed")
        yield f'feed-{p["id"]}', body, (1080, 1350)
    for p in DATA["stories"]:
        body = photo_card(p, "story") if p["style"] == "photo" else type_card(p, "story")
        yield f'story-{p["id"][1:]}', body, (1080, 1920)
    for p in DATA["appstore"]:
        yield f'appstore-{p["id"][1:]}', store_frame(p), (1320, 2868)


def page(body, size):
    w, h = size
    css = [(ROOT / "Website/site.css").as_uri(), (HERE / "style.css").as_uri()]
    links = "".join(f'<link rel="stylesheet" href="{c}">' for c in css)
    return (f'<!doctype html><html lang="en"><head><meta charset="utf-8">{links}'
            f'<style>main.c{{width:{w}px;height:{h}px}}</style></head><body>{body}</body></html>')


def captions():
    """Ready-to-paste captions, one block per feed post, in posting order."""
    tags = " ".join(DATA["hashtags"])
    out = ["# #stayGRUBBY feed captions (post in this order; 01 first)\n"]
    for p in DATA["posts"]:
        check(p["caption"])
        out.append(f'## feed-{p["id"]}.png  ·  {p["kind"]}\nOn the card: {text_of(p)}\n\n{p["caption"]}\n\n{tags}\n')
    return "\n".join(out)


def main(prefix=""):
    BUILD.mkdir(exist_ok=True)
    EXPORT.mkdir(exist_ok=True)
    chosen = [j for j in jobs() if j[0].startswith(prefix)]
    for name, body, size in chosen:
        (BUILD / f"{name}.html").write_text(page(body, size))
    for name, _, (w, h) in chosen:
        subprocess.run([CHROME, "--headless=new", "--no-sandbox", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files",
                        "--virtual-time-budget=1500", f"--window-size={w},{h}", f"--screenshot={EXPORT / f'{name}.png'}",
                        (BUILD / f"{name}.html").as_uri()], check=True, capture_output=True)
        print("Rendered", name)
    (HERE / "CAPTIONS.md").write_text(captions())


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "")
