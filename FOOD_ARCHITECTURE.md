# StayGrubby food architecture — one Dish, separate records

**Canonical domain document — November 8, 2026, revised for the one-Dish identity decision.** It combines the Unified Food Architecture checkpoint (`6214900`), the accepted Codex data-foundation work (`a6de6b8`), the D1/D2 stages and the later owner decision that **Dish and Recipe are two views of one Dish identity** (§1 decision 11), which replaces the earlier multi-Recipe/Main Recipe relationship model. It owns:

- how Dishes, Recipes and Cooking Attempts relate (one Dish identity, exact cook provenance)
- the final user-facing wording for Cooking Attempts (renameable cooks) and Recipe History
- which data describes the Recipe *as written* and which describes the cook *as made*
- what Grub Rank and Food Bible each show and filter
- the contextual Add Recipe, Cook Again and Rank My Version flows
- the reusable Dish UI parts

Current implementation lives in [STAYGRUBBY_ARCHITECTURE.md](STAYGRUBBY_ARCHITECTURE.md), the implementation order in the [Master Roadmap](STAYGRUBBY_MASTER_ROADMAP.md#next--unified-dish-foundation-then-ui-overhaul), design-system rules in [UI_ARCHITECTURE.md](UI_ARCHITECTURE.md), and long-term signals in [PERSONAL_COOKING_INTELLIGENCE.md](PERSONAL_COOKING_INTELLIGENCE.md). Supporting evidence: [V1_DATA_FOUNDATION_AUDIT.md](V1_DATA_FOUNDATION_AUDIT.md#november-8-follow-up).

Status words: **Implemented** · **Implemented, pending deployment** · **Decided** (approved, not built) · **Post-V1** · **Transitional** (kept for data safety and older builds; not part of the V1 model). Current state: §3 one-Dish identity is **Implemented and deployed** (`20261108221250_dish_recipe_identity`, November 8); §4 cook naming, the §5 Recipe Diet content key and the D1/D2 server structures are deployed. Protected ranking math and Recipe Creator are unchanged.

## 1. Owner decisions (November 8, 2026)

| # | Decision | Where specified |
| --- | --- | --- |
| 1 | **Dish** is the user-facing name for the combined food identity | §2 |
| 2 | ~~A Dish may have several Recipes and a user-selectable Main Recipe~~ — **superseded by decision 11.** Existing multi-Recipe data is preserved (§3.3), but V1 has one Recipe per Dish and no Main Recipe workflow | §3 |
| 3 | **Food Bible stays the Recipe lens**: it lists Dishes that have Recipe content; a cooked Dish without a Recipe does not appear there | §6 |
| 4 | Recipe revisions are **Recipe History**, never "versions" | §4 |
| 5 | Each Cooking Attempt has a user **Cook Name** ("Original", "Spicy Version", "Thanksgiving 2026"), edited in Edit Cook. Without one it falls back to "Cook N" (was "Version N" until November 29, 2026). No identity or ranking evidence depends on the name | §4 |
| 6 | **All Cooks** replaces the All Versions control (validated in §4.3) | §4.3 |
| 7 | **Cook Again** is the action for making the Dish again | §7.2 |
| 8 | ~~Explicit provenance associates automatically; loose matches are suggested~~ — **superseded by decision 11:** a Recipe belongs to its Dish by identity, so there is no relationship for the user to manage | §3 |
| 9 | Recipe data is **as written**, Cooking Attempt data is **as made**. This now applies to Dietary as well as Contains | §5 |
| 10 | Codex's exact Recipe-revision provenance, link-integrity and dated-reaction work is preserved. Protected ranking math is unchanged | §2.1, §9 |
| 12 | **One canonical Dish universe** (Nov 9). Grub Rank and Food Bible are interface lenses over one set of Dishes, never separate Dish and Recipe databases. A Dish may hold Recipe data, cooks/ranking data, both, or (transiently) neither. When two identities turn out to be the same real-world Dish, they are **combined into one** (§3.4), never merely linked | §2, §3.4 |
| 13 | **Recipe Diet is suggested from ingredient evidence** when a Recipe is imported/organized (Nov 9; supersedes "author-set only"): Vegan / Vegetarian / Dairy-Free / Gluten-Free only when the ingredients clearly support it; never Kosher or Halal; always editable | §5 |
| 14 | **Grub Rank filters: Course and Cuisine** (plus Search, Sort, All Cooks). Food Bible keeps the deeper Recipe filters. Both use the same LEGO filter components and one clear X for search + filters | §6.1 |
| 11 | **Dish and Recipe are two views of the same Dish identity** (like one post surfacing in different feeds). The user never manages a Dish↔Recipe relationship. Creating a Recipe in Food Bible creates its Dish; adding a Recipe from a Dish writes that Dish's Recipe side; Grub Rank and Food Bible show the same Dish. Dish Detail shows "View Recipe", not a second copy of the Dish. No standalone Rename; no Main Recipe workflow in V1. The Pass shows Dish/cook activity only | §2, §3, §6, §8 |

## 2. One Dish, separate records

Users see **one Dish**. A Dish can have cooks, a Recipe, or both. A Dish with only a Recipe reads as *not cooked yet*. The schema stays normalized (no merged table), but one canonical **Dish identity** — the Dish UUID — connects Recipe content and revisions, cooks, ranking evidence, photos and future sharing/intelligence:

| Layer | Record | Lives in | Owns |
| --- | --- | --- | --- |
| Dish identity | The Dish UUID: `dishes.id` (client-synced) and `recipes.dish_id` | SwiftData + private sync; Supabase | One identity for both views (§3) |
| Cooked side | `Dish` → `CookingAttempt` → `RankedItem` + `Comparison` | SwiftData + private sync | Food identity fields; each cook *as made*; frozen ranking evidence |
| Recipe side | `Recipe` (`dish_id`) → `recipe_revisions` | Supabase (online only) | Instructions *as written*, audience, revisions, attribution |
| Provenance | `recipe_cooks` (exact revision a cook used), `recipe_forks`, `post_recipes` | Supabase | Historical claims; never rewritten |
| Transitional | `dish_recipes`, `dish_recipe_links`, `recipe_cook_links` | Supabase | Pre-identity associations kept for data safety and older builds (§3.3) |

In user-facing copy, everything is "Dish". **No `foods` table:** the Dish UUID already identifies a Recipe-only Dish and a cooked Dish uniformly, so Want to Cook, Collections and sharing can target a Dish ID directly (§10).

### 2.1 Accepted provenance and integrity (Codex `a6de6b8`)

These are **implemented and deployed** (`20261108171024_recipe_cook_lifecycle`, November 8). The architecture depends on them:

- **Exact use.** A cook's sync completes its matching owner/ranked-item Recipe reservation in the same transaction, freezing the revision, content and creator credit in `recipe_cooks`. Existing provable matches are repaired, with the repair time marked as reconciliation time. Cooks without a matching reservation keep unknown Recipe use.
- **Current link.** A new Recipe-origin cook fills a vacant exact link automatically. Deleting a cook retires its exact link but leaves its snapshot intact. Completion retries never recreate a removed association.
- **Dated reactions.** Each completed rank or re-rank appends `{id, time, reaction, kind}` to private ranked-item diagnostics in the same transaction. These entries are never model inputs and never shared.

This document builds on those rules. It never redefines exact use from links, titles or Dish identity.

## 3. One Dish identity (owner decision 11)

### 3.1 Model

- **`recipes.dish_id`** is the owner's Dish identity for that Recipe. Unique per owner: a Dish has at most one owned Recipe. It is an owner-scoped UUID rather than a foreign key, because the `dishes` row is client-synced and may arrive after the Recipe (or not exist yet for a never-cooked Recipe created on another device). A removed (tombstoned) Dish is never shown as a Recipe's Dish.
- **Exact provenance is unchanged:** `recipe_cooks` freezes the revision each cook was made from (Codex lifecycle). A Dish's Recipe is "how I make this Dish"; "Recipe used" is "what this cook was made from". They can differ (an older revision, or a Sous Chef's Recipe) and both stay visible.
- **Foreign Recipes** (a Sous Chef's, or post-V1 Saved) never get the viewer's Dish identity; cooking one records provenance only. "Save a Private Copy" makes an owned Recipe that gets a Dish when first created or cooked.

### 3.2 Behavior

| Action | Result |
| --- | --- |
| Create or import a Recipe in Food Bible | The app picks a new Dish UUID, saves the Recipe with it (`recipeDishID`), and once the server confirms creates the local Dish (no cooks) and syncs it. The Dish appears in Food Bible as *not cooked yet*, never in Grub Rank |
| Add Recipe on a Dish (Dish Detail) | The Recipe is created with that Dish's identity: it becomes the Dish's Recipe side |
| Rank My Version on an owned Recipe | The cook goes into the Recipe's own Dish; a Dish row is created with the Recipe's Dish UUID if it does not exist yet |
| Completing a cook of an owned Recipe without a live Dish | The cook's Dish becomes the Recipe's Dish (server trigger) |
| 86 the last cook of a Dish with a Recipe | The Dish identity stays (Recipe-only Dish, *not cooked yet*) |
| 86 a Recipe | An uncooked Dish that only existed for it is removed; a cooked Dish stays in Grub Rank |
| Edit a Recipe | Never moves it to another Dish |

Server actions: `save` accepts `recipeDishID` (new Recipe, or filling a missing/removed Dish); `set_dish` claims explicitly; `dish` returns the Dish's own Recipe first; `library_index` reports each owned Recipe's live Dish and `cooked`; Recipe cards carry `dishID` for the owner only. Assigning a Dish is not a Recipe revision (the Recipe History archive fires only on revision/content changes).

### 3.3 Transitional structures (kept, not the V1 model)

- `dish_recipes` (legacy family link), `dish_recipe_links` (D1 multi-Recipe + Main) and `recipe_cook_links` (current cook link) stay with their triggers and RLS so no data is lost and older builds keep working. The app no longer offers Link a Dish, Unlink, Set as Main or multiple Recipes per Dish.
- The identity backfill used the D2 resolution (Main-Recipe Dish, exact-linked cook's Dish, related Dish, legacy link). If two Recipes resolved to one Dish, the Dish's Main kept it and the others stayed unassigned until cooked (production had none: 5 Recipes, 5 distinct Dishes).
- Retire these structures only in a later, explicitly authorized cleanup once no supported build reads them.

### 3.3a Saved Recipes are references, never copies (Connected UI Phase 1)

Food Bible has **My Recipes** (owned, including any copies made before November 15, 2026) and **Saved Recipes** (another Sous Chef's Recipe bookmarked through the private `recipe_tickets` relation). A save stores only the reference: the creator keeps ownership and credit, nothing is copied, and every read rechecks access. Unsharing, blocking or leaving Sous Chefs shows *Recipe unavailable* with Remove; deletion removes the save (backend test `saved-recipes.test.mjs`). The new UI no longer offers *Save a Private Copy* (reader) or the shared-post copy; the post reader's *Open Recipe to Save* opens the current Recipe instead. The `fork`/`fork_post` RPCs and existing copies stay for compatibility with supported clients.

### 3.4 One canonical Dish universe — combining identities (owner decision 12)

**Rule.** There is one Dish universe per account. A real-world Dish has exactly one Dish identity; its Recipe (as written), cooks (as made), ranking evidence, photos and future sharing/intelligence all hang off that one identity. Grub Rank shows the Dishes that have cooks; Food Bible shows the Dishes that have Recipe content; the same Dish appears in both when it has both.

**Audit (Nov 9).** Two independent paths can create two identities for one real-world Dish: a Recipe created in Food Bible (Dish A, possibly ranked with Rank Now) and the same Dish ranked separately in Grub Rank (Dish B). The D3/F implementation already moved an *uncooked* Recipe's identity onto B (true reconciliation, not a link), but it (a) refused Recipes whose Dish A had cooks — leaving two identities — and (b) dropped A's Dish-level text. Both are fixed:

- **Combine** (Dish Detail → Add Recipe → Use a Food Bible Recipe, offered for any owned Recipe on another Dish): `set_dish` moves the Recipe to B's identity (content and Recipe History unchanged), then `DishIdentityStore.combine(A, into: B)` runs as one synced edit:
  - A's cooks move to B with their **IDs, ranked items, comparisons, assessments, photos, tags, cook notes, cooked dates and Recipe-used snapshots unchanged** (all evidence keys on cook / ranked-item / Recipe IDs, never on the Dish). They take B's next free sequence numbers, so only "Version N" fallback labels change. Global ranking order and scores never change.
  - A's Dish text fills B's empty fields (description, Cuisine, Source); conflicting Private Notes are appended; a conflicting Source is kept as an "Also from:" note. Nothing the user wrote is dropped.
  - A is deleted (synced tombstone). Nothing else referenced A: posts, shared-cooking events, reactions and provenance reference cooks, ranked items or Recipes.
- **Not combined automatically:** similar names, or two Dishes the user never said are the same. Combining is always an explicit user act.
- **Evidence for Personal Cooking Intelligence:** after combining, remake counts (cooks per Dish ID), taste/flavor preferences (ranked items + dated reactions), Course/Cuisine/ingredient preferences (Dish + cook snapshots + Recipe content), Recipe effectiveness (`recipe_cooks` revision → cook outcome), cooking improvement over time (cook dates per Dish), Discover recommendations and estimated cooking ability all read one consistent Dish identity. No merge alias table is stored: nothing outside the account graph referenced the removed identity, and the cooks themselves carry the history.

### 3.5 Integrity rules and repair (November 18, 2026)

**Root cause of "one Recipe on several risottos" (owner report).** Read-only audit of the hosted project: every owned Recipe has a Dish identity, the one legacy family link agrees with it, and no cook link or completed Recipe cook points at another Dish's Recipe. The owner's live "Risotto" Dish holds three cooks — *Butternut Squash*, *Mushroom*, *Pea and mahi mahi* — and one Recipe, *Butternut Squash Risotto*. Different dishes were logged as cooks (Cook Again) of one Dish, so that Dish's Recipe correctly appeared for all of them. Separately, three transitional server paths could attach a Recipe to the wrong Dish (`recipes dish` legacy fallback, `share_options` legacy step, legacy-link writes on `complete`/`attach`); none had affected hosted data.

**Rules (enforced).**
- A Dish shows only the owned Recipe whose `dish_id` is that Dish. Titles, tags, cuisine, source, ingredients and legacy family links never create or display an association.
- A Recipe moves to another Dish only through an explicit act (Add Recipe → Use a Food Bible Recipe, which combines the two Dishes, §3.4); `set_dish` on a Dish that already has a Recipe is refused (`PT409`).
- Composer Recipe for a cook: the cook's exact snapshot (`recipe_cooks`), its exact link, then its Dish's own Recipe.
- **Separate Cooks** (`SeparateCooksSheet`, Dish page and ⋯; Nov 18 revision): lists every cook of the Dish, marks the cook made from its Recipe, and lets the owner separate any cooks into new Dishes, rename the Dish that stays, and optionally put them all in one folder. Each move uses `DishIdentityStore.move`, the explicit repair when a cook belongs to a different Dish. The cook keeps its ID, ranked item, comparisons, photos, tags, notes, cooked date and Recipe-used provenance; the new Dish takes its course and the original Dish's Cuisine; Dish text, the Recipe and earlier posts stay with the original Dish. It can also join an existing Dish. Ranking order and scores never change. The original Dish always keeps at least one cook (an only cook is renamed in Edit Cook instead).
- Edit Cook's Dish name renames the Dish for **all** its cooks; with several cooks it now says so and points to Separate Cooks (the owner's risotto was renamed this way).
- **Grub Rank views (December 11, 2026):** **Dishes** (default) lists one row per Dish at its best cook, numbered by Dish position; **All Cooks** lists every ranked cook at its global rank; **Grub Folders** (gated; hidden in the app since December 16, 2026, owner request) lists folder cards. All three read the same frozen order; nothing is re-ranked or stored. Recipe → Dish navigation resolves by Dish ID and leads with the Recipe's own cook.
- Rank a Dish never merges by name: when the typed name matches a ranked Dish, the form offers *Add Another Cook of …*; otherwise a new Dish is created.
- Server migration `20261120171728_dish_recipe_integrity` (deployed November 20, 2026; local `20261118160000`) removes the `dish` legacy fallback; `20261121161847_recipe_share_option_integrity` (pending, deploys with Codex's share-option migration) removes the `share_options` one. Together they remove the legacy fallbacks above, skips new legacy links that disagree with identity, and gives a Dish only to a Recipe whose single legacy link proves it. Ambiguous cases stay unassigned for explicit linking. No row is deleted.

### 3.6 Unlink Recipe and Recently Deleted (November 20, 2026)

Owner P0 after a Recipe was deleted when only unlinking was intended. The model: a Recipe has zero or one Dish (`recipes.dish_id`), both can exist alone, and links are never inferred from names. **Since December 10, 2026 (owner decision D6, migration `20261210185512_recipes_per_cook`) a Dish may hold several of its owner's Recipes and a cook can point at its own Recipe (`cooking_attempts.recipe_id`)**: a cook opens its exact made-from Recipe, else its own `recipe_id`, else the Dish's Recipe when there is one; the Dish's Recipe tab offers a chooser when there are several ([DISH_ORGANIZATION_PLAN.md](DISH_ORGANIZATION_PLAN.md) §4a). This supersedes "a Dish has zero or one Recipe" and "cooks of one Dish share its Recipe".
- **Unlink from Dish** (Recipe menu, owner, Recipe on a Dish; never styled destructive) clears only the association (`api.recipe_library('unlink_dish')`). The Recipe stays in Food Bible with its photos, Recipe History and cook provenance; the Dish keeps its cooks, scores and rankings. Confirmation says so.
- **Delete Recipe** names the Recipe in its confirmation, says what happens, and offers Unlink as the alternative when the Recipe has a Dish. It never deletes Dishes, cooks or rankings.
- **Relink (Build 7, owner P0 after Build 6).** A Recipe without a Dish shows **Choose a Dish** in its menu (the shared Dish picker, offering only Dishes without a Recipe; `recipes.set_dish`, which refuses a taken Dish with `PT409`). A Dish without a Recipe offers unlinked Recipes ("Not on a Dish") in **Add Recipe → Use a Recipe**. Deleting a Recipe never removes its Dish, even an uncooked one, so Restore can reattach it. Deleting a Dish **does** delete its Recipe (owner decision, January 2, 2027; §3.7).
- **Build 6 root cause:** the device-only endpoint allowlist (`SupabaseAccountBackend.socialEndpoints`) lacked `recipe_library`, so Unlink and Recently Deleted failed before any request while fixtures passed. `SocialEndpointAllowlistTests` now checks every endpoint the app calls.
- **Recently Deleted** (Food Bible, end of My Recipes): a deleted Recipe is copied with everything that would cascade (revisions, saves, activity, cook and Dish links, post attachments, forks) into `recipe_trash` by a delete trigger, for 30 days. **Restore** reinserts the same ID, content, revision and history, and reclaims its Dish only when that Dish still exists without another Recipe. **Delete Permanently** is separate and confirmed. Expired copies go on the owner's next delete or visit; account erasure keeps none. Photos stay referenced (so not cleaned up) only while restorable. Recipes are server-authoritative, so sync cannot resurrect or erase them.
- Deployed and enabled November 20, 2026 (`20261121023911_recipe_unlink_and_recently_deleted`, flag `recipe_recovery`). On a server without it the flag must stay off: Delete then says it is permanent and Unlink is hidden. The trash table is generic enough to become the pattern for other entities later; no other entity uses it in V1.

### 3.7 Connected deletes (owner decision, January 2, 2027)

A Dish, its cooks, their posts on The Pass and its Recipe are deleted together, from either end, always behind a confirmation that says what goes. One implementation: `DishDeletion` (wording in `DeletionCopy`).
- **Delete Dish** (Dish page ⋯): removes the Dish and every cook with its ranking evidence as one synced edit (`CookingStore.deleteDish`), and moves the owner's Recipes on that Dish to Recently Deleted for 30 days. The server retires the cooks' posts when the edit syncs (`retire_social_cook`); posts already on screen go at once.
- **Delete Cook** (Dish page ⋯, only when the Dish has several cooks): removes one cook and its post. The Dish, its other cooks and its Recipe stay.
- **Delete Post** (The Pass and the post page) asks whether to delete from Grub Rank too: *Delete Post Only*, *Delete Post and Dish*, and with several cooks *Delete Post and This Cook*. When the cook isn't on this iPhone only the post can be deleted.
- Recipes are deleted first because they need the server; if that fails, nothing is deleted. Waiting Recipe-box text for the Dish is dropped, so it can't recreate the Recipe.
- Never touched: Recipes on other Dishes or on no Dish, Components, and other people's own copies or versions. Someone who only saved the Recipe sees *Recipe unavailable*, as with Delete Recipe. Restoring the Recipe later brings it back without a Dish (Choose a Dish relinks it).
- **Delete Recipe** still deletes only the Recipe; the Dish, cooks and rankings stay.

## 4. Cooking Attempts: final terminology and naming

### 4.1 Words

| Concept | Code / docs | User-facing (final) | Retired user-facing wording |
| --- | --- | --- | --- |
| One cook of a Dish | `CookingAttempt` (Cooking Attempt) | **cook** (singular); counts read "3 cooks" | "version" as the noun for the thing |
| Its user-chosen name | stored `versionTitle` / `version_title` | **Cook Name** (field label); shown as the cook's name | "Version Title" |
| Fallback when unnamed | `sequenceNumber` | **Cook N** (e.g. "Cook 2"; November 29, 2026) | "Version N" (legacy; still stored in older post snapshots and read as "Cook N") |
| Making the Dish again | New Version flow | **Cook Again** | "New Version" |
| Cooking from a Recipe | Recipe-origin cook | **Rank My Version** (approved vocabulary; your cook is your version *of the Recipe*) | — |
| Grub Rank projection | `RankingsDisplayMode.topVersion` / `.allVersions` | Off: one row per Dish (its top cook). On: **All Cooks** | "All Versions", "Top Version" |
| Recipe revisions | `recipe_revisions` | **Recipe History** (overflow item and screen title); a single entry is a "revision" | "Version History" |
| Changing a cook's name | — | The **Cook Name** field in Edit Cook (no separate Rename action) | "Rename" |

"Version" remains only in the Make My Version and Rank My Version actions. Posts written before November 29, 2026 (and new posts, whose snapshot the server still writes as "Version N") display through `CookName.displayed`, which reads an exact "Version N" as "Cook N"; stored values and `RankedItem.name` caches are never rewritten for this.

### 4.2 Naming behavior (Decided; for the rebranding stage)

- **Storage is unchanged.** The name *is* the existing `versionTitle` (SwiftData) / `version_title` (Supabase, ≤200 characters, synced). Don't rename the stored property: renaming a SwiftData attribute is a migration with no benefit. Add a `cookName` accessor if it helps readability.
- **Normalization:** `CookName.normalized` trims, collapses internal whitespace runs and bounds the name at 200 characters (`CookingDraft.cleanTitle` uses it). An empty name becomes nil and returns to the fallback. Names are not unique: two "Spicy" cooks are allowed, because identity is the UUID.
- **Display name** = custom name, else "Cook N", where N = the stored `sequenceNumber`. That number is stable, so it is never renumbered after deletion, and a gap such as "Cook 1, Cook 3" is acceptable and honest. A lone unnamed cook shows **no** label (existing meaningful-label rule). Once a second cook exists, an unnamed first cook shows "Cook 1". Legacy imports follow the same rule.
- **Ranking independence:**
  - Comparisons, assessments, reactions, unlock eligibility, Recipe-used snapshots and links all key on `CookingAttempt.id` / `RankedItem.id`, never on the name.
  - `RankedItem.name` is a display cache of `displayName`. `CookingStore.rename` refreshes it for that cook; creating or deleting a cook refreshes siblings whose fallback visibility changes (a lone first cook caches "Dish", then "Dish — Version 1" once a second cook exists). Strengths, uncertainty and evidence are never touched (`CookNameTests`).
  - Editing the Cook Name is an ordinary Edit Cook change staged as `editCook` through the outbox. It never starts a re-rank and never posts.
- **Snapshots stay snapshots:** published posts and rank-at-sharing records keep the name they were shared with. Recipe-used content is untouched. Search matches the current display name (custom or fallback).
- **Where names appear:** Grub Rank rows, Dish Detail cook list, the comparison screen (Dish + name), the result screen, the Cook Again chooser, the Dish picker, share cards and the composer (per their existing snapshot rules), and accessibility labels ("Spicy Version, cook of Chili").
- **Suggested names:** none. The field is labelled "Cook Name (optional)"; when the cook would show a fallback, a hint below reads "Leave blank to show Version 3."  No date- or Recipe-derived automatic names, because they would read as the user's choice.

### 4.3 All Cooks — validation and placement

**Superseded November 18, 2026 (owner decision):** Grub Rank always lists every ranked cook at its true global rank; the Top / All Cooks toggle is removed and the stored `RankingsDisplayMode` preference is no longer read (raw values kept harmlessly). Dish Detail's Cooks section is unchanged. The text below is historical.


- **Placement:** keep the Stage B slot (Grub Rank row 3, `SGBrowseToggle`, after Sort). Off = one row per Dish showing its top cook. On = every cook at its true global rank. Dish Detail shows a **Cooks** section listing all of the Dish's cooks with rank, gated score, date and name, so the toggle mainly serves cross-Dish browsing.
- **Validation:** "All Cooks" matches "Cooks" on Dish Detail, the "3 cooks" counts and "Cook Again", which together make a single vocabulary. **Risk:** "cooks" can be read as people. In context (a Dish ranking whose people are "Sous Chefs") it reads as attempts, but the spoken label must remove the ambiguity: **"Show All Cooks of Each Dish"**. If owner acceptance still finds it ambiguous, the fallback is "Every Cook". No other alternative is kept open.
- **Other copy changed in D1:** Dish Detail section "Cooks" with a Cook Again button; the creation menu's Cook Again ("Make a saved Dish again"); navigation titles Cook Again / Rank My Version; Recipe History with "Revision N" entries; score-unlock copy counts cooks ("6 / 10 cooks ranked"); the share achievement reads "BEST COOK YET".
- **Storage:** `RankingsDisplayMode` raw values ("Top Version" / "All Versions") are persisted in UserDefaults under `StayGrubby.rankingsDisplayMode.v1`. Change only the display labels, never the raw values, so existing preferences survive.

## 5. As written vs as made

Recipe fields describe the Recipe **as written**. Cooking Attempt fields describe what the user **actually made**. Dish fields describe the food identity. Storage placement of existing values does not move, and nothing is backfilled or inferred.

| Field | Dish (food) | Recipe (as written) | Cooking Attempt (as made) | Notes |
| --- | --- | --- | --- | --- |
| Name / title | Dish name | Recipe title | Cook Name (§4) | Displayed independently; never auto-synced |
| Course | default | Recipe Course | snapshot | Unchanged |
| Cuisine | ✅ | ✅ | — | Unchanged |
| Source / inspiration | manual Source | Source / original creator | — | Outside source and in-app credit are kept apart; a Source set on a Dish or its Recipe fills the other only when that one is empty |
| Description / notes | Legacy Dish description preserved; Dish Private Notes | Recipe description, tips | Canonical public Cook description + private cook notes | Private notes never public; no sibling caption fanout |
| **Contains** | — | Contains / Possible (reviewed assessment) | Contains | Shown per side with labels; never merged into one claim |
| **Dietary — Diet** (Dairy-Free, Gluten-Free, Vegan, Vegetarian) | — | **Implemented (Stage F)** `dietary` in `RecipeContent`: author-selected only | ✅ existing | The Recipe value says the Recipe *as written* fits that diet; the cook value says what was actually made |
| **Dietary — Certification** (Halal, Kosher) | — | **Never** on a Recipe | ✅ existing | Certification depends on products, supervision and kitchen. It is a fact about the cook, so it is never inferred and never attached to written instructions |
| Photos | — | Recipe photo | cook photos | Ownership unchanged |

**Recipe Diet field rules:**

- It is an additive optional key in the Recipe content JSON. It is part of revisions and post pinning like every other content field.
- **Suggested from ingredients (owner decision 13, supersedes "author-set only"):** when a Recipe is imported/organized, `RecipeDietInference` (deterministic, beside the allergen assessment; Recipe Creator contract 4 is unchanged) suggests Vegetarian (no meat, fish, gelatin or unclear stock/rennet cheese), Vegan (also no dairy, egg or honey), Dairy-Free (no dairy; plant milks allowed) and Gluten-Free (no gluten grains and nothing unclear such as plain flour, soy sauce, oats, stock or seasoning blends). Unknown stays unknown, Kosher/Halal are never inferred, the import review says so, and the author can change it in the editor.
- D1 found the server previously **dropped unknown content keys silently**; `20261108171120_dish_recipe_links` accepts `dietary` additively (unique codes from `dairyFree`, `glutenFree`, `vegan`, `vegetarian`; stored sorted; Halal/Kosher rejected). **Stage F:** the Recipe editor's *Details & source* has a **Diet** row (Diet-only `DietarySelector`, with a note that product labels matter and Certification belongs to the cook); the reader shows "Diet as written"; `20261109002508_food_bible_diet_index` adds `dietary` to Food Bible index entries for the Diet filter.

**Cooking from a Recipe (prefill, user-confirmed):**

- The cook's Diet and Contains may be *preselected* from the Recipe's author-selected Diet and reviewed Contains. The user sees and confirms them. Possible is never prefilled, and Certification is never prefilled.
- After a cook is saved, editing the Recipe never changes it, and editing the cook never changes the Recipe.

### 5.1 Serving adjustment and pasted list formatting

TestFlight feedback, December 8, 2026. These are reader projections of the Recipe **as written**; they are never saved, never change a revision and never call a provider.

- **Every Recipe scales.** Before, the control appeared only when the saved yield read exactly "Serves 4" / "4 servings". Ranges, "Makes 24 cookies", "1 loaf" and missing yields had no control, and older free-text ingredient lines only scaled when they carried a recognized unit. The fix is one set of parts used by every reader (`RecipeReadingBody`):
  - `RecipeYield`: the stated yield (lower bound of a range) or, when none is stated, a starting count of 4 shown as "This Recipe doesn’t list servings". The reader can change that starting count ("Recipe serves N"); it is never saved or displayed as the Recipe's yield.
  - The accepted `IngredientParser` / `IngredientQuantity` grammar reads amounts: fractions, glyphs, decimals, mixed numbers and ranges. Older free-text lines ("2 large eggs, beaten") are read into amount and unit, and the remaining words are kept exactly as written.
  - `RecipeScaling` calculates with exact rationals, then rounds to amounts a cook can measure: eighths/thirds for cups and spoons, quarters for counts, whole pinches/dashes, and whole grams/mL from 10 up. Rounded amounts are marked "≈" (spoken "about"). Decimals stay decimals and units stay as written. A counted noun changes between singular and plural only across 1. "To taste", "as needed", "per person" and "per serving" never scale. Method steps, times, temperatures and other numbers are never read.
  - Compact reader (physical iPhone feedback, December 9, 2026): `RecipeFactsPanel` puts Prep · Cook · Total on one row (`RecipeTimeStrip`) and Yield **once** below it (`RecipeServingSelector`: the yield as written, a native − / + Stepper `recipe-servings` beside it, no card). Scaled, the line shows the new count with a quiet "Scaled from …" note and a subtle Reset (`recipe-servings-reset`) that appears only after an adjustment. A missing yield reads "Servings not stated · starting from 4" (`recipe-servings-base`, a menu to change the starting count). The panel is followed by the host's actions (Rank My Version; Save beside it for another creator's Recipe), then Ingredients and Method under section titles with counts.
  - **Pan sizes are batches.** A yield whose leading numbers are dimensions with a length unit or vessel word ("9 × 9-inch tray", "23cm tin", "one 9x13 pan") is one batch of that size, never nine servings; scaling counts batches ("2 batches (9 × 9-inch tray)"). Counts stay counts ("Makes 12 2-inch squares", "4 x 250 g burgers"), and a bracketed note after servings ("Serves 4 (9-inch pan)") keeps counting servings.
- **Pasted list formatting.** `RecipeTextNormalizer` is the only cleanup for leading bullets (• ◦ ▪ ▢ ☐ ✓ and `-` `*` `–` `·` followed by a space), numbered prefixes (`1.` `2)` `(3)`, `Step 4:` on method lines) and checkboxes. It runs on Paste Ingredients, inline multi-line paste, the Paste Recipe AI review (before the negative-quantity check, so "- 2 tbsp" is no longer rejected as −2), Continue Manually, and `preparedForSave()`. Hyphens without a following space, ranges, fractions, decimals, `7 spice`, `00 flour` and `2%` are never stripped. Recipes saved earlier are shown without markers by the reader; their stored text changes only when the owner explicitly saves.

### 5.2 Cooking videos

Owner decision, January 1, 2027. A Recipe can carry up to three videos from YouTube, TikTok or Instagram, added to new or existing Recipes.

- **Links only.** `RecipeContent.videos` holds the service, video ID, optional name and creator (about 150 bytes each). Never a video, picture or URL, so a value can only mean one video.
- **One video, never a feed.** `RecipeVideoPolicy` is the single rule for what the in-app player may load: this video's own embed address. Tapped links never open inside, and another video in the player is turned back. YouTube forbids turning off its player's links, so its suggestion on pause opens YouTube outside the app (owner decision, January 2, 2027: keep YouTube this way). When TikTok is paused, its row of the creator's other videos is replaced by Keep Watching.
- **Part of the Recipe.** Adding or removing one is a normal new revision, so copies, posts and Recipe History carry the videos they had.
- **Older app versions don't know the field.** `staygrubby.kept_recipe_fields()` lists optional fields a save keeps when they are absent; an explicit `[]` removes them. Restoring a revision without videos therefore keeps the current ones. Add any later optional Recipe field to that list.

## 6. Two lenses over one library

**Two tabs (owner decision, January 1, 2027; replaces the December 16, 2026 merge).** Grub Rank holds ranked food only: **Dishes · All Cooks** (Grub Folders joins once its gate is on). The **Recipe Box** tab holds **Recipes · Components · Saved**. "Recipes" is the former Food Bible lens, unchanged in what it lists, filters and opens; **Components** are Recipes marked `kind: "component"`, which never have a Dish, a cook or a rank; **Saved** holds other cooks' Recipes and Components you bookmarked. The tab bar is The Pass · Grub Rank · Recipe Box · My Kitchen, with + on its own to the right. A Recipe built from Components keeps its own full copy plus a **Made with** list and never changes by itself ([RECIPE_COMPONENTS_PLAN.md](RECIPE_COMPONENTS_PLAN.md)). `bible-*` identifiers stay stable; the view is `RecipeBoxView`.

| | Grub Rank (Dishes / All Cooks) | Recipes (formerly Food Bible) |
| --- | --- | --- |
| Question | What have I cooked, and how did it rank? | How do I make things? |
| Rows | Every ranked **cook** at its global rank (Nov 18: no Top / All Cooks toggle) | **Dishes with Recipe content**: one card per Dish (its name, the Recipe title when different) |
| Includes | Dishes with ≥1 ranked cook | Owned Dishes with a Recipe (cooked or not cooked yet) and authorized Sous Chef Recipes; post-V1 Saved Recipes and Want to Cook |
| Excludes | Recipe-only Dishes | Cooked Dishes without a Recipe (owner decision 3) |
| Order | Global Bradley–Terry order (frozen) plus read-only Sort | Recently Updated / Newest / Oldest / A–Z / Z–A |
| Opens | Dish Detail, with the tapped cook selected (its cook face) | The same Dish's Recipe face: the Recipe reader for that Recipe, carrying the Dish's Cooks section; a Recipe-only Dish shows "Not cooked yet" (§8.1) |

Both lenses show the same Dish identity: a Dish with cooks and a Recipe appears in both, and 86ing in one view never orphans the other (§3.2).

### 6.1 Filters per lens

Filters read the record the lens lists, use the Stage B chip/sheet grammar, and never write data, renumber or create another ranking.

| Filter | Grub Rank (as made) | Food Bible (as written) |
| --- | --- | --- |
| Search | ✅ (Dish, cook display name, Course, Dietary, Contains) | ✅ Recipe text and Dish name |
| Course | ✅ cook snapshot | ✅ |
| Cuisine | ✅ Dish | ✅ |
| Dietary | — (removed Nov 9; Food Bible owns diet depth) | ✅ "Diet" group (as written; any selected diet matches). No Certification |
| Avoid | — (removed Nov 9) | ✅ Contains + Possible |
| Contains | — (Avoid covers it) | ✅ |
| Source | — | ✅ |
| Cooked / Not cooked yet | — | **Implemented (D2):** a "Cooked" group in the Filters sheet (Cooked, Not cooked yet), derived from relationships with no new data |
| Photo | ✗ removed | ✗ removed |

**Shared components (Nov 9):** both lenses use direct `SGFilterChip`s that open one group in `SGFilterGroupSheet` / `SGFilterGroupPage` (option rows `SGSelectionRow`, `DietaryChoices`, `SGAllergenChoices`), `SGBrowseSortMenu`, and one `SGIconButton` X that appears while search or any filter is active and clears both. Grub Rank: Course · Cuisine. Food Bible: Course · Cuisine · Diet · Cooked, then Contains · Avoid · Source.

## 7. Contextual flows

### 7.1 Add Recipe — `AddRecipeFlow` (Stage F, implemented)

One flow (`AddRecipeFlow(context:)`), two sources everywhere: **Paste Recipe** (outside text → Gemini contract 4 → editable `RecipeDraft` → review → explicit Save; Scan and Share Sheet are post-V1 sources of the same pipeline) and **Add Manually** (empty draft → the same editor). Every path ends with the Recipe on exactly one Dish (§3).

| Started from | Choices | Result |
| --- | --- | --- |
| Grub Rank + → **New Recipe** | **New Dish + Recipe** (Paste / Add Manually on the same compact screen) | A new Dish with this Recipe; then **Rank it now?** — **Rank Now** (Rank My Version into that Dish) or **Not Now** (stays *not cooked yet*) |
| Grub Rank + → **New Recipe** | **Add to a Ranked Dish** → choose a ranked Dish without a Recipe → Paste / Add Manually | That Dish's Recipe side |
| Dish Detail "Add Recipe" | Paste / Add Manually / **Use One of Your Recipes** | This Dish's Recipe side; a Dish with no cooks yet also asks **Rank it now?** |
| **Rank a Dish → Recipe box** | One optional box under Name (see §7.1.1) | The new Dish's Recipe, formatted while you rank |
| Ranking result of a Dish with no Recipe | **Add a Recipe?** → Add Recipe (this flow, Dish context) / Not Now | Offered for a brand-new Dish ranked with an empty Recipe box, and for Cook Again from Dish Detail when the Dish has no Recipe; never blocks Done |

**Use a Food Bible Recipe** reconciles two identities safely: only an owned Recipe whose Dish has **no cooks** is offered. `set_dish` moves the Recipe's Dish identity to this Dish (content and Recipe History unchanged), then the now-empty uncooked Dish is removed through sync. A cooked Dish's Recipe is never moved (that would orphan its cooks), and a Dish that already has a Recipe offers View Recipe, not Add Recipe.

External-AI consent, the burst guard, cooldown-to-manual, the 40 KB bound and Recipe Creator behavior are unchanged.

#### 7.1.1 Rank a Dish → Recipe box (owner decision, December 16, 2026; supersedes the "Add a Recipe" button before ranking proposed in PR 12)

- **One box, no mode choice.** Rank a Dish shows a **Recipe** section under Name. The empty box itself carries the guidance (owner, December 18, 2026; no separate note under it): "Optional. Paste or type your Recipe any way, we'll format it while you rank." plus a one-line example ("Like: Simmer a can of crushed tomatoes with olive oil, garlic and basil for 20 minutes, then salt to taste."). AI formatting is the first option; a quiet **Write it myself instead** button under the box (owner, December 18, 2026) keeps the text out of AI and, after ranking, opens it in the Recipe editor to finish (no consent notice, no Gemini call). New Recipe offers the same order: Paste Recipe (AI) first, Add Manually second. It is optional and only appears for a brand-new Dish while signed in.
- **Continue goes straight to ranking.** The text is formatted in the background through the existing Paste Recipe path (`RecipePasteRequest` → Gemini contract 4) while the owner ranks. The first use shows the existing one-time external-AI notice; **Not Now** keeps the text unformatted for the owner to finish.
- **Accepted automatically (owner, December 17, 2026; replaces the post-result Looks good / Edit card).** The Recipe is saved to the new Dish as soon as the cook is saved and formatting finishes, and a small toast says "Recipe added. Review it anytime on the Dish's Recipe tab." It joins the new Dish because the Dish's identity is planned at Continue, and is shared with Sous Chefs by default like any new Recipe (private if its text can't be shared).
- **The Dish name never changes.** The Recipe keeps the title formatting gave it; the typed Dish name stays the Dish name (§3).
- **Original text** is kept exactly as entered and shown only in Edit Recipe ("Your original text"). It lives on this device only (`RecipeIntake.json` in the account's library, beside the shared-cooking outbox); keeping it across devices would need an additive `recipe_content` field and owner approval for that migration.
- **If formatting can't finish right away** (the AI service is busy): the `recipe-import` Edge Function itself keeps trying a Gemini overload (HTTP 500/502/503/504) within the same request: up to five retries with a short backoff (0.4, 1.2, 2.5, 4, 6 s) inside a 45 s deadline, alternating to a second Flash model (`FALLBACK_MODEL`, `gemini-3.6-flash`, low thinking) that is dropped for the request if the key can't use it; never on quota or client errors from the main model, one budget reservation (owner, December 18, 2026: two retries were not enough during minute-long overloads). The app then tries again by itself a bounded six times (5 s, 15 s, 30 s, 60 s, 2 min, 2 min) and on the next app open or sync, never endlessly. When formatting still fails after ranking, a "Recipe didn’t format" pop-up offers **Retry** (format again now, with a fresh bounded set of automatic retries) or **Cancel** (owner, December 18, 2026). It shows once per Recipe until the owner taps Retry, so background retries never stack pop-ups. Cancel keeps the text: on the Dish page, "Couldn't format it, tap to fix" opens the editor with the text in the method and the original beside it. Paste Recipe uses the same pop-up. Text kept out of AI ("Write it myself" or declined consent) gets a quiet toast instead.
- **Leaving unsaved work asks first** (owner, December 18, 2026): Cancel in Rank a Dish, Cook Again or Rank My Version, once something is entered or ranking has started, asks "Discard this Dish?" / "Discard this cook?" ("Your progress won’t be saved.", Discard / Keep Editing); an untouched form closes at once, and swipe-down is held while there is progress. The Recipe editor ("Discard this Recipe?") and Paste Recipe already asked.
- **AI first, manual beside it** (owner, December 18, 2026): New Recipe and a Dish's Add Recipe show **Create with AI** and **Create Manually** side by side on one line (`SGSideBySide`, stacked at very large text sizes); Paste Recipe shows **Create Recipe** and **Write It Myself** the same way.
- **Ranking result (owner, December 17, 2026):** just the Dish and Share. No Add a Recipe? prompt, no posting or Sous Chef status rows; "Dish posted" and "Recipe added" arrive as small toasts, shown on the result too (`BackgroundWorkToasts`).
- **AI step order (owner, December 17, 2026):** the Gemini Recipe Creator (`recipe-import` `INSTRUCTIONS`) organizes components as cooking stages in the order a home cook works ("Start the sauce", "While the sauce simmers", "Finish and serve"), interleaving independent work (the chutney while the chicken grills) for fewer dishes and less time, instead of one component per sub-recipe. It judges typical step times to order the work, and splits long hands-off dishes into named phases with a rough duration (owner, December 18, 2026: "Prep and sear", "Braise (about 3 hours)", "Finish and serve"); simple dishes stay one or two stages. Prompt only; schema, validation and the app are unchanged.
- Cancelling before the cook is saved keeps nothing. Deferred (post-launch): a "What did you change?" box on Cook Again.

### 7.2 Cook Again and Rank My Version

- **Cook Again** (Dish Detail or Grub Rank, `CookAgainFlow`) starts a new cook of *this* Dish. **Implemented (Stage F):** when the Dish has a Recipe, the first step offers **Cook from the Recipe** (a Recipe-origin cook with exact revision reservation; the cook stays on this Dish and keeps its name) or **Without the Recipe**. Nothing is preselected or recorded as used unless chosen. Offline or without a Recipe, it goes straight to the cook form, which then offers "Add a Recipe?".
- **Rank My Version** (from a Recipe) starts a Recipe-origin cook that goes into the Recipe's own Dish (§3.2). A Sous Chef's Recipe starts a new Dish of the viewer's.
- Both end in the unchanged protected flow: Initial Reaction → comparisons → result.

### 7.3 Editors

**Implemented (Stage F; entry order revised December 13, 2026, owner steer; photo stays first, December 14)** in the shared cook form (`CookingMetadataForm` + `CookingDetailsSheet`, used by New Dish, New Cook / Cook Again, Rank My Version and Edit Cook). The photo editor stays first (owner steer, December 14, 2026); fields then follow the order a cook is entered, in `SGFormSection`s, and each field's caption states its scope instead of grouping by owner:

- **Name:** Dish name (typed for a new Dish; shown, not editable, for another cook of an existing Dish; Edit Cook warns that renaming renames every cook), then this cook's Cook Name (fallback hint).
- **Notes:** this cook's public Description (the Pass caption), then the Dish's Private Notes ("Never shared", every cook of the Dish). Public descriptions belong to the specific Cook, not every cook of its parent. `CookingAttempt.publicDescription` is the local candidate canonical field; a new Cook does not inherit sibling text. Existing Dish description/captions are retained as legacy evidence until explicit owner choice. [Description contract](COOK_DESCRIPTION_INTEGRITY.md).
- **Cooked with:** Tag a Sous Chef, moved up from the end because it is part of telling what happened (shown only with a configured social profile). The same control tags a shared Recipe in Edit Recipe (December 23, 2026).
- **Details:** date cooked, the Details sheet (*Dish:* Cuisine, Source · *cook:* Course, Diet, Certification, Contains — "as made"), Grub Folders when enabled; then Post to The Pass last, next to Continue.
- **Date from the photo (owner request, December 16, 2026):** choosing a cook photo sets the date cooked automatically from when the photo was taken (EXIF DateTimeOriginal with its recorded UTC offset, else the device time zone; then DateTimeDigitized / TIFF DateTime). A caption, "From when your photo was taken", shows until the owner changes the date. Photos with no capture date (screenshots, many exports), dates before 2000 or in the future leave the date alone. The capture date is read on device only; saved and uploaded JPEGs stay metadata-stripped and no new field is stored (`LocalPhotoStore.captureDate`, `CookingDraft.usePhoto`).
- **Prefill from a Recipe:** a Recipe-origin cook preselects Diet (as written) and the Recipe's reviewed Contains, never Possible or Certification, and the form says so ("check them in Details for what you actually made").

## 8. Reusable Dish UI parts

Each part owns one record and is built by generalizing existing components (AGENTS Reuse Before Reinvention). An empty side renders as one quiet action, never as an empty section.

| Part | Built from | Used by |
| --- | --- | --- |
| `DishIdentityHeader` — name, cook name, score, rank | `SGEyebrow`, `ScoreBadge` | Dish Detail |
| `DishCooksSection` — cooks with name, rank, gated score, date; Cook Again | `SGCookRow` | Dish Detail, the Recipe face |
| `DishRecipeRow` — "View Recipe" (or Add Recipe: Paste / Add Manually) plus the cook's "Recipe used" revision when it differs | `RecipeInlineAction`, `RecipeSnapshotView` | Dish Detail |
| `CookName` — display-name resolver; the name is edited in Edit Cook | `CookingAttempt.meaningfulVersionLabel` | Every place in §4.2 |
| `DishEditMenuItems` — Edit Dish, then Edit Recipe (owner's Recipe) or Add Recipe (no Recipe yet) | Dish page ⋯ (both tabs), own post on The Pass ⋯ | December 13, 2026: one edit group wherever a Dish is edited |
| `DishActions` — overflow: `DishEditMenuItems`, Re-rank, Post to The Pass, Private Notes, Delete | overflow menus | Dish Detail; the Stage C sharing model plugs in here |
| Recipe row — thumbnail, the Dish name, the Recipe title when it differs, cuisine and time, cook status, the Dish's best-ranked score (December 17, 2026: Grub Rank-style rows replace the two-column cards) | `CookbookRow`, `SavedRecipeRow` on `CookbookRowLayout`, `sgPhotoFrame(.thumbnail)`, `ScoreBadge` | Grub Rank → Recipes (mine and Saved), Kitchen Recipes |
| `AddRecipeFlow(context:)` (F) | `RecipeCreationChoice`, `RecipeImportView`, `RecipeEditor` | §7.1 |
| `CookEditor` (F) | `CookingMetadataForm`, `CookingDetailsSheet`, `SGOptionSheet`, `SGFormSection` | §7.3 |

### 8.1 The Dish page — Dish and Recipe tabs (current; Connected UI Phase 1, November 15, 2026; unified design December 9, 2026; Cooks folded into Dish December 10, 2026)

- **One canonical Dish page** (`DishView`; `AttemptDetailView` is the compatibility entry for every cook route). A shared header shows the hero photo, Dish name, score and global rank. The header photo is fixed for the page; switching tabs never changes it (MVP stabilization, November 16, 2026):
  - **Opened from a cook:** that cook's photo.
  - **Otherwise:** the Recipe's own photo, else the Dish's representative cook photo. This is the same rule as the Dish's Food Bible card, so the card and the page match.
  - **Recipe photo unavailable:** falls back to the Dish's cook photo, never an empty frame.

  Every option references one stored asset, never a copy. The header is the shared `FoodIdentityBlock` (also used by a post on The Pass): Dish name, the cook's name, and on the right the shown cook's score medallion with "#N in Grub Rank" — that cook's own global rank, the same number as its Grub Rank row and its All Cooks "#N" (December 10, 2026; previously the Dish's best-cook position, which mismatched for repeat cooks). Scores belong to cooks; there is no Recipe score. A native segmented slider **Dish | Recipe** sits directly under the header photo and pins under the navigation bar once the page scrolls (owner steer, December 10, 2026; replaces the December 9 slider pinned from the top); Recipe appears once the Dish has a Recipe (or the load failed), so a Dish without one shows a single *Add Recipe* row and no empty tab (UX pass, November 29, 2026). The slider is the only route between them: the Dish tab has no *View Recipe* row and the Recipe tab no *Dish details* row. All tabs read state the page already holds: the Dish's Recipe (`recipes dish`) is shown from the account read cache when known and refreshed in the background only when stale, on refresh or after a change, so switching is immediate and makes no request. The toolbar follows the tab: `DishActions` on Dish, Recipe sharing and owner management on Recipe, except that both menus start with **Edit Dish** and **Edit Recipe** (the owner's Recipe only), so either edit is one tap away on either tab (owner steer, December 10, 2026). Edit Dish opens the shared cook form (titled *Edit Dish*; *This Dish*, then the shown cook).
- **Dish** (same order as a post on The Pass): one quiet metadata line (Course · Cuisine · Date Cooked, `FoodMetaLine`) and dietary tag chips, the cook's description, the Dish's statistics on one unboxed line (`DishStatsRow` → `SGStatLine`: **4 Your Cooks · 12 Sous Remakes · 8.7 Avg. Score**; Your Cooks = eligible ranked cooks of this Dish, Sous Remakes = server count, Avg. Score = mean of those cooks' displayed scores, "—" while locked or unscored), then **Cook Again** and **Share**. Then *Add Recipe* when there is none, the exact "Recipe used for this cook · revision N" when it differs, provenance, Source, private notes, and allergens last as one plain **Contains: …** line (`ContainsLine`, no repeated safety text). A Recipe-only Dish shows *Not ranked yet* with Rank My Version.
  After the shown cook's details: **All Cooks** in Grub Rank order (`DishCooksSection`; the shown cook checked, every other row opens that cook's own page with its own name, score, rank and notes; "Recipe rev. N" where the revision was recorded), *Separate Cooks*, then Dish Variations — Dish → its cooks → related Dishes, each keeping its own ranking.
- **Recipe:** under the title, *From this Recipe* statistics (your cooks recorded as made from this Recipe, their average score, and the owner's Sous Remakes of it; hidden when unknown, never the Dish's numbers), then the shared reader (`RecipeReaderContent`, the same component as the standalone `RecipeDetailView`) without repeating the header; ingredients, steps, serving scaling, attribution, revision and visibility, Rank My Version, and no separate Makes line: the cook count lives in the shared header. No Recipe yet: **Link a Recipe** (`AddRecipeFlow`).
- **Routes:** Grub Rank rows, My Kitchen and cook lists open the Dish page on Dish. A Food Bible card for an owned Recipe whose Dish is on the device opens it on Recipe (the same page, so the slider reaches Dish and Cooks); otherwise the standalone reader, which offers *Open [Dish]* for an owner's Recipe with a local Dish. The Recipe's footer links **Recipe History** for its owner. Other creators' Recipes, Saved Recipes, deep links and The Pass's post Recipes use the standalone reader, which checks live access.
- **Post Recipes (November 29, 2026):** a post carries a Recipe only through `post_recipes` (explicit attachment). Publish attaches the Cook's/Dish's Recipe when it is already shared with Sous Chefs; for Recipes written later, the author's device attaches them to the author's own posts (`PostRecipeRecovery`, same rule, existing `recipes share_post`). Private Recipes are never attached automatically.
- **The Pass** (formerly Grub List) shows intentionally posted cooks only. Recipe-only activity (`recipe_created`) is never shown and the client no longer models it (`PassPage`); a cook post can still offer its Recipe.
- History: D2 (`9b28a33`) shipped a multi-Recipe Recipes section with Main Recipe; it was replaced the same day by this model. `20261108210256_food_bible_dish_resolution` (deployed) remains the fallback resolution for Recipes without a Dish identity.

## 9. Evidence preserved for Personal Cooking Intelligence

- **Cooked, known and intended stay separate:** cooks, Recipes, and post-V1 Saved / Want to Cook. A Recipe-only Dish is never counted as cooked.
- **As written vs as made** (Diet and Contains on both sides) is stored separately. The difference itself shows substitutions.
- **Used vs the Dish's Recipe:** only `recipe_cooks` means "cooked from this revision". A Dish's Recipe (`recipes.dish_id`) is how the user makes the Dish now; the difference over time is cooking history (remake counts, substitutions). Transitional associations are not evidence.
- **Dated reactions** (Codex) record *when* evaluations happened. Cook names are user labels, not evidence, and are never interpreted.
- **Food-level fields are current state.** Renaming a Dish or changing its Cuisine applies to every cook (known limit). Capture an "as cooked" value going forward only if a real feature needs it.
- **Context** (Collection, shared cook, Recipe origin) stays an explicit relationship.

## 10. Future compatibility (post-V1; nothing here is authorized)

| Feature | Fit |
| --- | --- |
| **Saved Recipes** | An owner-private, revocable bookmark to a Sous Chef's Recipe, shown in a Food Bible "Saved" segment. Rank My Version on it creates an owned cook with creator credit, never a copy or an owned link. Save a Private Copy stays a separate explicit action |
| **Want to Cook** | An intention targeting a Dish ID (cooked or Recipe-only), resolved by a later cook. No separate Food identity is needed: the Dish UUID covers both. The dormant `recipe_tickets` covers Recipes only |
| **Collections** | **Built as Smart Collections (§10.1), gated** |
| **Contextual rank boards** | A filtered projection of the **one** global ranking (Collection, Cuisine, shared cooking). Never a separate fit, evidence set or manual order. Whether a board shows board-relative positions is an owner decision for that feature |
| **Scan Recipe / Share Sheet** | Extra Import Recipe sources (on-device text recognition; an authenticated app-group handoff). Same Gemini → review → Save path; disclosure covers photo-derived text |
| **Discover / statistics / remake counts** | Count explicit cooks per Dish ID and used snapshots per the audit's definitions |
| **Dish sharing** | Shares one Dish ID: its cooks (per existing post rules) and, when shared, its Recipe |
| **Aggregate score and "made by N people"** (owner idea, not built) | A shared Recipe/Dish page may later show an aggregate score and how many people have made it. Dish IDs are private per account, so cross-person aggregation keys on the **shared Recipe UUID** and exact-use provenance (`recipe_cooks`), counting each person once, and only from cooks whose owners' sharing/consent allows it, with a minimum-count threshold. The score input is each person's displayed (gated) score for their best cook of that Recipe, never raw strengths or comparisons across people (rankings are personal and not comparable). Gated behind the `dish_aggregate_scores` feature flag (off); needs privacy/disclosure review before any UI |

### 10.1 Dish Variations — Smart Collections (built November 18, 2026; deployed and enabled November 20, `dish_collections`)

> **Renamed Grub Folders (owner decision, December 10, 2026; Phase 1 of [DISH_ORGANIZATION_PLAN.md](DISH_ORGANIZATION_PLAN.md)):** the same labels, unchanged in storage, now read *Grub Folders* (New Folder, Add to Folder, Edit Folder, Remove from Folder). A different take on a Dish is a cook with a Cook Name; Dishes that are really one are joined with **Combine Dishes** (engine built December 10; UI and Recipes-per-cook pending). Below, read "variation" as "folder".

User-facing name **Dish Variations** (owner decision, November 18, 2026), e.g. the *Risotto* variation holds Butternut Squash Risotto, Mushroom Risotto and Pea and Mahi Mahi Risotto as three independent Dishes. The name is presentation only (`DishVariationCopy`); storage, sync, flags and identifiers keep `collections`.

**Dishes are identities. Collections are organization. Cooks are attempts. Recipes are instructions.**
- A collection is a label in `Dish.collections` (`dishes.collections text[]`, ≤20 labels of ≤40 characters, case/diacritic-insensitive uniqueness). No folder table: membership, counts, photos and the ranked comparison are derived from Dishes and the one global ranking.
- A Dish may be in several collections; Recipe-only Dishes may be members. Collections never create, merge or copy a Dish, cook, Recipe, photo or ranking row, and never infer Recipe links. Course and Cuisine stay separate metadata.
- Membership belongs to the Dish. Add a Recipe offers it only once the Recipe's Dish exists (Food Bible Recipes always have one, §3.2), so no Dish is created just to hold a label.
- Create Variation / Edit Variation (name plus a Dish checklist), Rename, Delete and Remove from Variation rewrite only labels, each as one synced edit (`DishCollectionStore.setMembers`). Renaming to another variation's name is refused rather than merging them. Unchanged saves write nothing; browsing writes nothing.
- **V2 (November 21, 2026).** Cards show the cover photo, Dish count and **average score**: the mean of each Dish's best eligible cook score, each Dish counted once, unscored Dishes left out ("Avg 8.4 · 3 of 4 scored"; "No scores yet"; "Scores unlock at 10 cooks" while locked). It is derived on every render from existing ranking data, never stored or synced, so score and membership changes show at once with no cloud writes.
- The variation page *is* Grub Rank scoped to the variation (`CookingRankingView(variation:)`): the same ranked Dish rows, photos, scores, search, filters and sort, numbered 1, 2, 3… within the variation by each Dish's best cook, then "Not ranked yet" Dishes. It keeps the navigation bar (title, back to all variations, ⋯ Edit/Delete Variation); Remove from Variation is on each row. It is a filtered presentation, not a new ranking; personal scores are never compared across people.
- Sync: the Dish row always sends `collections`; servers without the column ignore it, and an empty list equals an absent key in graph comparisons. The gate must stay off on any server without `20261120150047_dish_collections`, because an older server would drop labels and its restored graphs would disagree with the device. The migration was deployed independently of the other pending migrations: it patches only the two sync functions, whose hosted bodies were verified byte-identical to its predecessor (`Backend/tests/dish-variations-standalone.test.mjs`). Enabling is one `feature_flags` row (`dish_collections`, audience `everyone`, set November 20); builds without this code ignore it.

## 11. Per-cycle architecture check (one-Dish identity)

- **A. Requirements:** one user-facing Dish across Grub Rank and Food Bible; no relationship management; exact cook provenance kept.
- **B. Reuse:** existing `dishes` rows and sync, `recipes`, `recipe_cooks`; one added column. No merged table.
- **C. Intelligence value:** a stable Dish ID ties Recipe revisions, cooks, remake counts and photos together.
- **D. New data justified:** `recipes.dish_id` (+ unique per owner). Nothing speculative.
- **E. Privacy:** Dish IDs are owner-private (cards expose `dishID` only to the owner); The Pass no longer shows Recipe-only activity.
- **F. Scalability:** one indexed column; per-entry lookups bounded by `library_index` pages.
- **G. Docs/tests:** this document, the architecture overview, roadmap, UI architecture, release gate; backend `dish-recipe-identity` test; app unit/UI tests.

## 12. Still open (decide in the named stage, not blocking)

- Board-relative positions on future contextual rank boards (post-V1 feature).
- ~~Whether to also show the Recipe on Grub Rank rows~~ — **decided: no.** Grub Rank rows stay cook-focused; View Recipe lives on Dish Detail.
- When to retire the transitional association tables (§3.3) — a later authorized cleanup (since `20261120171728` they no longer influence what a Dish shows).
- Recipe reservation expiry and snapshot retention after explicit cook deletion (privacy decision, carried from the audit; V1 release gate).
