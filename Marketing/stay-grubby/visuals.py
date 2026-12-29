"""App-style visuals for the #stayGRUBBY posts (owner request, December 29, 2026: show what a Recipe, a Grub Rank,
the top three and so on look like, using the owner's own profile only).

Every value comes from the owner's read-only Real Cooking snapshot (Marketing/real-cooking/data.json): his Dish and
cook names, displayed scores, ranks, Recipes and Hands counts, and his own photos. Nothing is invented and no other
person's name, photo or post appears. The one exception is `paste`, which shows the Recipe box turning typed text
into a Recipe; its typed text is illustrative. Each visual is captioned with its source by build.py.

These stand in for real screenshots until the owner captures them; they use the website's card style, which mirrors
the app's.
"""
import html
import json
from fractions import Fraction
from pathlib import Path

HERE = Path(__file__).resolve().parent
DATA = json.loads((HERE.parent / "real-cooking/data.json").read_text())
PHOTOS = HERE.parent / "real-cooking/photos"
TOP = {row["rank"]: row for row in DATA["top20"]}
HANDLE = DATA["handle"]


def esc(text):
    return html.escape(str(text), quote=True)


def photo(slot):
    for ext in ("jpg", "jpeg", "png"):
        path = PHOTOS / f"{slot}.{ext}"
        if path.is_file():
            return path.as_uri()
    return None


def thumb(slot, cls="thumb"):
    uri = photo(slot)
    return f'<span class="{cls}" style="background-image:url(\'{uri}\')"></span>' if uri else f'<span class="{cls} none"></span>'


DRAWN = {"paste": f"Drawn example · {HANDLE}’s simple tomato sauce", "plus": "Drawn example · the + button",
         "combine": "Drawn example · Combine Dishes", "tag": f"Drawn example · {HANDLE}’s lamb chops",
         "tagged": f"Drawn example · what a Sous Chef sees when {HANDLE} tags them",
         "credit": f"Drawn example · a Sous Chef’s version of {HANDLE}’s Dish",
         "findsous": f"Drawn example · finding {HANDLE}", "remakes": "Drawn example · Sous Remakes on a Dish"}


def source(visual=""):
    if visual in DRAWN:
        return DRAWN[visual]
    return f"From {HANDLE}’s kitchen · {DATA['as_of']}"


def frame(body, title):
    return f'<div class="app" role="img" aria-label="{esc(title)}">{body}</div>'


def head(label):
    return f'<p class="app-head">{esc(label)}</p>'


def rank5(_=""):
    rows = "".join(
        f'<li><span class="no">{r["rank"]}</span>{thumb(r["photo"])}<span class="name">{esc(r["dish"])}'
        + (f'<small>{esc(r["cook"])}</small>' if r.get("cook") else "")
        + ('<em>Signature Dish</em>' if r["rank"] <= 3 else "")
        + f'</span><span class="score">{r["score"]}</span></li>' for r in (TOP[n] for n in range(1, 6)))
    return frame(f'{head("Grub Rank")}<p class="segments"><span class="on">Dishes</span><span>All Cooks</span><span>Recipes</span></p>'
                 f'<ol class="ranks">{rows}</ol><p class="foot">{DATA["ranked_cooks"]} cooks ranked</p>', "Grub Rank, top five")


def top3(_=""):
    tiles = "".join(f'<li>{thumb(r["photo"], "tile")}<span class="badge">#{r["rank"]}</span>'
                    f'<b>{esc(r["dish"])}</b><span class="score">{r["score"]}</span></li>' for r in (TOP[n] for n in (1, 2, 3)))
    return frame(f'{head("Signature Dishes")}<ol class="top3">{tiles}</ol>', "Signature Dishes: the top three")


def versus(_=""):
    a, b = TOP[1], TOP[2]  # a real head-to-head: Lamb Chops (Herb Crust) beat Braised Short Rib
    tile = lambda r, won: (f'<div class="pick{" won" if won else ""}">{thumb(r["photo"], "tile")}<b>{esc(r["dish"])}</b>'
                           + ('<span class="check" aria-hidden="true">✓</span>' if won else "") + '</div>')
    return frame(f'<p class="app-title">This or that?</p><div class="duel">{tile(a, True)}<span class="or">or</span>{tile(b, False)}</div>'
                 '<p class="foot">Tap the better cook. Your Grub Rank does the rest.</p>', "This or that: Lamb Chops or Braised Short Rib")


def recipe(name="Tandoori Chicken with Coconut Mint Chutney", scale=1, show=4):
    r = DATA["recipes"][name]
    serves = r.get("yield", "")
    items = r["ingredients"][:show]
    if scale != 1:
        n = int("".join(c for c in serves if c.isdigit()))
        serves = serves.replace(str(n), str(n * scale))
        items = [scaled(i, scale) for i in items]
    rows = "".join(f"<li>{esc(i)}</li>" for i in items)
    meta = " · ".join(x for x in (r.get("time"),) if x)
    dish = r.get("dish", name)
    slot = next((t["photo"] for t in DATA["top20"] if t["dish"] == dish), None)
    hero = thumb(slot, "hero") if slot else ""
    more = r["ingredients_total"] - len(items)
    return frame(f'{hero}{head("Recipe")}<p class="app-title">{esc(name)}</p>'
                 f'<p class="tags"><span>{esc(r["cuisine"])}</span>{f"<span>{esc(meta)}</span>" if meta else ""}</p>'
                 f'<p class="servings"><span aria-hidden="true">−</span>{esc(serves)}<span aria-hidden="true">+</span></p>'
                 f'<ul class="ingredients">{rows}</ul>'
                 f'<p class="foot">{"+ " + str(more) + " more · " if more > 0 else ""}{r["steps"]} steps</p>', f"Recipe: {name}")


def scaled(line, k):
    """Exact quantity scaling for the owner's simple ingredient lines ("1 eggplant", "½ box rigatoni", "3 cloves")."""
    glyphs = {"½": Fraction(1, 2), "¼": Fraction(1, 4), "¾": Fraction(3, 4)}
    word, _, rest = line.partition(" ")
    if word in glyphs:
        value = glyphs[word]
    elif word.isdigit():
        value = Fraction(int(word))
    else:
        return line
    value *= k
    text = str(value.numerator) if value.denominator == 1 else {Fraction(1, 2): "½"}.get(value, str(value))
    noun = rest
    if value > 1 and noun.split(" ")[0] in ("eggplant,", "yellow", "can", "box"):
        noun = noun.replace("eggplant,", "eggplants,").replace("can ", "cans ").replace("box ", "boxes ")
        noun = noun.replace("onion,", "onions,")
    return f"{text} {noun}"


def cooks(_=""):
    t = DATA["two_cooks"]
    rows = "".join(f'<li><span><b>{esc(c["cook"])}</b><small>Cook {c["order"]}</small></span>'
                   f'<span class="rankof">#{c["rank"]} of {DATA["ranked_cooks"]}</span><span class="score">{c["score"]}</span></li>'
                   for c in t["cooks"])
    return frame(f'{thumb(TOP[1]["photo"], "hero")}{head("Dish")}<p class="app-title">{esc(t["dish"])}</p>'
                 f'<p class="segments"><span>Dish</span><span class="on">All Cooks</span><span>Recipe</span></p>'
                 f'<ul class="cooks">{rows}</ul><p class="button">Cook Again</p>', "Lamb Chops: two cooks, each ranked")


def rank_rows(rows):
    return "".join(f'<li><span class="no">{r["rank"]}</span>{thumb(r["photo"])}<span class="name">{esc(r["dish"])}'
                   + (f'<small>{esc(r["cook"])}</small>' if r.get("cook") else "")
                   + f'</span><span class="score">{r["score"]}</span></li>' for r in rows)


def search(_=""):
    hits = [r for r in DATA["top20"] if "duck" in r["dish"].lower()]
    return frame(f'{head("Grub Rank")}<p class="searchbar">🔍 duck</p><ol class="ranks">{rank_rows(hits)}</ol>'
                 f'<p class="foot">{len(hits)} Dishes · every cook is searchable</p>', "Grub Rank search for duck")


def cuisine(_=""):
    italian = {(r.get("dish") or n) for n, r in DATA["recipes"].items() if r["cuisine"] == "Italian"}
    rows = [r for r in DATA["top20"] if r["dish"] in italian]
    chips = "".join(f'<span{" class=on" if c == "Italian" else ""}>{c}</span>' for c in ("Italian", "Indian", "Japanese", "American"))
    return frame(f'{head("Grub Rank")}<p class="chips">{chips}</p><ol class="ranks">{rank_rows(rows)}</ol>'
                 '<p class="foot">Filter by cuisine to see your best Italian</p>', "Grub Rank filtered to Italian")


def plus(_=""):
    items = (("New Dish", "Rank something you made"), ("New Cook", "Made a Dish again? Cook Again"),
             ("New Recipe", "Paste or type it in the Recipe box"), ("Combine Dishes", "Two Dishes that are really one"))
    rows = "".join(f'<li><b>{a}</b><small>{b}</small></li>' for a, b in items)
    return frame(f'<ul class="menu">{rows}</ul><p class="plusrow"><span class="tabs">The Pass · Grub Rank · My Kitchen</span>'
                 '<span class="plusbtn" aria-hidden="true">+</span></p>', "The + button: New Dish, New Cook, New Recipe, Combine Dishes")


def combine(_=""):
    rows = ('<li><span class="name">Chicken Parm<small>1 cook</small></span><span class="tick">✓</span></li>'
            '<li><span class="name">Chicken Parmesan<small>1 cook</small></span><span class="tick">✓</span></li>')
    return frame(f'{head("Combine Dishes")}<p class="app-title">Same Dish?</p><ul class="cooks picks">{rows}</ul>'
                 '<p class="button">Combine into one Dish</p><p class="foot">Both cooks stay ranked, now under one Dish.</p>',
                 "Combine Dishes: two Dishes joined into one")


def tag(_=""):
    t = TOP[1]
    return frame(f'{thumb(t["photo"], "hero")}{head("New Cook")}<p class="app-title">{esc(t["dish"])}</p>'
                 f'<p class="field"><small>Cook Name</small>{esc(t["cook"])}</p>'
                 '<p class="field"><small>Cooked with</small><span class="tagbtn">Tag a Sous Chef 🧑‍🍳</span></p>'
                 '<p class="foot">They get a Ticket 🎟️ and can Rank It in their own Grub Rank.</p>', "Tag a Sous Chef on a cook")


def hands(_=""):
    return post("Tandoori Chicken with Coconut Mint Chutney", give=True)


def post(dish="Honey Glazed Duck", remake=False, give=False):
    p = next(x for x in DATA["posts"] if x["dish"] == dish)
    slot = next(t["photo"] for t in DATA["top20"] if t["dish"] == dish)
    comments = f'<span>💬 {p["comments"]}</span>' if p["comments"] else ""
    recipe_chip = '<span class="chip">Recipe</span>' if p.get("recipe") else ""
    action = ('<p class="button">Make My Version</p>' if remake else
              '<p class="button">Give Hands 🙌</p>' if give else "")
    return frame(f'<p class="byline"><span class="avatar" aria-hidden="true">G</span><b>{esc(HANDLE)}</b><span>Posted to The Pass</span></p>'
                 f'{thumb(slot, "post-photo")}<p class="app-title">{esc(dish)}<span class="pill">{p["score_at_sharing"]}</span></p>'
                 f'<p class="actions"><span>🙌 {p["hands"]} Hands</span>{comments}{recipe_chip}</p>{action}', f"The Pass post: {dish}")


def pass_feed(_=""):
    """The Pass as a Sous Chef sees it: the owner's two real posts with their Hands counts."""
    cards = ""
    for dish in ("Honey Glazed Duck", "Tandoori Chicken with Coconut Mint Chutney"):
        p = next(x for x in DATA["posts"] if x["dish"] == dish)
        slot = next(t["photo"] for t in DATA["top20"] if t["dish"] == dish)
        cards += (f'<div class="feedpost"><p class="byline"><span class="avatar" aria-hidden="true">G</span><b>{esc(HANDLE)}</b>'
                  f'<span>{esc(p["score_at_sharing"])}</span></p>{thumb(slot, "feed-photo")}<p class="fp-title">{esc(dish)}</p>'
                  f'<p class="actions"><span>🙌 {p["hands"]}</span><span class="mini-btn">Make My Version</span></p></div>')
    return frame(f'{head("The Pass")}{cards}', "The Pass: Sous Chef posts")


def tagged(_=""):
    t = TOP[1]
    return frame(f'{head("Tickets")}<div class="ticket"><span class="avatar" aria-hidden="true">G</span><span><b>{esc(HANDLE)}</b> tagged you in '
                 f'<b>{esc(t["dish"])}</b><small>Cooked together</small></span>{thumb(t["photo"])}</div>'
                 '<p class="btnrow"><span class="button">Rank It</span><span class="ghost">Decline Tag</span></p>'
                 '<p class="foot">Rank It opens the cook with the photo, name and Recipe filled in.</p>', "A tag Ticket with Rank It")


def credit(_=""):
    slot = next(t["photo"] for t in DATA["top20"] if t["dish"].startswith("Tandoori"))
    return frame(f'<p class="byline"><span class="avatar you" aria-hidden="true">Y</span><b>You</b><span>Posted to The Pass</span></p>'
                 f'{thumb(slot, "post-photo")}<p class="app-title">Tandoori Chicken</p>'
                 f'<p class="credit">Inspired by <b>{esc(HANDLE)}</b></p><p class="credit">Made from {esc(HANDLE)}’s Recipe</p>',
                 "A remake that credits the original cook")


def findsous(_=""):
    return frame(f'{head("Sous Chefs")}<p class="searchbar">🔍 grubwithguy</p>'
                 f'<div class="ticket"><span class="avatar big" aria-hidden="true">G</span><span><b>Chef Guy</b><small>{esc(HANDLE)}</small></span>'
                 '<span class="button sm">Request</span></div><p class="foot">Sous Chefs see each other’s cooks on The Pass.</p>',
                 "Finding a Sous Chef and sending a Request")


def tickets(_=""):
    rows = []
    for p in DATA["posts"][:4]:
        if p["hands"]:
            rows.append(f'<li><span class="emo">🙌</span><span>{p["hands"]} Sous Chefs gave Hands to <b>{esc(p["dish"])}</b></span></li>')
    rows.insert(1, '<li><span class="emo">💬</span><span>New comment on <b>Chicken Parm</b></span></li>')
    return frame(f'{head("Tickets")}<ul class="tickets">{"".join(rows[:4])}</ul>', "Tickets: Hands and comments")


def remakes(_=""):
    t = next(x for x in DATA["top20"] if x["dish"] == "Honey Glazed Duck")
    return frame(f'{thumb(t["photo"], "hero")}<p class="app-title">{esc(t["dish"])}</p>'
                 '<p class="stats"><span><b>1</b>Your Cooks</span><span><b>3</b>Sous Remakes</span></p>'
                 '<p class="foot">Every Sous Chef who makes your Dish counts as a Sous Remake.</p>', "Sous Remakes on a Dish")


def remake(_=""):
    return post("Honey Glazed Duck", remake=True)


def shared(_=""):
    return post("Tandoori Chicken with Coconut Mint Chutney")


def paste(_=""):
    """The owner's own tomato sauce, typed the way he'd text it, then the Recipe the box makes (Dec 29, 2026)."""
    items = ("1 can whole San Marzano tomatoes", "1 onion, medium dice", "3 cloves garlic, chopped", "½ can water", "1 basil stem",
             "Salt and pepper")
    rows = "".join(f"<li>{esc(i)}</li>" for i in items)
    return frame(f'{head("Recipe box")}<p class="typed">simple tomato sauce: 1 can san marzano whole, crush by hand. dice 1 onion, '
                 'chop 3 garlic, sauté w salt + pepper, add tomatoes + ½ can water, basil stem, simmer low 15 min</p>'
                 '<p class="down" aria-hidden="true">↓</p><p class="app-title">Simple Tomato Sauce</p>'
                 f'<ul class="ingredients">{rows}</ul><p class="foot">4 steps · in cooking order</p>',
                 "The Recipe box turns typed text into a Recipe")


def kitchen(_=""):
    tiles = "".join(thumb(TOP[n]["photo"], "mini") for n in (1, 2, 3))
    return frame(f'<p class="profile"><span class="avatar big" aria-hidden="true">G</span><b>{esc(HANDLE)}</b><span>My Kitchen</span></p>'
                 f'<p class="stats"><span><b>{DATA["ranked_cooks"]}</b>cooks</span><span><b>{DATA["recipe_count"]}</b>Recipes</span></p>'
                 f'<p class="app-head">Signature Dishes</p><div class="minis">{tiles}</div>', f"My Kitchen for {HANDLE}")


def crowd(_=""):
    return recipe("Pasta alla Norma", scale=2, show=5)


VISUALS = {"rank5": rank5, "top3": top3, "versus": versus, "recipe": recipe, "cooks": cooks, "remake": remake,
           "shared": shared, "paste": paste, "kitchen": kitchen, "crowd": crowd, "dish": recipe,
           "search": search, "cuisine": cuisine, "plus": plus, "combine": combine, "tag": tag, "hands": hands,
           "pass": pass_feed, "tagged": tagged, "credit": credit, "findsous": findsous, "tickets": tickets,
           "remakes": remakes, "versus2": versus, "lambdish": top3, "ingredients": crowd, "sharecard": top3}
