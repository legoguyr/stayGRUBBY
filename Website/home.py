"""Website V2 single-page home: Hero → How to stay grubby → With friends → Your kitchen → Download → footer.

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
# posts and App Store captions; the page only picks from it. Static copy only: the owner removed the rolling tickers
# (December 18, 2026) and, on January 1, 2027, the Download box's rotating lead-in too. Words on this page never move.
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


# January 1, 2027 refresh (owner request): the social campaign's friends-first story, told with still pictures. Make food
# with your friends, make what your friend made, see how it ranks for each of you, share the Recipe. A tagged friend
# ranks in their own Grub Rank; never promise that you see their score.
# (photo slot, verb, line)
STEPS = [
    ("step-cook", "Cook it.", "Make dinner with a friend and tag them on the cook."),
    ("step-pass", "Pass it.", "Post it to The Pass, Recipe and all, for your friends to see."),
    ("step-make", "Make it.", "Like what a friend made? Make your own version. They get the credit."),
    ("step-rank", "Rank it.", "Which tastes better? Keep picking and find out what you make best."),
]
HERO_LINE = "Fridge empty? Time to"
HOW_LINE = "Cooked together? Rank it together."
FRIENDS_LINE = "What are your friends cooking? Check The Pass."
KITCHEN_LINE = "The cookbook you wrote by cooking."
DOWNLOAD_LINE = "Cook it. Rank it."


# Rows stay half text, half photo + app, mirrored. Panels alternate logo red and cream, like the campaign's feed.
# (screenshot slot, owner photo, fallback card, glyph, name, title, line, #stayGRUBBY line)
FRIENDS = [
    ("remake-screen", "dish-tandoori", pass_card, "TabPassFill", "Make My Version", "They made it. Now you make it.",
     "See a friend’s Dish on The Pass? Grab the Recipe and tap Make My Version. Give Hands 🙌 while you’re there.",
     "Made their Dish? They get the credit."),
    ("tag-screen", "dish-short-rib", tag_card, "TabPassFill", "Cook together", "One dinner. Two opinions.",
     "Tag a Sous Chef 🧑‍🍳 and they get a Ticket to rank it too. Same Dish, each in your own Grub Rank.",
     "Cooked with a friend? Tag a Sous Chef."),
]
KITCHEN = [
    ("rank-screen", "dish-duck", rank_card, "TabRankFill", "Grub Rank", "Which tastes better? You decide.",
     "No stars, no sliders. Pick between two things you made and everything you cook falls into order. Search it or "
     "filter by cuisine.",
     "What’s your best Dish? Your Grub Rank knows."),
    ("recipe-screen", "dish-norma", recipe_card, "TabRankFill", "Recipes", "Your kitchen, not a test kitchen.",
     "Build a Recipe library from the food you actually make. Scale the servings, keep every change and share it with "
     "friends.",
     "Feeding a crowd? Scale the servings."),
]
FEATURES = FRIENDS + KITCHEN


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


# Three simple pictures in the App Store style: a feature line over the top of one app screen.
# (screenshot slot, fallback card, name, title)
TILES = [
    ("paste-screen", paste_card, "Recipe box", "Messy Recipe? Paste it, we’ll format it."),
    ("cooks-screen", rank_card, "Cook Again", "Made it twice? Rank both cooks."),
    ("kitchen-screen", rank_card, "My Kitchen", "Your top three: Signature Dishes."),
]


def rows(media, features):
    return "".join(
        f'<article class="feature reveal"><div class="feature-copy"><p class="feature-name">{icon(glyph)}{name}</p>'
        f'<h3>{title}</h3><p>{line}</p><p class="feature-tag">{stay(riff)}</p></div>'
        f'<div class="feature-visual">{pair(media, shot, dish, card)}</div></article>'
        for shot, dish, card, glyph, name, title, line, riff in features)


def tiles(media):
    return "".join(
        f'<li class="tile reveal"><p class="tile-name">{name}</p><h3>{known(title)}</h3>'
        f'<div class="tile-visual">{phone(media[shot]) if media[shot]["present"] else preview(card())}</div></li>'
        for shot, card, name, title in TILES)


def home(destination):
    media = slots()
    href, label, note = cta(html.escape(destination, quote=True) if destination else None)
    button = f'<a class="button" href="{href}">{label}</a>'
    # After launch the hero carries Apple's badge (one per layout, outside every animation); the closing section
    # keeps the text button because it rises in on scroll and Apple's badge must never animate.
    hero_action = store_badge(href) if is_store(destination) else button

    # Share it, then rank it: two real screens, staggered. A missing one falls back to its example card.
    hero_visual = "".join(phone(media[shot], eager=True) if media[shot]["present"] else preview(card())
                          for shot, card in [("pass-screen", pass_card), ("versus-screen", versus_card)])

    steps = []
    for n, (slot, verb, line) in enumerate(STEPS, 1):
        spec = media[slot]
        photo = (f'<img class="step-photo" src="/assets/media/{spec["file"]}" width="{spec["width"]}" height="{spec["height"]}" '
                 f'alt="{html.escape(spec["alt"], quote=True)}" loading="lazy" decoding="async">') if spec["present"] else ''
        steps.append(f'<li class="step reveal{" has-photo" if photo else ""}">{photo}'
                     f'<h3>{verb}</h3><p>{line}</p></li>')

    # One page-level note names exactly which app screens are still drawn; it disappears once every slot is a screenshot.
    drawn = [name for shot, _, _, _, name, *_ in FEATURES if not media[shot]["present"]]
    drawn += [name for shot, _, name, _ in TILES if not media[shot]["present"]]
    if not all(media[shot]["present"] for shot in ("pass-screen", "versus-screen")):
        drawn.insert(0, "opening")
    listed = ", ".join(drawn[:-1]) + (" and " if len(drawn) > 1 else "") + drawn[-1] if drawn else ""
    note_html = (f'<p class="illustration-note">Illustrative previews: {listed}. The other screens are real '
                 'screenshots, and the photos are real cooks from the #stayGRUBBY kitchen.</p>') if drawn else ''

    return f'''<section class="hero" aria-labelledby="hero-title">
      <div class="hero-copy">
        <p class="eyebrow">Cook it. Pass it. Rank it.</p>
        <h1 id="hero-title">Cook what your <em>friends cook.</em></h1>
        <p class="lede">See what your friends are making, cook your own version and rank which one tastes better.</p>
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
    <section class="features" aria-labelledby="friends-title">
      <h2 id="friends-title" class="section-title reveal">Food’s better with friends.</h2>
      <p class="section-line reveal">{stay(FRIENDS_LINE)}</p>
      {rows(media, FRIENDS)}
    </section>
    <section class="features" aria-labelledby="kitchen-title">
      <h2 id="kitchen-title" class="section-title reveal">Your kitchen. Your rank. Your grub.</h2>
      <p class="section-line reveal">{stay(KITCHEN_LINE)}</p>
      {rows(media, KITCHEN)}
      <ul class="tiles">{tiles(media)}</ul>
    </section>
    {note_html}
    <section class="download" aria-labelledby="download-title">
      <div class="download-inner reveal">
        <p class="eyebrow on-red">{stay(DOWNLOAD_LINE)}</p>
        <h2 id="download-title">Bring your friends.</h2>
        <div class="cta">{button}<p class="cta-note">{note}</p></div>
      </div>
    </section>'''


def missing():
    return [s for s in slots().values() if not s["present"]]
