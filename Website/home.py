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


# Illustrative app cards. They use the owner's real Dish names (December 11, 2026) but invent no scores, dates or
# activity, and are always captioned "Illustrative preview"; a supplied screenshot replaces each one.
def rank_card():
    rows = ["Herb-Crusted Lamb Chops", "Honey-Chili Duck Breast", "Chimichurri Ribeye Sandwich", "Pasta alla Norma"]
    items = "".join(
        f'<li><span class="rank-no">{i}</span><span class="rank-name">{name}'
        + ('<small>Signature Dish</small>' if i <= 3 else '') + '</span></li>'
        for i, name in enumerate(rows, 1))
    return (f'<div class="card example" role="img" aria-label="Illustrative example of a Grub Rank: Herb-Crusted Lamb Chops first, then '
            f'Honey-Chili Duck Breast, Chimichurri Ribeye Sandwich and Pasta alla Norma; the top three are Signature Dishes.">'
            f'<p class="card-head">{icon("TabRankFill")}Grub Rank</p><ol class="rank-list">{items}</ol></div>')


def versus_card():
    return ('<div class="card example versus" role="img" aria-label="Illustrative example of a comparison: Herb-Crusted Lamb Chops or '
            'Honey-Chili Duck Breast. The lamb chops are chosen."><p class="card-title">This or that?</p>'
            '<div class="picks"><p class="pick chosen">Herb-Crusted Lamb Chops<span class="check" aria-hidden="true">✓</span></p>'
            '<p class="or" aria-hidden="true">or</p><p class="pick">Honey-Chili Duck Breast</p></div></div>')


def kitchen_card():
    cooks = ["Butternut Squash Risotto", "Mushroom Risotto"]
    rows = "".join(f'<li><span>{name}</span><span class="cook-tag">Cook {n}</span></li>' for n, name in enumerate(cooks, 1))
    return ('<div class="card example" role="img" aria-label="Illustrative example of a Dish: Risotto with two cooks, Butternut Squash Risotto '
            'and Mushroom Risotto, and a Cook Again button.">'
            '<p class="eyebrow">Dish</p><p class="card-title">Risotto</p><p class="muted">2 cooks</p>'
            f'<ul class="cook-list">{rows}</ul><p class="chip-button">Cook Again</p></div>')


def recipe_card():
    rows = ["1 large eggplant, cubed", "1 lb rigatoni", "28 oz San Marzano tomatoes", "Ricotta salata and basil"]
    items = "".join(f"<li>{row}</li>" for row in rows)
    return ('<div class="card example" role="img" aria-label="Illustrative example of a Recipe in Food Bible: Pasta alla Norma with its '
            'ingredients and a servings control.">'
            f'<p class="card-head">{icon("TabKitchenFill")}Food Bible</p><p class="card-title">Pasta alla Norma</p>'
            '<p class="servings"><span aria-hidden="true">−</span>Serves 4<span aria-hidden="true">+</span></p>'
            '<ul class="cook-list ingredients">' + items + '</ul></div>')


def paste_card():
    return ('<div class="card example paste" role="img" aria-label="Illustrative example of Paste Recipe: pasted recipe text becomes an editable '
            'French Onion Soup draft to review before saving.">'
            '<p class="card-title">Paste Recipe</p><p class="pasted">french onion soup: 6 onions sliced thin, 4 tbsp butter, '
            'cook low 45 min till jammy, splash of sherry, 6 cups beef stock…</p>'
            '<p class="arrow" aria-hidden="true">↓</p>'
            '<div class="recipe-chip"><p class="eyebrow">Draft · review before saving</p><p class="card-title small">French Onion Soup</p>'
            '<p class="muted">Ingredients and steps, ready to edit</p></div></div>')


def pass_card():
    return ('<div class="card example" role="img" aria-label="Illustrative example of a post on The Pass: Chimichurri Ribeye Sandwich with '
            'Give Hands and Make My Version.">'
            f'<p class="card-head">{icon("TabPassFill")}The Pass</p>'
            '<p class="card-title">Chimichurri Ribeye Sandwich</p><p class="muted">Posted to The Pass</p>'
            '<p class="post-actions"><span class="chip-button ghost">🙌 Give Hands</span><span class="chip-button">Make My Version</span></p></div>')


# Branded taglines (owner direction, December 11, 2026): short "___ it." verbs and #stayGRUBBY voice.
# The story: rank your food, find out what you cook best, share it with your Sous Chefs.
STEPS = [
    ("Cook it.", "Log every cook of a Dish, with photos."),
    ("Rank it.", "This or that? Pick between two things you made, and your Grub Rank builds itself."),
    ("Save it.", "Keep the Recipes worth making again in your Food Bible."),
    ("Pass it.", "Want to share your Dish? Post it to The Pass for your Sous Chefs to see."),
]

# (screenshot slot, owner photo slot, fallback card, glyph, name, title, line)
FEATURES = [
    ("rank-screen", "dish-duck", rank_card, "TabRankFill", "Grub Rank", "Rank it. Settle it.",
     "No stars, no sliders. Quick this-or-that picks put everything you cook in order, and your top three become your Signature Dishes. "
     "You'll find out what you really cook best."),
    ("kitchen-screen", "dish-risotto", kitchen_card, "TabKitchenFill", "My Kitchen", "One Dish. Every cook.",
     "Every time you make a Dish lands in one place, so you can see which cook was the best and Cook Again."),
    ("recipe-screen", "dish-norma", recipe_card, "TabKitchenFill", "Food Bible", "Your Recipes. Your Bible.",
     "Keep every Recipe worth making again, scale servings on the fly and see each change in Recipe History."),
    ("paste-screen", "dish-onion-soup", paste_card, "TabKitchenFill", "Paste Recipe", "Paste it. Cook it.",
     "Paste a Recipe from anywhere and StayGrubby turns it into a clean draft. You review it, tweak it and save."),
    ("pass-screen", "dish-ribeye", pass_card, "TabPassFill", "The Pass", "Post it. Pass it. Get Hands.",
     "Post your best cooks to The Pass for your Sous Chefs to see. They Give Hands 🙌, grab your Recipe and Make My Version. #stayGRUBBY"),
]


def photo(spec, eager=False):
    loading = 'fetchpriority="high"' if eager else 'loading="lazy" decoding="async"'
    return (f'<img class="dish-photo" src="/assets/media/{spec["file"]}" width="{spec["width"]}" height="{spec["height"]}" '
            f'alt="{html.escape(spec["alt"], quote=True)}" {loading}>')


def composite(media, shot, dish, card, eager=False):
    """Owner food photo with the app (screenshot, or the captioned example card) floating over it.
    Without the photo it degrades to the plain V2 tinted panel."""
    app = phone(media[shot], eager) if media[shot]["present"] else preview(card())
    if not media[dish]["present"]:
        return f'<div class="feature-visual">{app}</div>'
    return f'<div class="feature-visual has-photo"><div class="photo-frame">{photo(media[dish], eager)}</div><div class="float">{app}</div></div>'


def home(destination):
    media = slots()
    href, label, note = cta(html.escape(destination, quote=True) if destination else None)
    button = f'<a class="button" href="{href}">{label}</a>'

    lead = media["dish-lamb"]
    if lead["present"]:
        hero_visual = (f'<div class="hero-visual has-photo"><div class="photo-frame">{photo(lead, eager=True)}'
                       f'<p class="tag"><span>{html.escape(lead["badge"])}</span>{html.escape(lead["title"])}</p></div>'
                       f'<div class="float">' + (phone(media["hero-screen"]) if media["hero-screen"]["present"] else preview(versus_card()))
                       + '</div></div>')
    else:
        hero_visual = '<div class="hero-visual">' + (phone(media["hero-screen"], eager=True) if media["hero-screen"]["present"]
                                                      else '<div class="stack">' + preview(versus_card()) + '</div>') + '</div>'

    steps = "".join(f'<li class="step reveal"><span class="step-no" aria-hidden="true">0{n}</span><h3>{verb}</h3><p>{line}</p></li>'
                    for n, (verb, line) in enumerate(STEPS, 1))

    features = []
    for shot, dish, card, glyph, name, title, line in FEATURES:
        features.append(f'<article class="feature">{composite(media, shot, dish, card)}<div class="feature-copy reveal">'
                        f'<p class="feature-name">{icon(glyph)}{name}</p><h3>{title}</h3><p>{line}</p></div></article>')

    return f'''<section class="hero" aria-labelledby="hero-title">
      <div class="hero-copy">
        <p class="eyebrow">Cook it. Rank it. Grub it.</p>
        <h1 id="hero-title">Your food, <em>ranked.</em></h1>
        <p class="lede">Rank everything you cook, find out what you make best and share it with your Sous Chefs.</p>
        <div class="cta">{button}<p class="cta-note">{note}</p></div>
      </div>
      {hero_visual}
    </section>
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
