"""Website V3 single-page home (Apple-style scroll story): Hero stage → Manifesto → Cook/Rank/Remember/Share →
three feature chapters → Download → footer. The Join/Download pill stays pinned in the header.

Copy and examples reuse the owner-approved first-run tutorial (StayGrubby/Tutorial/TutorialContent.swift,
TutorialIllustration.swift). Screenshot/photo slots come from media/media.json; a missing slot falls back to
the tutorial example card or a text-only layout, never an invented screenshot or stock image.
"""
import html
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MEDIA = ROOT / "Website/media"
ASSETS = ROOT / "StayGrubby/Assets.xcassets"


def slots():
    """Every slot with `present` set when its prepared file exists."""
    result = {}
    for spec in json.loads((MEDIA / "media.json").read_text())["slots"]:
        spec = dict(spec, present=(MEDIA / spec["file"]).is_file())
        if spec["present"] and not spec["alt"].strip():
            raise ValueError(f"Add alt text for {spec['name']} in Website/media/media.json")
        result[spec["name"]] = spec
    return result


def icon(name):
    """Official tab glyph from the app asset catalog, inlined (no extra request, CSP-safe)."""
    svg = (ASSETS / f"{name}.imageset/{name}.svg").read_text().strip()
    svg = svg.replace('stroke="#000"', 'stroke="currentColor"')
    return re.sub(r'<svg [^>]*viewBox="([^"]+)"[^>]*>',
                  r'<svg class="glyph" viewBox="\1" fill="currentColor" aria-hidden="true" focusable="false">', svg, count=1)


def cta(destination):
    """Homepage acquisition from Website/distribution.json; /beta stays available for existing links."""
    if destination and destination.startswith("https://apps.apple.com/"):
        return destination, "Download on the App Store", "Free on iPhone"
    if destination:
        return destination, "Join the Beta", "iPhone beta · via Apple TestFlight"
    return "/beta", "Join the Beta", "iPhone beta"


def phone(spec, eager=False):
    loading = 'fetchpriority="high"' if eager else 'loading="lazy" decoding="async"'
    return (f'<figure class="phone"><img src="/assets/media/{spec["file"]}" width="{spec["width"]}" '
            f'height="{spec["height"]}" alt="{html.escape(spec["alt"], quote=True)}" {loading}></figure>')


def preview(card):
    """Tutorial example shown as a clearly captioned illustration, never as a screenshot or a real user's data."""
    return f'<figure class="preview">{card}<figcaption>Illustrative preview</figcaption></figure>'


# Tutorial examples (illustrative names/scores; shown as labelled example cards, never as screenshots).
def rank_card():
    rows = [("Rack of Lamb", "9.4"), ("Mushroom Risotto", "8.8"), ("Pan-Seared Duck Breast", "8.1"), ("Chicken Piccata", "6.9")]
    items = "".join(
        f'<li><span class="rank-no">{i}</span><span class="rank-name">{name}'
        + ('<small>Signature Dish</small>' if i <= 3 else '') + f'</span><span class="score">{score}</span></li>'
        for i, (name, score) in enumerate(rows, 1))
    return (f'<div class="card example" role="img" aria-label="Illustrative example of a Grub Rank: Rack of Lamb 9.4, Mushroom Risotto 8.8, '
            f'Pan-Seared Duck Breast 8.1 and Chicken Piccata 6.9; the top three are Signature Dishes.">'
            f'<p class="card-head">{icon("TabRankFill")}Grub Rank</p><ol class="rank-list">{items}</ol></div>')


def kitchen_card():
    cooks = [("Grilled Rack of Lamb", "Oct 2"), ("Sous Vide Rack of Lamb", "Oct 19"), ("Herb-Crusted Rack of Lamb", "Nov 8")]
    rows = "".join(f'<li><span>{name}</span><time>{date}</time></li>' for name, date in cooks)
    return ('<div class="card example" role="img" aria-label="Illustrative example of a Dish: Rack of Lamb with three cooks: Grilled, Sous Vide and '
            'Herb-Crusted; the Herb-Crusted Rack of Lamb Recipe is saved in Food Bible.">'
            '<p class="eyebrow">Dish</p><p class="card-title">Rack of Lamb</p><p class="muted">3 cooks</p>'
            f'<ul class="cook-list">{rows}</ul>'
            '<div class="recipe-chip"><p class="eyebrow">Food Bible</p><p class="card-title small">Herb-Crusted Rack of Lamb</p>'
            '<p class="muted">Serves 4 · 1 hr</p></div></div>')


def pass_card():
    return ('<div class="card example" role="img" aria-label="Illustrative example of a post on The Pass: Herb-Crusted Rack of Lamb, scored 9.4, '
            'with 4 Hands from Sous Chefs.">'
            f'<p class="card-head">{icon("TabPassFill")}The Pass<span class="pill">9.4</span></p>'
            '<p class="card-title">Herb-Crusted Rack of Lamb</p><p>Herb-crusted rack of lamb for Sunday dinner.</p>'
            '<p class="hands"><span aria-hidden="true">🙌</span> 4 Hands</p></div>')


def versus_card():
    return ('<div class="card example versus" role="img" aria-label="Illustrative example of a comparison: Mushroom Risotto or Pan-Seared Duck Breast. '
            'Mushroom Risotto is chosen."><p class="card-title">This or that?</p>'
            '<div class="picks"><p class="pick chosen">Mushroom Risotto<span class="check" aria-hidden="true">✓</span></p>'
            '<p class="or" aria-hidden="true">or</p><p class="pick">Pan-Seared Duck Breast</p></div></div>')


STEPS = [
    ("cook", "Cook.", "One Dish. Every cook, with photos."),
    ("rank", "Rank.", "This or that? Pick between two things you made."),
    ("remember", "Remember.", "Your Grub Rank and Recipes, always with you."),
    ("share", "Share.", "Post your best cooks to The Pass."),
]

# Each manifesto line lights up as it scrolls through the viewport (CSS scroll-driven, no JavaScript).
MANIFESTO = [
    "Every cook gets a place.",
    "Pick between two things you made,",
    "and your Grub Rank builds itself.",
    "No stars. No sliders.",
    "Just your taste.",
]

FEATURES = [
    ("rank-screen", versus_card, "TabRankFill", "Grub Rank", "This or that?",
     "No stars, no sliders. Quick picks build your Grub Rank, and your top three are your Signature Dishes.", "light"),
    ("kitchen-screen", kitchen_card, "TabKitchenFill", "My Kitchen · Food Bible", "One Dish. Every cook.",
     "Every cook of a Dish in one place. Recipes worth making again live in Food Bible.", "cream"),
    ("pass-screen", pass_card, "TabPassFill", "The Pass", "Save it. Show it off.",
     "Post a cook to The Pass and your Sous Chefs Give Hands 🙌.", "ink"),
]


def home(destination):
    media = slots()
    href, label, note = cta(html.escape(destination, quote=True) if destination else None)
    button = f'<a class="button" href="{href}">{label}</a>'

    if media["hero-screen"]["present"]:
        stage = phone(media["hero-screen"], eager=True)
    else:
        stage = ('<div class="stage-cards">' + preview(versus_card()).replace('class="preview"', 'class="preview front"', 1)
                 + preview(rank_card()).replace('class="preview"', 'class="preview back"', 1) + '</div>')

    lines = "".join(f'<span class="line">{line}</span> ' for line in MANIFESTO).strip()

    steps = []
    for slot, verb, line in STEPS:
        spec = media["photo-" + slot]
        photo = (f'<img class="step-photo" src="/assets/media/{spec["file"]}" width="{spec["width"]}" height="{spec["height"]}" '
                 f'alt="{html.escape(spec["alt"], quote=True)}" loading="lazy" decoding="async">') if spec["present"] else ''
        steps.append(f'<li class="step{" has-photo" if photo else ""}">{photo}<h3>{verb}</h3><p>{line}</p></li>')

    chapters = []
    for slot, card, glyph, name, title, line, tone in FEATURES:
        visual = phone(media[slot]) if media[slot]["present"] else preview(card())
        chapters.append(f'<section class="chapter tone-{tone}" aria-label="{html.escape(name, quote=True)}"><div class="chapter-inner">'
                        f'<div class="chapter-copy reveal"><p class="feature-name">{icon(glyph)}{name}</p><h2>{title}</h2><p>{line}</p></div>'
                        f'<div class="chapter-visual">{visual}</div></div></section>')

    return f'''<section class="hero" aria-labelledby="hero-title">
      <div class="hero-copy">
        <p class="eyebrow">StayGrubby for iPhone</p>
        <h1 id="hero-title">Your food, <em>ranked.</em></h1>
        <p class="lede">Rank everything you cook. Keep the Recipes worth making again. Share the best with friends.</p>
        <div class="cta">{button}<p class="cta-note">{note}</p></div>
      </div>
      <div class="stage">{stage}</div>
    </section>
    <section class="manifesto" aria-label="Why StayGrubby">
      <p>{lines}</p>
    </section>
    <section class="how" aria-labelledby="how-title">
      <h2 id="how-title" class="visually-hidden">How it works</h2>
      <ol class="steps">{"".join(steps)}</ol>
    </section>
    {"".join(chapters)}
    <section class="download" aria-labelledby="download-title">
      <div class="download-inner">
        <h2 id="download-title" class="reveal">Start your Grub Rank.</h2>
        <div class="cta">{button}<p class="cta-note">{note}</p></div>
      </div>
    </section>'''


def missing():
    return [s for s in slots().values() if not s["present"]]
