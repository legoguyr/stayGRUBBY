# #stayGRUBBY content bank

Owner request, December 29, 2026: be very aggressive on social media with posts, Reels and "everything you can make", but build up a bank of approved pieces first. **Nothing is scheduled or posted until the owner approves it by number.** Review page: https://claude.ai/artifact/HpDTzS3UJNcVYsmdCRvkV8

Made with `python3 Marketing/stay-grubby/reels.py` from `bank.json` (scenes → PNG with headless Chrome → MP4 with ffmpeg). Reels are 1080×1920 and silent, so a trending sound can be added when scheduling. Carousel slides are 1080×1350. The campaign rules in README.md still apply: the tag is exactly #stayGRUBBY, hook and end lines come from the shared line list, and only the owner's own photos and pages are used (drawn screens show only his name).

## Status

| Item | What | Status |
| --- | --- | --- |
| Feed 01, 31, 05, 02, 33, 08, 32, 07, 34, 11 | First Buffer batch | Approved by the owner, in Buffer |
| R01 | Reel: Rank it in a tap (this-or-that, Too Tough, Grub Rank) | Waiting for review |
| R02 | Reel: Top 3 countdown (duck, short rib, lamb chops) | Waiting for review |
| R03 | Reel: Cook what your friends cook (The Pass, Make My Version, tag, credit) | Waiting for review |
| R04 | Reel: Messy Recipe to a clean Recipe (tomato sauce, scaling) | Waiting for review |
| R05 | Reel: Fridge empty montage | Waiting for review |
| C01 | Carousel: How Grub Rank works | Waiting for review |
| C02 | Carousel: How The Pass works | Waiting for review |
| C03 | Carousel: Recipe box before and after | Waiting for review |
| F03–F39 (except the Buffer ten) | Remaining feed posts | Waiting for review |

Captions get the same footer as the Buffer posts when scheduled (bio link, @grubwithguy, at most 5 hashtags). Mark an item approved, rejected or changed here when the owner answers, so later scheduling only uses approved pieces.

## Scheduling limit

Buffer's free plan holds 10 scheduled posts per channel at a time. A daily schedule therefore needs the queue topped up about every 10 days, or a paid Buffer plan.

## Animated Reels (owner steer, December 29, 2026)

Guy asked for Reels that are real animation ("typing stuff in or tapping the ranking"), not stills dissolving. `animate/` holds one HTML page per Reel that draws the app's screens and moves them as a pure function of time; `render.js` steps Chromium frame by frame (30 fps) and pipes the frames into ffmpeg, so every render is identical. Free tools only. Photos come from his Real Cooking photos and every line comes from the shared list.

- Render: `NODE_PATH=$(npm root -g) node animate/render.js animate/r01.html reels/R01.mp4`
- Check frames: `node animate/still.js animate/r01.html /tmp/r01 1 3.5 9.8`
- Done so far: R01 (tap this-or-that, Too Tough, Grub Rank fills in) and R04 (type the tomato sauce, Create Recipe, servings 4 → 8). R02, R03 and R05 are still the older dissolve style and wait for Guy's yes on the new style.

## Approved and scheduled (December 29, 2026)

- **R01 animated** (Rank it in a tap) and **R04 animated** (Messy Recipe): approved by Guy ("Bingo these r the ones I want"). Guy said to swap stills for Reels, so in Buffer R01 replaced the still feed 02 and goes out **Thu Dec 31, 5:30 PM Denver**, and R04 replaced the still feed 07 and goes out **Sat Jan 2, 5:30 PM Denver**. Both are silent Reels shared to the feed, with the standard footer. Feed 02 and feed 07 went back to the bank unchanged; their captions and Buffer image ids are in [BANK-RESTORE.md](BANK-RESTORE.md).
- If Guy approves a sound version before a Reel goes out, it replaces the silent one in Buffer.
- Buffer's Instagram music search needs the channel to be connected through Facebook Login; it isn't yet, so sounds are mixed into the video instead.

## Sound (sample, December 29, 2026)

Guy asked for music and sound plus a short explanation of the feature. `animate/sound.py` builds everything from scratch (warm electric-piano chords, soft kick and hat, tap, pop and whoosh effects), so there is no outside music to license. It ducks the music under the voice and the final mix is normalized to −14 LUFS. `reels/R01-sound.mp4` is the sample. The on-screen labels say the same words as the voice, so they work as captions.

- The voice is a **placeholder**: Kokoro (Apache-2.0 open model, run locally, voice `am_michael`). It will be replaced by Guy's own recordings: he records the 18 numbered lines in one video and the clips get cut from it.
- R01 uses line 1, split across the taps ("Which one would you cook again? Tap it." / "Too close to call? Too Tough." / "That's it. Your food's ranked.") and line 15 on the end card.

## Safe areas for Stories, Reels and TikTok

Keep text and taps between y 250 and about 1440 of the 1080×1920 frame, with nothing important in the right-hand 140 px below y 1000. That is where TikTok's buttons and caption go, and TikTok covers the most of the three. New scenes use the shorter `.screen.safe` panel (top 380, height 1040). R01 and R04 were made before this rule. Their bottom bar is a little low for TikTok but fine for Instagram.

## Ranking wording and voice takes (owner steer, December 29, 2026)

- Guy: a ranking pick is about **which one tasted better to you**, not which you'd cook again. Marketing scripts, on-screen text and captions say "tasted better"; the app's own comparison screen still says "Which would you cook again?" (`ComparisonView.swift`, and the sign-in teaser in `AuthenticationGateView.swift`). Changing the app is Guy's call and was not done. Feed 02 (in the bank, not scheduled) is a real screenshot of that screen.
- R01 was re-rendered with "Which tasted better?" and its Buffer post (Dec 31) now uses the new video and caption.
- Core message from here on (Guy): make it with your friends, make what your friend made, see how it ranks for each person, share Recipes.
- What a tag really does (checked in the repo): the tagged Sous Chef gets a Ticket, taps Rank It, and gets the cook filled in (everything but Private Notes) as their own independent cook in their own Grub Rank. Nothing in the app shows the tagger the other person's rank unless that person posts their cook, in which case their post on The Pass shows their score (or a lock if their scores aren't unlocked yet). So no Reel says you can "see where it lands for them" by itself.
- Voice: feature lines 1–10 in `animate/voice-lines.json` were rewritten as short explainers. Takes: Kokoro (Apache-2.0) and Chatterbox by Resemble AI (MIT, run locally, model from Hugging Face; its built-in audio watermarker isn't available here, so takes have none). Scripts in `animate/voice-takes/`.

## Batch 3: more like R10 (December 29, 2026)

- **R10 approved** by Guy ("really really great. Literally exactly what I was thinking"): the model for every feature Reel. Voices may differ between Reels but keep R10's tone and enthusiasm (Guy, same day).
- **R11** Make My Version, full cycle (`animate/r11.html`, voice `animate/voice/R11-A.wav`): The Pass post → Make My Version form filled in → photo → How was it? → two picks → 8.9 → Post to The Pass → both posts, two scores, "Inspired by @grubwithguy". Seen from a Sous Chef's side ("You").
- **R12** Tag a Sous Chef, full cycle (`animate/r12.html`, voice `animate/voice/R12-A.wav`): Ticket → Rank It filled in (Private Notes empty) → How was it? → two picks → 9.2 Signature Dish → into *your* Grub Rank.
- **A01–A04** quick ads (5–7 s, music and taps, no voice), cut from R10 with `?from=&to=&line=` (see `adWrap()` in `animate/anim.js` and the `query` field in `plans.json`). End lines come from the shared list.
- **S01–S04** pictures from R10's frames (`stills/`, feed 1080×1350 and Story 1080×1920), made with `animate/stillclean.js` (no finger).
- `animate/where.js` prints on-stage positions of elements, for placing the finger.
- Status: **approved** by Guy ("those r good", December 29, 2026). The general #stayGRUBBY word pieces are kept for later in the cycle. Next: the feature series in SERIES.md.

## Batch 4 and the launch rule (December 30, 2026)

- Guy: the campaign starts only once the app is live on the App Store. All 10 Buffer posts are **drafts** (captions and media kept; 0 scheduled). R10, R11, R12 and A03 already replaced feeds 01, 32, 34 and the Signature Dishes still in those drafts (Guy chose "Swap all four"). Reschedule as launch day + N when the app is live.
- Batch 4 (feature series, see SERIES.md): R13 The Pass (V1), R14 Post to The Pass (V2), R15 New Recipe (V3), R16 View a Recipe (V6), R17 Dish vs cook (V5). Approved by Guy 2026-12-30 ("All videos r good").
- Batch 5: R18 Cook Again (V3), R19 My Kitchen + Share Signature Dishes (V2), R22 Find your Sous Chefs (V6). Approved by Guy 2026-12-30 with Batch 4.
- Batch 6: R20 Grub Rank views + cuisine filter (V1), R21 Combine Dishes (V5), R23 Tickets (V2), R25 Share the card (V3). Approved by Guy 2026-12-30.
- Batch 7: R26 Too Tough/Skip/Undo (V6), R27 Credit chain (V3), R28 Share My Kitchen (V1), R29 Recipe History + Recently Deleted (V5), and quick ads A05–A10 (music only, cut from R13, R20, R21, R25, R22, R26). Approved by Guy 2026-12-30 ("All of those videos are good"). The feature list in SERIES.md is now complete.
- Launch lineup (Claude Doc, launch day + N): word pieces W1–W4 = feed 03, 16, 07, 14 for Days 21–27, sent for approval 2026-12-30. R14 reworded the same day: the label and voice now say "Your Sous Chefs see it on The Pass" (posts from Public accounts can open by link, so "Only your Sous Chefs see it" overpromised).
