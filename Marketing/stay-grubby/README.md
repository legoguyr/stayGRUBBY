# #stayGRUBBY line campaign

**Status (December 29, 2026):** re-rendered with feature lines and app visuals for owner review. Nothing is posted and no social account was created or changed. Instagram first, then anywhere else.

The brand tag is always exactly **#stayGRUBBY**. Every line is a short phrase or pun that lands on it; the tag itself never changes (no #stay___ swaps). `build.py` refuses to render any other #stay spelling, and the website's `Website/test_site.py` enforces the same rule.

## The lines

Owner mix: about **40% short lines** and **60% problem and Dish lines**, favouring **feature lines** that show what the app does over food suggestions (December 29, 2026). The 30 feed posts are 12 short and 18 problem or Dish lines; 16 show a feature and only one is a food suggestion.

**A whole mix of pictures (owner request, December 29, 2026).** The 30 posts are 10 **app visuals**, 10 **food photos** and 10 **plain lines**. Every grid row is app, photo, line, with the sides swapping each row. The app visuals (`visuals.py`) show what the app looks like using only the owner's own kitchen (his profile, never anyone else's): his Grub Rank top five, Signature Dishes, a real this-or-that, a Recipe, a Recipe scaled to 8 servings, two cooks of one Dish, his Pass posts with real Hands counts, My Kitchen, and the Recipe box. Values come from the read-only Real Cooking snapshot (`Marketing/real-cooking/data.json`, November 24, 2026), and each visual is captioned "From @grubwithguy’s kitchen · Nov 24, 2026". Only the Recipe box's typed text is illustrative. Re-snapshot before reposting later, because rankings move.

| Kind | Shape | Examples |
| --- | --- | --- |
| Short | A few words, then the tag | Cook it. Rank it. #stayGRUBBY · Lick the spoon. #stayGRUBBY · Garlic. #stayGRUBBY · Wash up later. #stayGRUBBY |
| Short feature | A few words naming a feature | Your top three: Signature Dishes. #stayGRUBBY · Cook Again. Rank again. #stayGRUBBY · Make My Version. #stayGRUBBY |
| Feature | Something happens, a feature is the answer | Made it twice? Rank both cooks. #stayGRUBBY · Messy Recipe? Paste it, we’ll format it. #stayGRUBBY · Cooked with a friend? Tag a Sous Chef. #stayGRUBBY |
| Problem | Something happens, #stayGRUBBY is the answer | Fridge empty? Time to #stayGRUBBY · Takeout again? Nah. #stayGRUBBY |
| Dish | Problem, then #stayGRUBBY with a real Dish (use sparingly) | Don’t know what’s for dinner? How about #stayGRUBBY with linguine puttanesca. |

Problem and feature lines break after the question on the card, so the answer reads as its own beat.

Every line comes from the one shared list, [`Marketing/stay-grubby-lines.json`](../stay-grubby-lines.json), which the website also renders from. Its `feature` list (December 29) holds the lines that show what the app does. `build.py` refuses a line that isn't in it, so add new lines there first. The eight Dish lines matched to the owner's photos (braised short rib, herb-crusted lamb chops, butternut squash risotto and others) were added to it with this campaign.

## Deliverables (`export/`)

| Files | Size | Use |
| --- | --- | --- |
| `feed-01` … `feed-30` | 1080×1350 | Instagram feed posts. Post in order, one a day. Captions and hashtags: [CAPTIONS.md](CAPTIONS.md). |
| `story-1` … `story-4` | 1080×1920 | Stories. Place the named sticker (Link, Poll or Question) over the dashed zone. Type stays out of Instagram's top 220 px and bottom 300 px. |
| `appstore-1` … `appstore-6` | 1320×2868 (6.9") | App Store screenshot designs: feature headline, then a #stayGRUBBY line, then the app. |

**Grid.** Every row of three is type · photo · type, with red and cream swapping sides each row, so the profile grid stays symmetrical whichever way Instagram stacks it.

**Photos.** Dish photo posts use the owner-approved Real Cooking photos in `Marketing/real-cooking/photos/`. Caption facts (ranks, this-or-that winners) come from that campaign's November 24 snapshot; refresh them if the Grub Rank has moved.

**Real screenshots (owner request: "pictures from the app itself").** Drop an iPhone screenshot into `screens/` under the visual's name and re-render. A whole portrait screen goes in a phone frame; a cropped piece of one is shown as a dark cut-out. It replaces the redrawn visual in the feed post and the App Store frame that use it. Screenshots come from the owner's own iPhone, because his kitchen needs his sign-in. Anything showing another person's name, face, photo or post, or a private note, is cropped out or covered before it goes in `screens/`.

Supplied December 29, 2026 (owner's iPhone):

| File in `screens/` | What it shows | Used in |
| --- | --- | --- |
| `kitchen` | My Kitchen, top to "Last cooked" (another person in the profile photo is covered by a tighter crop of the owner) | feed 01 |
| `rank5` | Grub Rank, Dishes view | feed 06, App Store 1 |
| `versus` | Re-rank this-or-that: Honey-Chili Duck Breast or Ribeye | feed 07, App Store 2 |
| `dish` | Tandoori Chicken Dish page, photo to date (description and lower page cropped out) | feed 12 |
| `top3` | The Top 3 share card | feed 13 |
| `cooks` | Lamb Chops, the All Cooks list only (the tagged friend and private note above it are cropped out) | feed 18, App Store 5 |
| `crowd` | Pasta alla Norma Recipe at 8 servings, scaled from 4 | feed 30, App Store 3 |

Still drawn: `paste` (feed 19, App Store 4) shows the owner's simple tomato sauce typed into the Recipe box and the Recipe it becomes. Swap in two real screenshots once he has made it in the app. `shared` (feed 24) waits for his tandoori post on The Pass. `remake` (feed 25, App Store 6) stays drawn, because Make My Version only appears on someone else's post.

**App Store frames are drafts.** Until a real screenshot exists, each phone shows an app visual from `visuals.py` with a **DRAFT · swap in a real screenshot** pill, so it can't be uploaded by accident. Apple requires screenshots of the real app. Capture on the demo persona (never a private library), save as `screens/appstore-rank.png`, `appstore-versus`, `appstore-recipe`, `appstore-paste`, `appstore-cooks`, `appstore-pass` (portrait, 1290×2796 or 1320×2868), and re-render. The pill disappears automatically.

## Posting plan (Instagram first)

1. **Week 1:** post feed 01–07 daily around 6 pm local (dinner decision time) and one Story a day.
2. **Weeks 2–5:** keep one feed post a day in order through 30, and Stories 3–4 times a week. Reuse Dish lines as Stories with a Poll sticker ("Making it tonight?").
3. **Everywhere else:** the same PNGs work on TikTok photo mode, Threads, Facebook and Pinterest (4:5 is fine on all). Keep the caption's first line identical to the card so the tag repeats in text and search.
4. **Every post:** first hashtag is #stayGRUBBY, then 4–5 food tags. Link in bio → staygrubby.com (switch to the App Store link at launch).

## Automating Instagram posting

**Recommendation: schedule, don't build yet.** Turn the account into a free Professional (Creator or Business) account, then batch-schedule a month at a time.

- **Instagram's own scheduler** (in the app, public Professional accounts): feed photos, carousels and Reels up to about 30 days ahead, 25 a day. Free.
- **Meta Business Suite** (desktop or app): posts and Reels about 29 days ahead, and Stories from the mobile app. Free.
- **Fully automatic later:** the Instagram API (Instagram Login, `instagram_business_content_publish`) can publish a card a day from a small script or Worker. It needs a Professional account, a Meta developer app, the account owner's login, and JPEG images at a public URL; it allows about 50–100 API posts per 24 hours and has no built-in scheduling, so the script owns the timing. Worth it only after launch, once a month of hand-scheduled posts shows what works.

Sources: [Meta content publishing docs](https://developers.facebook.com/docs/instagram-platform/content-publishing/), [scheduling limits overview](https://www.post-bridge.com/blog/how-to-schedule-instagram-posts).

## Rendering

```
python3 Marketing/stay-grubby/build.py            # everything
python3 Marketing/stay-grubby/build.py feed-1     # outputs whose name starts with this
```

Copy and order live in `lines.json`; styles in `style.css` (on top of `Website/site.css`). Uses Google Chrome headless on macOS, or `$CHROME` / the preinstalled Chromium elsewhere. `CAPTIONS.md` is regenerated on every run. Intermediate HTML goes to `build/` (ignored).
