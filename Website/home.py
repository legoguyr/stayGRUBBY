"""Website V2 single-page home: Hero → How It Works → Features → Download → footer.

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
        return destination, "Download on the App Store", "Free for iPhone"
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


# Branded taglines (owner direction, December 11, 2026): short "___ it." verbs and #stayGRUBBY voice.
def recipe_card():
    rows = ["2 racks of lamb, frenched", "3 tbsp Dijon mustard", "1 cup panko", "2 tbsp chopped rosemary and thyme"]
    items = "".join(f"<li>{row}</li>" for row in rows)
    return ('<div class="card example" role="img" aria-label="Illustrative example of a Recipe in Food Bible: Herb-Crusted Rack of Lamb, '
            'serves 4, 1 hour, with its ingredients.">'
            f'<p class="card-head">{icon("TabKitchenFill")}Food Bible</p><p class="card-title">Herb-Crusted Rack of Lamb</p>'
            '<p class="muted">Serves 4 · 1 hr</p><ul class="cook-list ingredients">' + items + '</ul></div>')


def paste_card():
    return ('<div class="card example paste" role="img" aria-label="Illustrative example of Paste Recipe: pasted recipe text becomes an editable '
            'Recipe draft with a title, servings and ingredients.">'
            '<p class="card-title">Paste Recipe</p><p class="pasted">french onion soup — 6 onions sliced thin, 4 tbsp butter, '
            'cook low 45 min till jammy, splash of sherry, 6 cups beef stock…</p>'
            '<p class="arrow" aria-hidden="true">↓</p>'
            '<div class="recipe-chip"><p class="eyebrow">Draft · review before saving</p><p class="card-title small">French Onion Soup</p>'
            '<p class="muted">Serves 6 · 6 ingredients · 5 steps</p></div></div>')


# Branded taglines (owner direction, December 11, 2026): short "___ it." verbs and #stayGRUBBY voice.
# The story: rank your food, find out what you cook best, share it with your Sous Chefs.
STEPS = [
    ("Cook it.", "Log every cook of a Dish, with photos."),
    ("Rank it.", "This or that? Pick between two things you made, and your Grub Rank builds itself."),
    ("Save it.", "Keep the Recipes worth making again in your Food Bible."),
    ("Pass it.", "Want to share your Dish? Post it to The Pass for your Sous Chefs to see."),
]

FEATURES = [
    ("rank-screen", rank_card, "TabRankFill", "Grub Rank", "Rank it. Settle it.",
     "No stars, no sliders. Quick this-or-that picks put everything you cook in order, and your top three become your Signature Dishes. "
     "You'll find out what you really cook best."),
    ("kitchen-screen", kitchen_card, "TabKitchenFill", "My Kitchen", "One Dish. Every cook.",
     "Every time you make a Dish lands in one place, so you can see which cook was the best and Cook Again."),
    ("recipe-screen", recipe_card, "TabKitchenFill", "Food Bible", "Your Recipes. Your Bible.",
     "Keep every Recipe worth making again, scale servings on the fly and see each change in Recipe History."),
    ("paste-screen", paste_card, "TabKitchenFill", "Paste Recipe", "Paste it. Cook it.",
     "Paste a Recipe from anywhere and StayGrubby turns it into a clean draft. You review it, tweak it and save."),
    ("pass-screen", pass_card, "TabPassFill", "The Pass", "Post it. Pass it. Get Hands.",
     "Post your best cooks to The Pass for your Sous Chefs to see. They Give Hands 🙌, grab your Recipe and Make My Version. #stayGRUBBY"),
]


def home(destination):
    media = slots()
    href, label, note = cta(html.escape(destination, quote=True) if destination else None)
    button = f'<a class="button" href="{href}">{label}</a>'

    lead = media["dish-lamb"]
    if media["hero-screen"]["present"]:
        hero_visual = phone(media["hero-screen"], eager=True)
    elif lead["present"]:
        # Food first: the owner's #1 Dish fills the red stage.
        hero_visual = (f'<figure class="hero-photo"><img src="/assets/media/{lead["file"]}" width="{lead["width"]}" height="{lead["height"]}" '
                       f'alt="{html.escape(lead["alt"], quote=True)}" fetchpriority="high"><figcaption><span>{html.escape(lead["badge"])}</span>'
                       f'{html.escape(lead["title"])}</figcaption></figure>')
    else:
        hero_visual = '<div class="stack">' + preview(versus_card()) + '</div>'


    steps = "".join(f'<li class="step reveal"><span class="step-no" aria-hidden="true">0{n}</span><h3>{verb}</h3><p>{line}</p></li>'
                    for n, (verb, line) in enumerate(STEPS, 1))

    # The owner's own Dishes, only the photos that were supplied; no section at all without them.
    hero_is_lead = lead["present"] and not media["hero-screen"]["present"]
    dishes = [spec for spec in media.values() if spec["kind"] == "photo" and spec["present"] and not (hero_is_lead and spec is lead)]
    gallery = ''
    if dishes:
        tiles = "".join(
            f'<li class="dish-tile"><img src="/assets/media/{spec["file"]}" width="{spec["width"]}" height="{spec["height"]}" '
            f'alt="{html.escape(spec["alt"], quote=True)}" loading="lazy" decoding="async"><p>'
            + (f'<small>{html.escape(spec["badge"])}</small>' if spec.get("badge") else '') + f'{html.escape(spec["title"])}</p></li>'
            for spec in dishes)
        gallery = (f'<section class="dishes" aria-labelledby="dishes-title"><h2 id="dishes-title" class="section-title reveal">'
                   f'Cooked, ranked and Passed.</h2><p class="section-lede">Real Dishes from the kitchen behind #stayGRUBBY.</p>'
                   f'<ul class="dish-strip">{tiles}</ul></section>')

    features = []
    for slot, card, glyph, name, title, line in FEATURES:
        visual = phone(media[slot]) if media[slot]["present"] else preview(card())
        features.append(f'<article class="feature reveal"><div class="feature-visual">{visual}</div><div class="feature-copy">'
                        f'<p class="feature-name">{icon(glyph)}{name}</p><h3>{title}</h3><p>{line}</p></div></article>')

    return f'''<section class="hero" aria-labelledby="hero-title">
      <div class="hero-copy">
        <p class="eyebrow">Cook it. Rank it. Grub it.</p>
        <h1 id="hero-title">Your food, <em>ranked.</em></h1>
        <p class="lede">Rank everything you cook, find out what you make best and share it with your Sous Chefs.</p>
        <div class="cta">{button}<p class="cta-note">{note}</p></div>
      </div>
      <div class="hero-visual">{hero_visual}</div>
    </section>
    {gallery}
    <section class="how" aria-labelledby="how-title">
      <h2 id="how-title" class="section-title reveal">How to stay grubby</h2>
      <ol class="steps">{steps}</ol>
    </section>
    <section class="features" aria-labelledby="features-title">
      <h2 id="features-title" class="section-title reveal">Your kitchen. Your rank. Your grub.</h2>
      {"".join(features)}
    </section>
    <section class="download" aria-labelledby="download-title">
      <div class="download-inner reveal">
        <p class="eyebrow on-red">#stayGRUBBY</p>
        <h2 id="download-title">Start your Grub Rank.</h2>
        <div class="cta">{button}<p class="cta-note">{note}</p></div>
      </div>
    </section>'''


def missing():
    return [s for s in slots().values() if not s["present"]]
