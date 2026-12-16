# Post-launch major update plan: Discover, system-wide Search, My Kitchen, cook-date memories

**Status:** Planned (post-V1). Planning only, December 16, 2026 (Claude, owner request). No code, flags or migrations are authorized by this document. Classification: **post-V1 major update**; nothing here blocks the App Store V1.

Owner goals (Guy, December 16, 2026): a Discover feed with a small, scalable ranking algorithm; one search bar at the top that searches Dishes, posts, Recipes and Sous Chefs and is built for future hashtags; a more streamlined My Kitchen; and using cook dates for calendars, yearly top eats and "on this day" memories. Supabase must stay storage-safe and ready for growth.

This plan builds on, and does not replace, [Intelligent Discover](PERSONAL_COOKING_INTELLIGENCE.md) (privacy before ranking, distinct Dishes & Rankings / Recipes areas, The Pass stays chronological), the [master roadmap](STAYGRUBBY_MASTER_ROADMAP.md) and the [capacity policy](supabase/README.md#database-capacity-and-health-permanent).

## Owner decisions (December 16, 2026)

- **D1 Discover lives inside The Pass.** One reused segmented selector (same LEGO component as the Dish | Recipe selector): **Following | Discover**. Following is chronological; Discover is ranked. Guy asked if two tabs are too limiting; Claude's view: no, two is the right number. More tabs (Trending, Recipes) become filter chips inside Discover, not more segments.
- **D2 One-way follow, Instagram-style.** You can follow anyone public instantly; private accounts get a request. The other person can **Follow back** (public) or **Request back** (private). A mutual follow is what we call **Sous Chefs**, so the brand word stays and means "we follow each other". The Following tab shows everyone you follow. This replaces the mutual-only `friendships` model and is a security-boundary migration (RLS/audience): it needs explicit approval when built, with existing Sous Chef pairs migrated to mutual follows losslessly.
- **D3 Mockups approved** for The Pass tabs, Discover card states, system-wide search and My Kitchen. First draft (Dec 16): [StayGrubby post-launch mockups](https://claude.ai/artifact/Gy2ZoJh3Ss7xUm3ncByEmB) (private to Guy). Not yet owner-accepted.
- **D4 Hashtags on both, attached to the food identity.** Tags live on the Dish (the shared Dish + Recipe identity), so a Dish and its Recipe share one tag set, and every post or public Recipe published from it carries those tags. Users edit tags once, in Edit Dish. Public hashtags are copied into the published post/Recipe at publish time (the Dish itself stays private), and indexed for search from there.
- **D6 Discover cards carry the full engagement row** (Give Hands · Comments · Share), the same `SocialEngagementView` as The Pass; Share moved out of the ⋯ menu to sit beside Comments, shipped first in the current app (Dec 16). Discover's user-facing name is open (owner asked for a better one).
- **D5 Stay on the Free plan** until a limit actually approaches; no preemptive upgrade. The capacity cron's Storage warning (700 MB) is the trigger to raise it again.

## 1. Database health check (read-only, December 16, 2026)

Hosted project `#stayGRUBBY` (`ayjflxstqmnuoiphbyek`, Postgres 17, **Free plan**). The old `StayGrubby` project is paused (inactive).

| Measure | Value | Verdict |
| --- | --- | --- |
| Database size | 19 MB total; app schema `staygrubby` 4 MB (48 tables, 127 indexes) | Tiny. 500 MB Free cap is far away |
| WAL / Postgres logs | 112 MB / 13 MB | Normal (WAL floor is 128 MB). No storm |
| `default_transaction_read_only` | off | The November 11 incident is fully cleared |
| Dead tuples | negligible (catalog only) | No bloat |
| pg_cron | one job (`staygrubby-capacity`, every 5 min); run history self-prunes (oldest Dec 9) | Fine |
| Storage | 153 objects, ≈24 MB: cooking 112 (15 MB), social 27 (6.9 MB), recipe 8 (2.2 MB), profile 6 (0.2 MB) | Fine today, **first real ceiling at scale** |
| Photo sizes | cooking display ≈250–330 KB + thumbnail ≈35–50 KB; social/recipe ≈255–275 KB avg; avatar ≈32 KB | Already well compressed |
| Security advisor | only intentional deny-all tables (RPC-only) + Leaked Password Protection off (not used: Apple sign-in) | No action |
| Performance advisor | 10 unindexed FKs on small/rare tables; 18 "unused" indexes (low traffic, not proof) | Not worth a migration now; revisit at scale |

**Conclusion.** The database is healthy and still optimized. The November storage scare was a retry storm filling platform disk with WAL/logs, not data growth, and the permanent guard (no `40001`/`40P01`, `PT409`, capacity cron, health SQL) is in place. Rows are cheap: about 10–50 KB per active cook.

**What actually limits growth is photos and the Free plan, not the database.**
- A cook with a photo costs about 0.3–0.4 MB in Storage, plus about 0.26 MB more when shared. 1,000 active users × 30 photo cooks is roughly 10–15 GB. The Free plan's 1 GB file storage (capacity alert at 700 MB) is hit at roughly **50–80 engaged users**.
- Discover multiplies image **egress** (every viewer downloads other people's photos). Free egress (5 GB/month) runs out fast with a busy feed.
- Free projects can pause on inactivity and have no backups beyond the daily basics.
- **Recommendation:** move to Supabase **Pro (about $25/month; verify current limits on the pricing page)** before App Store launch marketing or when Storage passes 500 MB, whichever is first. That is a billing decision for Guy (AGENTS.md: no paid setup without explicit approval). Cooking photos already have a ≈40 KB thumbnail, but **shared post and Recipe photos are stored as one ≈255 KB image with no thumbnail**. Discover grids should get a small post/Recipe thumbnail written at publish (one extra ≈40 KB object), load the full image only on open, and reuse the existing client image cache.

## 2. Groundwork the database needs

Additive, safe migrations under the standing workflow, each landing only with the feature that uses it (no speculative tables).

| Need | Groundwork | When |
| --- | --- | --- |
| Fuzzy people search | `pg_trgm` extension + GIN trigram index on `profiles.username` and `display_name`. Today `social_people` search uses `position(query in username)`, a sequential scan: fine now, slow past ~10k profiles | Search phase |
| Search posts and Recipes | GIN trigram on `social_posts.title`; expression index on `recipes.content->>'title'`. Add `tsvector` full-text (`simple` config + `unaccent`) only when we search ingredients/steps | Search phase |
| One search API | One RPC `api.search(query, scopes, cursor)` returning typed, capped sections (People, Posts, Recipes, Hashtags). Privacy (blocks, audience, moderation, deleted) filters **before** ranking. Bounded: min 2 chars, max 20 per section, debounced client calls | Search phase |
| Hashtags | Owner-edited tag list on the Dish (shared by its Recipe, D4), plus inline `#tags` in captions. Server tables `hashtags(id, tag citext unique, use_count)` + `content_hashtags(hashtag_id, post_id or recipe_id)`, written at publish/edit from the published snapshot, screened by existing text moderation. **Separate from the existing private `tags`/`attempt_tags` (hidden Custom Tags)**, which must never become public | Hashtag phase |
| Follow model (D2) | `follows(follower_id, followee_id, state pending/accepted, created_at)` replacing mutual-only `friendships`; Sous Chefs = mutual accepted follows. Lossless conversion of existing pairs; RLS/audience change → explicit approval | Follow phase |
| Discover signals | Reuse what already exists: Hands, comments, Sous Remakes (Make My Version), Recipe saves/forks, friendships, post cuisine/course in `safe_metadata`. No new event table at first | Discover v1 |
| Counters at scale | Denormalized `hands_count`, `comment_count`, `remake_count` on `social_posts`, trigger-maintained, only once count-on-read shows up in query cost | Discover v2 |
| Negative feedback | Small `discover_feedback(account_id, post_id or creator_id, kind, created_at)` for "Not interested" / "Show less" | Discover v2 |
| Impressions / views | **Not at launch.** Per-view writes are exactly the WAL/disk pattern that hurt us. If needed later: client-batched, one daily aggregate row per user, 90-day retention, operational class | Discover v3 only if evidence demands |
| Cook dates | Nothing server-side for v1: `cooked_at_ref` is already synced and the features run on device. See hole H5 about time zones | — |

## 3. Feature plans

### 3.1 System-wide search
- One search field in the shared tab header (`SGLibraryHeader`), same everywhere; results grouped **My Kitchen** (your Dishes, Cooks, Recipes, Folders) / **Sous Chefs & people** / **The Pass & Discover posts** / **Recipes** / **#Hashtags**.
- Hybrid by design: **your own library is searched on device** (instant, offline, private, zero cloud cost; already in memory). Only other people's content goes to `api.search`. This is the main scalability lever.
- Recent searches stay on device. No server search history.
- People results reuse the Sous Chef card and Request action; posts/Recipes reuse existing rows (Reuse Before Reinvention).

### 3.2 Discover
A segment of The Pass (**Following | Discover**, D1). Following stays chronological.

**v1 algorithm (interpretable, one SQL RPC, no ML):**
1. **Candidates:** public, published, `moderation_state = active`, not deleted, not blocked either way, not your own, last 14 days, capped at about 500 rows.
2. **Quality score:** `(1 + 1·Hands + 2·comments + 4·Sous Remakes + 3·Recipe saves) / (age_hours + 2)^1.4`. Remakes and saves weigh most because they mean someone actually cooked or wants to.
3. **Taste fit:** boost posts whose cuisine/course match the viewer's highest-ranked Dishes. This rerank runs **on device**, so the viewer's private Grub Rank never leaves the phone.
4. **Diversity:** at most 2 posts per creator per page; a small boost for new creators so the feed isn't owned by early users.
5. Seen posts are demoted on device. Cursor pagination.

**Scaling path:** v1 computes at request time (fine to roughly 10k candidate posts). v2 precomputes a global quality score every 15 minutes with pg_cron into a small `discover_scores` table and adds counters and "Not interested". v3, only with real usage evidence, learns weights from aggregated feedback. Each step keeps the same RPC contract, so the app doesn't change.

Discover's Recipes area follows the same pipeline on public Recipes (saves, forks, remakes), never using a personal score as "Recipe quality".

### 3.3 Half-complete content (owner point, December 16)
Guy: anything public can be shown, but some items are only half complete (a Dish with no Recipe, or a Recipe with no cook). One card family, three honest states, reused by Discover, Search and The Pass:
- **Cook post with Recipe:** photo, score (if unlocked), Make My Version + View Recipe. Ranks highest in Discover's Recipes area.
- **Cook post without Recipe:** photo and Dish only; Make My Version still works (it records your own cook). Shown in Dishes & Rankings; never in the Recipes area. Optional later nudge to the creator: "Add the Recipe".
- **Public Recipe never cooked:** Recipe card (Recipe photo or branded placeholder, no score). Recipes area only, with a light penalty until someone cooks it.
- **Not eligible:** no photo and no Recipe (a bare name) never enters Discover; it stays reachable only through the creator's Kitchen and search.
The Pass keeps showing Sous Chefs' cooks chronologically whatever their completeness, using the same card states.

### 3.4 Flavor Profile: the layer that connects it all (owner vision)
What you rank, cook, cook again, save, remake and give Hands to becomes a private **Flavor Profile** (already the long-term direction in [PERSONAL_COOKING_INTELLIGENCE.md](PERSONAL_COOKING_INTELLIGENCE.md)): cuisines, courses, ingredients and Dishes you love, weighted most by your own Grub Rank and repeat cooking, then remakes and saves, then Hands. It powers Discover's taste fit, search ordering, "Cook it this week" suggestions and the yearly recap.
- **v1 runs on device** from data the app already has (your library and Grub Rank, plus your saves/remakes/Hands from existing APIs). Nothing new is collected or stored on the server, so privacy labels stay unchanged.
- Later, only if a server-side recommender is needed, store a small derived vector per account (opt-out in Settings, explained in the Privacy Policy). Never shown publicly, never used to change personal ranking.

### 3.5 My Kitchen, streamlined
My Kitchen is today a profile (identity, Sous Chefs, Signature Dishes, Recipes entry, posts) with Tickets partly still in its header. Proposed shape:
- **Header:** avatar, name, @username, one line of stats (Dishes · Cooks · Sous Remakes), Edit and Share.
- **Signature Dishes** trio (keep).
- **Memories strip:** "On this day" and "This month" (from cook dates, 3.6).
- **Segments:** Posts · Recipes · Year (calendar/recap). One grid, no stacked cards.
- Move Tickets entirely to The Pass (already decided) and Settings to a single gear.
- Visitor Kitchens use the same layout with only authorized content.
Needs a design pass with screenshots before code (owner decision Q4).

### 3.6 Cook dates: calendar, Year in Grub, On This Day
- **Calendar:** month grid of your cooks (photo thumbnails on days), in My Kitchen → Year.
- **Your top eats of the year:** top Dishes by Grub Rank among cooks dated that year, most-cooked Dish, cuisines tried, first-time Dishes, a shareable recap card through the existing share renderer. Respect score unlocking (no locked scores leak).
- **On This Day:** "1 year ago you cooked X" as an in-app card and an opt-in **local** notification (no server, no APNs needed).
- All computed on device from `cookedAt`; zero new cloud cost. Cooks without a date (legacy) are excluded, not guessed.

## 4. Holes and open questions

- **H1 Billing.** Free plan Storage/egress is the real limit (section 1). Discover needs Pro. Owner decision.
- **H2 Moderation load.** Discover shows strangers' photos to strangers. Report-based moderation stays, but staff review volume grows; confirm a reviewer plan and a "hide from Discover" staff action before launch. Apple also expects block/report on any UGC surface (we have it).
- **H3 Cold start.** With few public posts Discover looks empty. Fallback: show the newest public posts and top Recipes; hide Discover until a minimum count exists (feature flag).
- **H4 Cuisine coverage.** Only 14 of 43 posts carry a cuisine, so taste fit is weak. The AI cuisine sorting work fixes this for new cooks; consider applying it to posts at publish.
- **H5 Time zones.** `cooked_at_ref` is an absolute instant with no time zone. "On this day" and the yearly cutoff use the phone's current zone, so a late-night cook while traveling can land on a neighbouring day. Accept for v1; only add a stored local date if users report it.
- **H6 Hashtags.** Decided: both, attached to the Dish (D4). Open: can users follow a hashtag (later), and the banned-tag list.
- **H7 Search privacy.** Results must reuse exactly the audience rules of each surface (public vs Sous Chefs only, blocks). One shared visibility predicate, tested once, used by search, Discover and links.
- **H8 Push notifications.** "You cooked this a year ago" works locally; social pop-ups (Hands, Requests) need APNs, which is a separate post-V1 item with its own privacy/disclosure work.
- **H9 Privacy labels.** Discover personalization runs on device and adds no new collection, which keeps App Store privacy answers unchanged. If v3 adds impression logging, the labels and Privacy Policy must change first.
- **H10 Follow vs Sous Chefs.** Decided: one-way follow, mutual = Sous Chefs (D2). Open: does Following show a followed public account's posts only if they're Public audience (yes, by rule), and do Tickets fire for every new follower (proposed: yes, batched).

- **H11 Flavor Profile transparency.** Recommendations should say why ("Because you love Thai"), and users need a way to reset it.

**Questions for Guy:** Q1 answered (D1). Q2 answered (D5, stay Free until needed). Q3 answered (D2). Q4 answered (D3, mockups). Q5 answered (D4).

## 5. Ideas worth adding (cheap, reuse existing data)
- **Trending Dishes** in Discover (most-cooked public Dish names this week).
- **"Cook it this week"** from Discover straight into Make My Version (exists) and the dormant Want to Cook storage.
- **Seasonal resurfacing:** "Last December you made…" from cook dates.
- **Streaks/Stars** later reuse the same date math (already on the post-V1 list).

## 6. Phased roadmap

| Phase | Scope | Backend | Size |
| --- | --- | --- | --- |
| 0 — Capacity watch | Stay Free (D5); raise Pro when the 700 MB Storage alert fires; post/Recipe thumbnails before Discover | none | owner |
| 1 — Memories (device only) | Calendar, On This Day card + local notification, Year in Grub recap and share card | none | S–M |
| 2 — Unified search | Header search UI, on-device own-library search, `api.search` for people/posts/Recipes, `pg_trgm` indexes | 1 safe migration | M |
| 3 — My Kitchen redesign | Mockups → approved layout → build, memories strip, Year segment | none | M |
| 4 — Discover v1 + Flavor Profile v1 | Flagged surface, completeness card states, request-time SQL scoring, on-device Flavor Profile rerank, cold-start fallback, staff hide, post/Recipe thumbnails | 1 safe migration (RPC + indexes) | M–L |
| 4b — Follow model | One-way follow, Follow back / Request back, Sous Chefs = mutual, Following tab | **approval-required migration** (RLS/audience) | M |
| 5 — Hashtags | Dish tag editor (shared with Recipe), caption #tags, tables, search section, hashtag pages, moderation | 1 safe migration | M |
| 6 — Discover v2 | Counters, `discover_scores` cron, Not interested | 1–2 safe migrations | M |
| 7 — Discover v3 (evidence-gated) | Aggregated feedback, learned weights | needs privacy review | L |

Phase 1 needs no backend and can ship first. Each phase keeps the existing gates: feature flag until enabled, focused tests, owner iPhone acceptance.
