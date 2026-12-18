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
    return ('<div class="card example paste" role="img" aria-label="Illustrative example of the Recipe box: French onion soup typed any way '
            'becomes a formatted French Onion Soup Recipe with its steps in cooking order.">'
            '<p class="card-title">Recipe</p><p class="pasted">french onion soup: 6 onions sliced thin, 4 tbsp butter, '
            'cook low 45 min till jammy, splash of sherry, 6 cups beef stock…</p>'
            '<p class="arrow" aria-hidden="true">↓</p>'
            '<div class="recipe-chip"><p class="eyebrow">Recipe added</p><p class="card-title small">French Onion Soup</p>'
            '<p class="muted">Ingredients, and steps in cooking order</p></div></div>')


def pass_card():
    return ('<div class="card example" role="img" aria-label="Illustrative example of a post on The Pass: Chimichurri Ribeye Sandwich with '
            'Give Hands and Make My Version.">'
            f'<p class="card-head">{icon("TabPassFill")}The Pass</p>'
            '<p class="card-title">Chimichurri Ribeye Sandwich</p><p class="muted">Posted to The Pass</p>'
            '<p class="post-actions"><span class="chip-button ghost">🙌 Give Hands</span><span class="chip-button">Make My Version</span></p></div>')


# Branded taglines (owner direction, December 11, 2026): short "___ it." verbs and #stayGRUBBY voice.
# The story: rank your food, find out what you cook best, share it with your Sous Chefs.
# December 18, 2026: copy tracks the app's current flow (Recipes folded into Grub Rank, the one Recipe box while
# ranking, cook dates from the photo, several cuisines per Dish, shared posts and Recipes public by default).
STEPS = [
    ("cook", "Cook it.", "Log every cook of a Dish. Add a photo and the cook date fills itself in.", "Get your hands dirty."),
    ("rank", "Rank it.", "This or that? Pick between two things you made, and your Grub Rank builds itself.", "Best bite wins."),
    ("remember", "Save it.", "Paste or type the Recipe any way you like. We’ll format it and keep it in Grub Rank.", "Save the sauce."),
    ("share", "Pass it.", "Post it to The Pass for your Sous Chefs, or share the link with anyone on StayGrubby.", "Pass the plate."),
]

# #stayGRUBBY lines (owner direction, December 18, 2026): like the endless "prime" lines on the back of a delivery
# truck, a short pun or phrase always lands on the brand. The hashtag itself never changes: every line ends with
# exactly "#stayGRUBBY" (BRAND_TAG), never a #stay___ variant.
BRAND_TAG = "#stayGRUBBY"
STAY_LINES = ["Sauce first.", "Leftovers? Still", "Butter makes it better.", "Lick the spoon.", "Seconds, please.", "Crispy edges only.",
              "Rank it. Plate it.", "Taste as you go.", "Extra garlic.", "Keep calm and", "Clean plate club.", "Born to"]
STAY_LINES_ALT = ["Rise and dine.", "Wash up later.", "Burnt bits are flavor.", "Salt to taste.", "Messy kitchen, full heart.", "Make it again.",
                  "Don’t skip the crust.", "Stay hungry.", "Brown the butter.", "Sous Chefs who", "Dinner, ranked.", "Eat well,"]
# Problem → answer lines (owner direction, December 18, 2026, "like the fridge one"): something happens, and
# #stayGRUBBY is the reason or the fix. They get their own red band between How to stay grubby and the features.
STAY_ACTION_LINES = ["Fridge empty? Time to", "Fridge full? Time to", "Long day? Cook it off.", "Takeout again? Nah.",
                     "Can’t decide what’s for dinner?", "Leftovers? Remix them.", "Hungry at midnight?", "Rainy day? Soup.",
                     "Burnt it? Try again.", "Nailed it? Rank it.", "Forgot how you made it? Not anymore.", "Guests coming over?",
                     "Payday? Steak.", "Broke? Pasta.", "Friends want the Recipe? Pass it.", "Bored of the same five dinners?",
                     "Remember to", "Eat this to", "Too tired to cook? Cook anyway.", "Craving something?"]
# Dish lines (owner direction, December 18, 2026: "don't know what's for dinner? how about #staygrubby with linguine
# puttanesca"): the problem, then #stayGRUBBY with a real Dish. Interleaved with the problem lines in the red band.
STAY_DISH_LINES = [("Don’t know what’s for dinner? How about", "with linguine puttanesca."), ("Snow day?", "with chicken noodle soup."),
                   ("Date night in?", "with steak frites."), ("Cold out?", "with French onion soup."), ("Lazy Sunday?", "with short rib ragù."),
                   ("Rough morning?", "with shakshuka."), ("Leftover rice?", "with fried rice."), ("Movie night?", "with smash burgers."),
                   ("Overripe bananas?", "with banana bread."), ("Can’t sleep?", "with a grilled cheese."), ("Taco Tuesday?", "with carnitas."),
                   ("Eggplant on sale?", "with pasta alla Norma."), ("Brunch crew coming?", "with lemon ricotta pancakes."),
                   ("Too hot to cook?", "with cold sesame noodles."), ("Fancy night?", "with seared duck breast."), ("Big game?", "with wings.")]
STAY_PROBLEM_LINES = [x for pair in zip(STAY_ACTION_LINES, STAY_DISH_LINES) for x in pair] + STAY_ACTION_LINES[len(STAY_DISH_LINES):]
# The download band's rotating lead-in: the first one is what shows without motion and what screen readers hear.
STAY_ROTATION = ["Fridge empty? Time to", "Long day?", "Takeout again? Nah.", "Hungry at midnight?", "Sauce first."]


def tag():
    return f'<b class="brand-tag">{BRAND_TAG}</b>'


def stay(line):
    """One brand line: a short pun or phrase, then #stayGRUBBY exactly as the brand spells it. A (lead, dish) pair
    puts the tag in the middle: "Snow day? #stayGRUBBY with chicken noodle soup." """
    if isinstance(line, tuple):
        return f'<span class="stay">{line[0]} {tag()} {line[1]}</span>'
    return f'<span class="stay">{line} {tag()}</span>'


def stay_band(lines, tone="dark", reverse=False):
    """A decorative ticker of #stayGRUBBY lines. One static, cropped line by default; it scrolls only when motion is
    welcome. The second copy exists only to make the loop seamless, so the whole band is hidden from assistive technology."""
    run = "".join(f"<li>{stay(w)}</li>" for w in lines)
    return (f'<div class="stay-band {tone}{" reverse" if reverse else ""}" aria-hidden="true">'
            f'<ul class="stay-track"><li class="stay-run"><ul>{run}</ul></li><li class="stay-run copy"><ul>{run}</ul></li></ul></div>')


def stay_rotator():
    lines = "".join(f'<span>{w}</span>' for w in STAY_ROTATION)
    return (f'<p class="eyebrow on-red stay-rotate"><span class="visually-hidden">{STAY_ROTATION[0]} {BRAND_TAG}</span>'
            f'<span aria-hidden="true"><span class="rotor">{lines}</span> {tag()}</span></p>')

# (screenshot slot, owner photo, fallback card, glyph, name, title, line, two screenshot callouts, #stayGRUBBY line)
FEATURES = [
    ("rank-screen", "dish-duck", rank_card, "TabRankFill", "Grub Rank", "Rank it. Settle it.",
     "No stars, no sliders. Quick this-or-that picks put everything you cook in order, and your top three become your Signature "
     "Dishes. Flip between Dishes, All Cooks and Recipes, and filter by cuisine.",
     ("Quick this-or-that picks", "Top 3 = Signature Dishes"), "Top three, still"),
    ("recipe-screen", "dish-norma", recipe_card, "TabRankFill", "Recipes", "Your Recipes. Right in your Grub Rank.",
     "Every Recipe lives with its Dish, cooked or not yet. A Dish can sit under more than one cuisine, sorted for you. "
     "Scale servings on the fly and see each change in Recipe History.",
     ("Scale servings on the fly", "Every change in Recipe History"), "Write it down."),
    ("paste-screen", "dish-onion-soup", paste_card, "TabRankFill", "One Recipe box", "Paste it. We’ll format it.",
     "Ranking a new Dish? Drop the Recipe in one box, any way you like. Keep ranking while StayGrubby formats it, with the steps "
     "in an efficient cooking order. Edit it anytime.",
     ("Paste or type anything", "Steps in cooking order"), "Paste it. Plate it."),
    ("pass-screen", "dish-ribeye", pass_card, "TabPassFill", "The Pass", "Post it. Pass it. Get Hands.",
     "Post your best cooks to The Pass for your Sous Chefs. They Give Hands 🙌 and can Make My Version. Shared posts and "
     "Recipes are public by default, so anyone on StayGrubby you send a link to can see them.",
     ("Sous Chefs Give Hands 🙌", "Make My Version"), "Hands up."),
]


def dish_photo(spec, eager=False):
    """An owner Dish photo, the same size as its app card's column (symmetric pair)."""
    loading = 'fetchpriority="high"' if eager else 'loading="lazy" decoding="async"'
    return (f'<img class="pair-photo" src="/assets/media/{spec["file"]}" width="{spec["width"]}" height="{spec["height"]}" '
            f'alt="{html.escape(spec["alt"], quote=True)}" {loading}>')


def pair(media, shot, dish, card, callouts, eager=False):
    """Owner photo and app screenshot (or captioned example card) side by side, with callout labels on the app."""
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

    hero_visual = pair(media, "hero-screen", "dish-lamb", versus_card, ("Tap the better cook",), eager=True)

    steps = []
    for n, (slot, verb, line, riff) in enumerate(STEPS, 1):
        steps.append(f'<li class="step reveal"><span class="step-no" aria-hidden="true">0{n}</span>'
                     f'<h3>{verb}</h3><p>{line}</p><p class="step-tag">{stay(riff)}</p></li>')

    features = []
    for shot, dish, card, glyph, name, title, line, callouts, riff in FEATURES:
        features.append(f'<article class="feature reveal"><div class="feature-copy"><p class="feature-name">{icon(glyph)}{name}</p>'
                        f'<h3>{title}</h3><p>{line}</p><p class="feature-tag">{stay(riff)}</p></div><div class="feature-visual">{pair(media, shot, dish, card, callouts)}</div></article>')

    illustrated = not all(media[n]["present"] for n in ["hero-screen", "rank-screen", "recipe-screen", "paste-screen", "pass-screen"])
    note_html = ('<p class="illustration-note">App screens shown are illustrative previews. Dish photos are real cooks from the '
                 '#stayGRUBBY kitchen.</p>') if illustrated else ''

    return f'''<section class="hero" aria-labelledby="hero-title">
      <div class="hero-copy">
        <p class="eyebrow">Cook it. Rank it. Grub it.</p>
        <h1 id="hero-title">Your food, <em>ranked.</em></h1>
        <p class="lede">Rank everything you cook, find out what you make best and share it with your Sous Chefs.</p>
        <div class="cta">{hero_action}<p class="cta-note">{note}</p></div>
      </div>
      <div class="hero-visual">{hero_visual}</div>
    </section>
    {stay_band(STAY_LINES)}
    <section class="how" aria-labelledby="how-title">
      <h2 id="how-title" class="section-title reveal">How to stay grubby</h2>
      <ol class="steps">{"".join(steps)}</ol>
    </section>
    {stay_band(STAY_PROBLEM_LINES, "red", reverse=True)}
    <section class="features" aria-labelledby="features-title">
      <h2 id="features-title" class="section-title reveal">Your kitchen. Your rank. Your grub.</h2>
      {"".join(features)}
    </section>
    {note_html}
    {stay_band(STAY_LINES_ALT, "light", reverse=True)}
    <section class="download" aria-labelledby="download-title">
      <div class="download-inner reveal">
        {stay_rotator()}
        <h2 id="download-title">Start your Grub Rank.</h2>
        <div class="cta">{button}<p class="cta-note">{note}</p></div>
      </div>
    </section>'''


def missing():
    return [s for s in slots().values() if not s["present"]]
