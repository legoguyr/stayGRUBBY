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
