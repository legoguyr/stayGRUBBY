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


# Apple's official black "Download on the App Store" badge (US-UK English), byte-for-byte as Apple serves it on
# developer.apple.com/app-store/marketing/guidelines. Apple's rules: never modify, angle or animate it; at least 40 px
# tall on screen with clear space of a quarter of its height; one badge per layout; credit Apple's trademarks.
BADGE_PATH = "/assets/brand/app-store-badge.svg"
APPLE_CREDIT = ("Apple and the Apple logo are trademarks of Apple Inc., registered in the U.S. and other countries. "
                "App Store is a service mark of Apple Inc., registered in the U.S. and other countries.")


def store_badge(href):
    """The single App Store badge on a layout. Shown only once distribution.json holds the live App Store URL."""
    return (f'<a class="store-badge" href="{href}"><img src="{BADGE_PATH}" alt="Download on the App Store" '
            f'width="120" height="40"></a>')


def is_store(destination):
    return bool(destination and destination.startswith("https://apps.apple.com/"))


def cta(destination):
    """Homepage acquisition from Website/distribution.json; /beta stays available for existing links."""
    if is_store(destination):
        return destination, "Download on the App Store", "Free for iPhone"
    if destination:
        return destination, "Join the Beta", "iPhone beta · via Apple TestFlight"
    return "/beta", "Join the Beta", "iPhone beta"


def phone(spec, eager=False):
    loading = 'fetchpriority="high"' if eager else 'loading="lazy" decoding="async"'
    return (f'<figure class="phone"><img src="/assets/media/{spec["file"]}" width="{spec["width"]}" '
            f'height="{spec["height"]}" alt="{html.escape(spec["alt"], quote=True)}" {loading}></figure>')


def preview(card):
    """Illustrative app card, never a screenshot or a real user's data. One page-level note says so (owner direction,
    December 11, 2026: a single note at the bottom instead of a caption on every card); each card's aria-label says it too."""
    return f'<div class="preview">{card}</div>'


# Illustrative app cards. They use the owner's real Dish names (December 11, 2026) but invent no scores, dates or
# activity; the page's single illustration note covers them, and a supplied screenshot replaces each one.
def rank_card():
    rows = ["Herb-Crusted Lamb Chops", "Honey-Chili Duck Breast", "Chimichurri Ribeye Sandwich", "Pasta alla Norma"]
    items = "".join(
        f'<li><span class="rank-no">{i}</span><span class="rank-name">{name}'
        + ('<small>Signature Dish</small>' if i <= 3 else '') + '</span></li>'
        for i, name in enumerate(rows, 1))
    return (f'<div class="card example" role="img" aria-label="Illustrative example of a Grub Rank showing its Dishes, All Cooks and '
            f'Recipes views: Herb-Crusted Lamb Chops first, then Honey-Chili Duck Breast, Chimichurri Ribeye Sandwich and Pasta alla '
            f'Norma; the top three are Signature Dishes.">'
            f'<p class="card-head">{icon("TabRankFill")}Grub Rank</p>'
            '<p class="segments" aria-hidden="true"><span class="on">Dishes</span><span>All Cooks</span><span>Recipes</span></p>'
            f'<ol class="rank-list">{items}</ol></div>')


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
    return ('<div class="card example" role="img" aria-label="Illustrative example of a Recipe in Grub Rank: Pasta alla Norma, sorted under '
            'Italian, with its ingredients and a servings control.">'
            f'<p class="card-head">{icon("TabRankFill")}Recipes</p><p class="card-title">Pasta alla Norma</p>'
            '<p class="tags" aria-hidden="true"><span>Italian</span></p>'
            '<p class="servings"><span aria-hidden="true">−</span>Serves 4<span aria-hidden="true">+</span></p>'
            '<ul class="cook-list ingredients">' + items + '</ul></div>')


def paste_card():
    # Owner's own example (December 29, 2026): his simple tomato sauce, typed any way, then the Recipe it makes.
    rows = ["1 can San Marzano tomatoes", "1 onion", "3 garlic cloves", "½ can water", "1 basil stem"]
    items = "".join(f"<li>{row}</li>" for row in rows)
    return ('<div class="card example paste" role="img" aria-label="Illustrative example of the Recipe box: a simple tomato sauce typed '
            'any way becomes a formatted Simple Tomato Sauce Recipe with its ingredients and steps in cooking order.">'
            '<p class="card-title">Recipe</p><p class="pasted">simple tomato sauce. 1 can san marzano, 1 onion, 3 garlic, half a can '
            'of water, basil stem. simmer 15 min</p>'
            '<p class="arrow" aria-hidden="true">↓</p>'
            '<div class="recipe-chip"><p class="eyebrow">Recipe added</p><p class="card-title small">Simple Tomato Sauce</p>'
            f'<ul class="cook-list ingredients">{items}</ul><p class="muted">Steps in cooking order</p></div></div>')


def tag_card():
    # Drawn from the Sous Chef's side, so the only name shown is the owner's (marketing rule, December 29, 2026).
    return ('<div class="card example ticket" role="img" aria-label="Illustrative example of a tag Ticket: Chef Guy tagged you in Braised '
            'Short Rib, with a Rank It button to rank it in your own Grub Rank.">'
            '<p class="card-head"><span class="ticket-glyph" aria-hidden="true">🎟️</span>Tickets</p>'
            '<p class="eyebrow">New Ticket</p><p class="card-title">Chef Guy tagged you in Braised Short Rib</p>'
            '<p class="muted">You cooked this together. Rank it in your own Grub Rank.</p>'
            '<p class="post-actions"><span class="chip-button">Rank It</span></p></div>')


def pass_card():
    return ('<div class="card example" role="img" aria-label="Illustrative example of a post on The Pass: @grubwithguy\'s Tandoori Chicken '
            'with Coconut Mint Chutney, scored 8.6, with Give Hands, Make My Version and View Recipe.">'
            f'<p class="card-head">{icon("TabPassFill")}The Pass</p>'
            '<p class="post-author">@grubwithguy</p>'
            '<p class="card-title">Tandoori Chicken with Coconut Mint Chutney</p>'
            '<p class="post-score"><span class="pill">8.6</span><span class="muted">🙌 Give Hands · Comments</span></p>'
            '<p class="post-actions two"><span class="chip-button">Make My Version</span><span class="chip-button ghost">View Recipe</span></p>'
            '</div>')


# Branded taglines (owner direction, December 11, 2026): short "___ it." verbs and #stayGRUBBY voice.
# The story: rank your food, find out what you cook best, share it with your Sous Chefs.
# December 18, 2026: copy tracks the app's current flow (Recipes folded into Grub Rank, the one Recipe box while
# ranking, cook dates from the photo, several cuisines per Dish, shared posts and Recipes public by default).
# #stayGRUBBY lines (owner direction, December 18, 2026): short phrases that always land on the exact brand tag, like
# the lines on the back of a delivery truck. Every line lives in Marketing/stay-grubby-lines.json, shared with social
# posts and App Store captions; the page only picks from it (about 40% short, 60% problem or Dish). Static copy only:
# the owner removed the rolling tickers. The one moving piece is the red Download box's rotating lead-in.
LINES = json.loads((ROOT / "Marketing/stay-grubby-lines.json").read_text())
BRAND_TAG = LINES["tag"]
assert BRAND_TAG == "#stayGRUBBY"


def known(line):
    """A line from the shared file: a short, problem or feature string, or a (lead, dish) pair."""
    if isinstance(line, tuple):
        assert {"lead": line[0], "dish": line[1]} in LINES["dish"], line
    else:
        assert line in LINES["short"] + LINES["problem"] + LINES["feature"], line
    return line


def tag():
    return f'<b class="brand-tag">{BRAND_TAG}</b>'


def stay(line):
    """One brand line: "Lick the spoon. #stayGRUBBY", or with a Dish, "Snow day? #stayGRUBBY with chicken noodle soup." """
    line = known(line)
    if isinstance(line, tuple):
        return f'<span class="stay">{line[0]} {tag()} {line[1]}</span>'
    return f'<span class="stay">{line} {tag()}</span>'


STEPS = [
    ("cook", "Cook it.", "Log every cook of a Dish and tag the Sous Chefs you cooked with. Add a photo and the date fills "
     "itself in.", "Made it twice? Rank both cooks."),
    ("rank", "Rank it.", "Which tastes better? Pick between two things you made, and your Grub Rank builds itself.",
     "Rank it in a tap."),
    ("remember", "Save it.", "Paste or type the Recipe any way you like. We’ll format it and keep it with its Dish.",
     "Lost the Recipe? It’s on the Dish."),
    ("share", "Pass it.", "Post it to The Pass. Your Sous Chefs Give Hands 🙌 and can Make My Version.",
     "Proud of it? Post it to The Pass."),
]
HERO_LINE = "Fridge empty? Time to"
HOW_LINE = "Every cook, saved."
FEATURES_LINE = "Cook what your friends cook."
# The red Download box's rotating lead-in before a fixed #stayGRUBBY: the first shows without motion and is what
# screen readers hear. Short and problem lines only (a Dish line puts the tag mid-sentence).
STAY_ROTATION = ["Cook it. Rank it.", "Takeout again? Nah.", "Lick the spoon.", "Hungry at midnight?", "Garlic."]


def stay_rotator():
    lines = "".join(f'<span>{known(w)}</span>' for w in STAY_ROTATION)
    return (f'<p class="eyebrow on-red stay-rotate"><span class="visually-hidden">{STAY_ROTATION[0]} {BRAND_TAG}</span>'
            f'<span aria-hidden="true"><span class="rotor">{lines}</span> {tag()}</span></p>')


# December 30, 2026 refresh (owner request: bring the site up to the app as it is now, pictures not videos). Real
# iPhone screenshots from the owner's own kitchen fill the hero, Grub Rank and Recipe slots (the same vetted screens as
# the social kit in Marketing/stay-grubby/screens/). Story leads with cooking with friends: make what your friend made,
# see how it ranks for each of you, share Recipes. The ranking question is "Which tastes better?". Feature lines over
# food suggestions (owner, December 29). Rows stay half text, half photo + app, mirrored.
# (screenshot slot, owner photo, fallback card, glyph, name, title, line, #stayGRUBBY line)
FEATURES = [
    ("rank-screen", "dish-duck", rank_card, "TabRankFill", "Grub Rank", "Which tastes better? You decide.",
     "No stars, no sliders. Pick between two things you made and everything you cook falls into order. Your top three are "
     "your Signature Dishes. Flip between Dishes, All Cooks and Recipes, search every cook and filter by cuisine.",
     "What’s your best Dish? Your Grub Rank knows."),
    ("tag-screen", "dish-short-rib", tag_card, "TabPassFill", "Cook together", "Cooked together? Rank it together.",
     "Tag a Sous Chef 🧑‍🍳 on the cook. They get a Ticket and rank it in their own Grub Rank, so you each find out how it "
     "stacks up against everything else you’ve made.",
     "Cooked with a friend? Tag a Sous Chef."),
    ("pass-screen", "dish-tandoori", pass_card, "TabPassFill", "The Pass", "Cook what your friends cook.",
     "The Pass shows what your Sous Chefs are cooking. Give Hands 🙌, grab their Recipe and Make My Version. They get the "
     "credit, and every remake counts toward their Sous Remakes.",
     "Friend’s Dish looks good? Make My Version."),
    ("recipe-screen", "dish-norma", recipe_card, "TabRankFill", "Recipes", "Your kitchen, not a test kitchen.",
     "A Recipe library you build yourself, from the food you actually make. Every Recipe lives with its Dish, cooked or not "
     "yet. Scale the servings, keep every change in Recipe History and share it with your Sous Chefs.",
     "Feeding a crowd? Scale the servings."),
    ("paste-screen", "dish-bolognese", paste_card, "TabRankFill", "One Recipe box", "Paste it. We’ll format it.",
     "Ranking a new Dish? Drop the Recipe in one box, any way you like. Keep ranking while StayGrubby formats it, with the "
     "steps in an efficient cooking order. Edit it anytime.",
     "Messy Recipe? Paste it, we’ll format it."),
]


def dish_photo(spec, eager=False):
    """An owner Dish photo, the same size as its app card's column (symmetric pair)."""
    loading = 'fetchpriority="high"' if eager else 'loading="lazy" decoding="async"'
    return (f'<img class="pair-photo" src="/assets/media/{spec["file"]}" width="{spec["width"]}" height="{spec["height"]}" '
            f'alt="{html.escape(spec["alt"], quote=True)}" {loading}>')


def pair(media, shot, dish, card, eager=False):
    """Owner photo and app screenshot (or illustrative example card) side by side."""
    app = phone(media[shot], eager) if media[shot]["present"] else preview(card())
    photo = dish_photo(media[dish], eager) if dish and media[dish]["present"] else ''
    return (f'<div class="pair{" no-photo" if not photo else ""}">{photo}'
            f'<div class="shot">{app}</div></div>')


def home(destination):
    media = slots()
    href, label, note = cta(html.escape(destination, quote=True) if destination else None)
    button = f'<a class="button" href="{href}">{label}</a>'
    # After launch the hero carries Apple's badge (one per layout, outside every animation); the closing section
    # keeps the text button because it rises in on scroll and Apple's badge must never animate.
    hero_action = store_badge(href) if is_store(destination) else button

    hero_visual = pair(media, "hero-screen", "dish-lamb", versus_card, eager=True)

    steps = []
    for n, (slot, verb, line, riff) in enumerate(STEPS, 1):
        steps.append(f'<li class="step reveal"><span class="step-no" aria-hidden="true">0{n}</span>'
                     f'<h3>{verb}</h3><p>{line}</p><p class="step-tag">{stay(riff)}</p></li>')

    features = []
    for shot, dish, card, glyph, name, title, line, riff in FEATURES:
        features.append(f'<article class="feature reveal"><div class="feature-copy"><p class="feature-name">{icon(glyph)}{name}</p>'
                        f'<h3>{title}</h3><p>{line}</p><p class="feature-tag">{stay(riff)}</p></div><div class="feature-visual">{pair(media, shot, dish, card)}</div></article>')

    # One page-level note names exactly which app screens are still drawn; it disappears once every slot is a screenshot.
    drawn = [name for shot, _, _, _, name, *_ in FEATURES if not media[shot]["present"]]
    if not media["hero-screen"]["present"]:
        drawn.insert(0, "This or that")
    listed = ", ".join(drawn[:-1]) + (" and " if len(drawn) > 1 else "") + drawn[-1] if drawn else ""
    note_html = (f'<p class="illustration-note">The {listed} screens are illustrative previews. The other screens are real '
                 'screenshots, and the photos are real cooks from the #stayGRUBBY kitchen.</p>') if drawn else ''

    return f'''<section class="hero" aria-labelledby="hero-title">
      <div class="hero-copy">
        <p class="eyebrow">Cook it. Rank it. Grub it.</p>
        <h1 id="hero-title">Your food, <em>ranked.</em></h1>
        <p class="lede">Cook with your friends, rank what tastes better and share the Recipes. Find out what you make best.</p>
        <div class="cta">{hero_action}<p class="cta-note">{note}</p></div>
        <p class="hero-line">{stay(HERO_LINE)}</p>
      </div>
      <div class="hero-visual">{hero_visual}</div>
    </section>
    <section class="how" aria-labelledby="how-title">
      <h2 id="how-title" class="section-title reveal">How to stay grubby</h2>
      <p class="section-line reveal">{stay(HOW_LINE)}</p>
      <ol class="steps">{"".join(steps)}</ol>
    </section>
    <section class="features" aria-labelledby="features-title">
      <h2 id="features-title" class="section-title reveal">Your kitchen. Your rank. Your grub.</h2>
      <p class="section-line reveal">{stay(FEATURES_LINE)}</p>
      {"".join(features)}
    </section>
    {note_html}
    <section class="download" aria-labelledby="download-title">
      <div class="download-inner reveal">
        {stay_rotator()}
        <h2 id="download-title">Start your Grub Rank.</h2>
        <div class="cta">{button}<p class="cta-note">{note}</p></div>
      </div>
    </section>'''


def missing():
    return [s for s in slots().values() if not s["present"]]
