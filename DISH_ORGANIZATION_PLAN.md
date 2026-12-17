# Dish organization plan: Grub Folders, Combine Dishes, no Variations

> **December 16, 2026 (owner):** Grub Folders are hidden in the app for now, not deleted. `FeatureFlag.hiddenInApp` treats `dish_collections` as off, so every folder entry point disappears while stored labels keep syncing. Remove it from that set to turn folders back on.

**Status:** planned (December 10, 2026); owner decisions answered December 10 (§10). Plan only: no code, no migration. Nothing here is current behavior until a phase lands and the owning documents ([FOOD_ARCHITECTURE.md](FOOD_ARCHITECTURE.md), [UI_ARCHITECTURE.md](UI_ARCHITECTURE.md), both roadmaps, [AGENTS.md](AGENTS.md) vocabulary) are updated.

**Owner direction (Guy, December 10, 2026).**
1. Drop **Dish Variations** as a separate concept. A different take on a Dish is just a **cook** with an optional Cook Name and notes.
2. Keep a way to make personal categories: **Grub Folders**, user-made groups any Dish can go into.
3. **Combine Dishes** from the main list: multi-select Dishes (for example Mushroom Risotto, Butternut Squash Risotto, Pea Risotto) and combine them into one Dish. Their cooks become cooks of that Dish. The user picks one of the existing names or types a new one.
4. Grub Rank **+** asks New Dish or New Cook; a new cook is automatically in all of the Dish's folders; Edit on a Dish always offers Edit Dish and Edit Recipe on both tabs.

## 1. Audit: what exists today

| Area | Current state | Consequence for this plan |
| --- | --- | --- |
| Dish Variations | Built as Smart Collections (FOOD_ARCHITECTURE §10.1): a label list `Dish.collections` ↔ `dishes.collections text[]` (≤20 labels of ≤40 characters per Dish). No folder table. Flag `dish_collections` enabled for everyone since November 20. The word "Variation" is presentation only (`DishVariationCopy`). | Variations already **are** folders under the hood. Becoming Grub Folders is a copy and placement change. **No data migration, no schema change, no label is touched.** |
| Variation page | `CookingRankingView(variation:)`: Grub Rank scoped to the label, numbered by each Dish's best cook, average best-cook score on cards. | Reused unchanged as the folder page. |
| Combining two Dishes | `DishIdentityStore.combine(_:into:)` (§3.4): moves every cook with its ID, ranked item, comparisons, photos, tags, notes, cooked date and Recipe-used provenance; fills empty Dish text; appends Private Notes; tombstones the source. One synced edit (`combineDishes`). Only reachable from Add Recipe → Use a Food Bible Recipe. | The engine for Combine Dishes exists for two Dishes. It needs an N-Dish form, a chosen name, a Recipe choice, and two gaps fixed (below). |
| Gaps in `combine` | (a) The source Dish's **folder labels are dropped** (not unioned). (b) The source Dish's own Recipe is not handled: it would point at a tombstoned Dish (hidden by rule, but not cleanly unlinked). | Both must be fixed before the UI ships (Phase 2). |
| Splitting cooks | Separate Cooks (`DishIdentityStore.move`, §3.5): moves chosen cooks to a new or existing Dish, lossless, ranking-neutral. | This is the long-term "unmerge". |
| Ranking | Bradley–Terry evidence, comparisons, assessments, unlock and calibration key on cook / ranked-item IDs. `RankingEngine` has no Dish awareness. Signature Dishes are the top three **cooks** (`ProfileSnapshot.topFoods`). | Combining never changes any cook's rank, score, unlock state or the Signature Dishes. |
| Dish-level numbers | All Dishes numbering (`RankingsPresentation.dishPositions`), Dishes Ranked count, Dish page Your Cooks and Average Score (`DishStats`), folder card averages: all derived on render. | These recompute by themselves after a combine. Nothing is stored. |
| Sous Remakes | `api.sous_remakes` counts, per Dish, remakes whose source cook's **current** `dish_id` is the Dish (and Recipe-based remakes via `recipes.dish_id`). | A combined Dish automatically carries the remakes of every cook moved into it. See §5 for the remaker-side effect. |
| + menu and Edit | Implemented and verified December 10 (Phase 0): + shows New Dish / New Cook (New Cook opens the Dish picker, then Cook Again); Edit Dish and Edit Recipe sit at the top of ⋯ on both Dish page tabs. | Covered by that change; listed here only for completeness (Phase 0). |
| Hosted data | The read-only fingerprint query (Dishes, Dishes with labels, distinct labels, cooks, multi-cook Dishes, Recipes on Dishes) could not run on December 10 (database not reachable through the connector). | Capture it before Phase 2 owner acceptance (§9). |

## 2. Concepts after the change

**Dishes are identities. Cooks are attempts. Grub Folders are your organization. Recipes are instructions.**

- **Dish**: one real-world thing you make. Unchanged.
- **Cook**: one time you made it. A variation in how you made it ("with peas", "brown butter") is the **Cook Name** plus cook notes. Cook Again is how you record it. No separate Variation object.
- **Grub Folder**: a personal group of Dishes (Risottos, Date Night, Holiday). A Dish can be in several folders; Recipe-only Dishes can be in folders. Folders never create, merge or copy anything.
- **Combine Dishes**: an explicit act saying "these were really one Dish". The only way two Dishes become one.

The Dish page's current one-line explanation (`DishVariationCopy.distinction`) becomes: *"Made it differently? Cook Again and give the cook a name. Folders group Dishes however you like."*

## 3. Data model

**No new tables, columns, RPCs or migrations.**

| Need | Storage | Notes |
| --- | --- | --- |
| Grub Folders | Existing `dishes.collections` / `Dish.collections` | Identifiers, sync keys and the `dish_collections` flag keep the `collections` name (as they did for "Variations"). Only `DishVariationCopy` (renamed `GrubFolderCopy`) changes. |
| New cook in all folders | Nothing | Folders belong to the Dish, so every cook (new or old) is already in every folder of its Dish. |
| Combine Dishes | Existing Dish/cook rows, tombstones and `recipes.dish_id` | N-way generalization of `DishIdentityStore.combine`, one synced edit. |
| Unmerge | Existing Separate Cooks | No merge-history table (§6). |

Per-cycle check: **A** owner-requested; **B** reuses labels, combine, move, set_dish/unlink; **C** combining improves remake counts and Dish-level intelligence (one identity per real Dish); **D** no new fields justified; **E** no new collection, visibility or retention; **F** no added storage or polling; **G** this plan, then FOOD_ARCHITECTURE §3.4/§10.1, UI_ARCHITECTURE, roadmaps, AGENTS vocabulary as phases land.

## 4. Combine Dishes: exact behavior

**Inputs:** two or more of the owner's live Dishes (at least one cook in total), the chosen name (one of theirs or a new one, normalized like a Dish name, ≤200 characters), and, only when needed, which Recipe stays.

**Surviving identity.** The Dish whose name was chosen survives (keeps its UUID). With a new name: the Dish that holds the chosen Recipe, otherwise the one with the best-ranked cook. The surviving UUID matters only for Recipe linking and Sous Remakes per Dish, and both follow the rules below, so this choice is never shown to the user.

**What happens, in one synced edit (`combineDishes`):**
1. **Cooks** from every absorbed Dish move to the survivor with their IDs, ranked items, comparisons, assessments, photos, tags, notes, cooked dates, descriptions and Recipe-used snapshots unchanged (existing `combine` guarantee). They take the survivor's next sequence numbers in cooked-date order.
2. **Cook Names keep the difference** (proposed; *owner decision D2*): every cook with no Cook Name gets its pre-combine Dish name as its Cook Name, unless that equals the new Dish name. So "Pea Risotto" becomes a cook named *Pea Risotto* of *Risotto*. Cooks that already have a name keep it. This is the "a variation is a cook" model, and it is what makes later splitting easy.
3. **Dish name** is set to the chosen name; every cook's display cache refreshes (`RankedItem.name`, display only).
4. **Dish text**: survivor values first; empty fields filled from absorbed Dishes in selection order; conflicting Private Notes appended; conflicting Sources kept as "Also from:" notes (existing `mergedNotes`). Nothing written is dropped.
5. **Folders**: the union of every selected Dish's labels, normalized and capped at 20 (fixes gap (a)). If the union exceeds 20, the sheet says so before saving and the user removes some; nothing is silently dropped.
6. **Course** stays per cook. **Cuisine**: survivor's, else the first absorbed Dish's.
7. **Recipes stay with their cooks** (owner decision D6, December 10; see §4a). Nothing is unlinked or deleted. Each absorbed cook that has no exact "made from" record (`recipe_cooks`) is tied to its old Dish's Recipe, so after combining *Mushroom Risotto* and *Butternut Squash Risotto* into *Risotto*, the Mushroom cooks still open the Mushroom Recipe and the Butternut cooks the Butternut Recipe. Every Recipe's home Dish becomes the combined Dish. M1 is deployed (December 10), so any number of selected Dishes may have Recipes.
8. **Absorbed Dishes** are tombstoned (synced), as today.

**Never changes:** any cook's global rank, score, uncertainty, unlock state, comparisons or evidence; Signature Dishes; posts and their snapshots; Recipe content and history.

**Changes (derived, shown at once):** All Dishes numbering (the combined Dish is one row at its best cook; Dishes below move up), Dishes Ranked count, the Dish page's Your Cooks and Average Score, folder card averages and counts, cook fallback labels ("Cook N").

## 4a. Recipes tied to cooks (owner decision D6, December 10, 2026)

**Rule.** A Recipe belongs to the cooks made with it. A Dish can hold cooks made from different Recipes (Mushroom and Butternut Squash risotto cooks under *Risotto*, each with its own Recipe). Supersedes "a Dish has at most one Recipe" (FOOD_ARCHITECTURE §3.1/§3.6) once M1 lands.

**A cook's Recipe**, in order: (1) the exact revision it was made from (`recipe_cooks`, already recorded by Rank My Version and Cook Again with a Recipe; unchanged); (2) its explicit tie, new `cooking_attempts.recipe_id` (for cooks logged before their Recipe existed, cooks moved by a combine, or one the owner sets in Edit Cook); (3) the Dish's only Recipe when the Dish has exactly one (keeps every existing Dish working with no backfill); otherwise none.

**Dish page.**
- **Recipe tab** shows the shown cook's Recipe. When the Dish has two or more Recipes, a compact selector at the top of the tab lists them (*Mushroom Risotto · Butternut Squash Risotto*) with how many cooks use each; choosing one shows that Recipe and its scoped statistics (*From this Recipe*, already cook-scoped).
- **Cook Again** asks which Recipe (the Dish's Recipes, or none), reusing the existing first step of `CookAgainFlow`.
- **Add a Recipe** on a Dish ties the new Recipe to the shown cook. **Edit Cook** gains a *Recipe* row (this Dish's Recipes, Food Bible, or none) that sets only the tie.
- **Food Bible → Dish** opens the Recipe's home Dish at the latest cook tied to that Recipe.

**Server: migration M1 (approved by Guy and deployed December 10, 2026 as `20261210185512_recipes_per_cook`).**
1. *Additive:* `cooking_attempts.recipe_id uuid null`, carried by the private sync functions (like `collections`); the server accepts a UUID or null (anything else is refused with 22023) and every read rechecks that the Recipe is the owner's, so a stale or foreign ID shows nothing. Older clients omit the key, which keeps the stored value.
2. *Constraint change (the approval point):* replace the unique index `recipes_owner_dish` (one Recipe per Dish per owner) with a non-unique index, so several Recipes can share a home Dish.
3. *Function replacements:* `recipe_library set_dish` no longer refuses a Dish that already has a Recipe (`PT409` stays for foreign or missing Dishes); `recipes dish` returns all of the Dish's Recipes, keeping the first in today's field so shipped builds keep working (they show one Recipe, as now); Recently Deleted *Restore* reattaches whenever the Dish still exists.
No row is rewritten or backfilled; RLS and grants are unchanged; `recipe_cooks` provenance is untouched. Tests: schema/RLS suite, `dish-recipe-identity` and Recipe recovery tests updated for many-per-Dish, a new test that a foreign `recipe_id` is refused, hosted-order rehearsal, data fingerprints before and after.

## 5. Ranking, social and attribution impact

- **Ranking (frozen system): no change to ranking math.** Combining moves cooks between Dishes; the ranking model has no Dish input. Comparisons already made between, say, Mushroom and Pea risotto simply become comparisons between two cooks of one Dish, which the model already supports. No owner approval is needed for ranking math. **Order never inverts (D4, owner, December 10):** every cook keeps its exact global rank and score, so no cook or Dish ranked below another ever moves above it. All Dishes positions shift only because Dishes collapse into one row (at the combined Dish's best cook), which moves later Dishes up while keeping their order.
- **Posts on The Pass**: reference cooks and ranked items, never the Dish. Existing posts keep their snapshot name (a post titled *Pea Risotto* still reads *Pea Risotto*). Opening the Dish from a post resolves through the cook, so it opens the combined Dish.
- **Make My Version / Sous Remakes**: origins key on posts and cooks, so remakes of your cooks move with them; the combined Dish shows the sum. Recipe-based remakes follow the Recipe's home Dish, which becomes the combined Dish, so nothing drops out.
- **Counting (D5, owner, December 10):** your own cooks of a Dish count in *Your Cooks* (4 risottos by you = 4 cooks); cooks by Sous Chefs count as *Sous Remakes*, each of a Sous Chef's cooks of the Dish they remade into counting once. That is exactly how `DishStats` and `api.sous_remakes` count today (the server already excludes your own cooks), so no change is needed. A Sous Chef combining their remake Dishes can raise your count, which matches this rule.
- **Shared cooking (Tag a Sous Chef), Tickets, Hands, comments**: keyed on cooks/posts; unaffected.
- **Credit** ("Inspired by @username", "Made from [name]'s Recipe"): stored on the cook's origin and Recipe provenance; unaffected.

## 6. Undo and unmerge

- **Immediate Undo (Phase 3).** After Combine, a toast *"Combined 3 Dishes · Undo"* for about 10 seconds, plus Undo on the combined Dish page until the app leaves it. The pre-combine snapshot (Dish names, text, folders, cook→Dish map, sequence numbers, Cook Names set by step 2, Recipe home Dishes and cook ties) is kept **in memory only**. Undo uses the existing Separate Cooks move to recreate each absorbed Dish with **new UUIDs** and its original name, text and folders, clears only the Cook Names the combine assigned, restores sequence numbers, and returns each Recipe to its recreated Dish (clearing ties the combine added). Ranking is untouched in both directions. Reusing the original UUIDs would require resurrecting synced tombstones, which the sync protocol does not do; nothing outside the account graph references a Dish UUID except `recipes.dish_id` (relinked) and an in-flight Sous Remakes request (re-read), so new UUIDs lose nothing (*D3*).
- **Later unmerge.** Separate Cooks, improved with **Split by Cook Name** (Phase 4): it groups the Dish's cooks by Cook Name and proposes one new Dish per group (named after the group), the reverse of step 2. The original Dish text and Recipe stay with the Dish that remains, as Separate Cooks does today. No merge-history storage is added.

## 7. UI flows

Reuse first (AGENTS.md): Grub Rank rows, `SGLibraryHeader` create menu, the shared Dish picker (`DishSelectionView`), Separate Cooks sheet patterns, Recipe picker rows, confirmation patterns and the folder page.

1. **Grub Folders (Phase 1).** Grub Rank's segment *All Dishes | Dish Variations* → *All Dishes | Grub Folders* (December 11, 2026: now *Dishes | All Cooks | Grub Folders*, Dishes the default). Cards, average score and the folder page are unchanged. Actions: New Folder, Add to Folder, Edit Folder, Rename Folder, Delete Folder (labels only; Dishes untouched), Remove from Folder. The Dish page shows the Dish's folders as small chips under the stats with Add to Folder; Rank a Dish, Cook Again, Edit Cook and Add a Recipe keep their Add to Folder control. Accessibility identifiers keep `variation`/`collection` names so tests stay stable.
2. **+ in Grub Rank (Phase 0, done December 10).** New Dish → Rank a Dish. New Cook → Dish picker → Cook Again for that Dish. With no Dishes, + goes straight to New Dish.
3. **Combine Dishes (Phase 3).**
   - Entry points: Grub Rank ⋯ → **Select Dishes** (All Dishes view, one row per Dish, checkmarks, a bottom bar *Combine (N)* enabled at two or more); Dish page ⋯ → **Combine with Another Dish…** (shared Dish picker, multi-select, current Dish preselected); folder page ⋯ → **Combine These Dishes** (all Dishes in the folder preselected, editable).
   - Combine sheet: title *Combine N Dishes*; *Name* as a list of the selected Dish names plus *New name…* (text field); a preview line *"5 cooks · each keeps its score and rank"*; when the Dishes have Recipes, a line *"Each cook keeps its Recipe."*; folder overflow notice when needed; **Combine** (not destructive styling) and Cancel. One clear sentence: *"Cooks keep their names, photos, notes, scores and ranks. You can separate them again later."*
   - After: the combined Dish page opens, with the Undo toast.
4. **Edit on the Dish page (Phase 0, done December 10).** ⋯ always starts with Edit Dish and Edit Recipe (the owner's Recipe), on both tabs. A Dish without a Recipe keeps its Add Recipe row on the Dish tab.

## 8. Phased build

| Phase | Scope | Verification | Needs |
| --- | --- | --- | --- |
| 0 | + New Dish / New Cook; Edit Dish + Edit Recipe on both tabs | Build, affected UI tests — **done December 10** (`CreateAndEditMenuUITests`; owner iPhone acceptance pending) | Nothing |
| 1 | Variations → Grub Folders copy and placement; Dish page folder chips; new distinction line; AGENTS vocabulary row | Build, folder UI tests, copy audit for "Variation" — **copy, vocabulary and docs implemented December 10** (folder chips on the Dish page still to do) | D1 (approved) |
| 2 | N-way combine engine: `DishIdentityStore.combine(_ dishes:, named:)`; folder union; Cook Name carry-over; in-memory Undo snapshot; refuses two or more Recipes until 2b | Unit tests: every cook ID, ranked item, strength/uncertainty, comparison, photo, score and global order identical before/after; folder union; Cook Names; Undo round-trip restores names, text, folders and cook→Dish grouping | D2, D3 (approved) — **engine implemented December 10** (`StayGrubby/Cooking/DishCombine.swift`, `DishCombineTests`); the survivor and any Recipe check are the caller's (Phase 3 UI) |
| 2b | Recipes tied to cooks (§4a): migration M1, sync of `recipe_id`, cook Recipe resolution, Recipe tab selector, Cook Again/Edit Cook Recipe choice, combine ties cooks to their Recipes | Migration workflow tests, focused unit/UI tests | **M1 deployed December 10**; sync, Dish Recipe chooser and Cook Again choice implemented |
| 3 | Combine UI (Select Dishes, Dish page and folder entry points, Combine sheet, Undo toast) | Build, UI tests for each entry point and the Recipe chooser; Simulator run of the owner's risotto scenario on a fixture | **Implemented December 10** (`CombineDishes.swift`: Grub Rank + → Combine Dishes, Dish page ⋯ → Combine with Other Dishes (this Dish is kept), folder ⋯ → Combine Dishes; pick Dishes → name step (an existing name or New name) → Combine; 10-second `SGUndoToast`; Recipes move to the kept Dish first and are moved back on failure or Undo). `CombineDishesServiceTests` (2) and `CombineDishesUITests` (Grub Rank entry, new name, ranks kept, Undo) pass; owner iPhone acceptance pending |
| 4 | Separate Cooks → Split by Cook Name | Unit + UI test | Phase 2 |

Owner physical acceptance (after Phase 3): combine *Mushroom Risotto*, *Butternut Squash Risotto* and *Pea Risotto* into *Risotto*; check every cook's score and rank are unchanged, cooks read Mushroom/Butternut/Pea, each cook opens its own Recipe, the Pass posts still open, then Undo and redo it. Until then: **AUTOMATED ACCEPTANCE PASSED — OWNER PHYSICAL ACCEPTANCE PENDING** for each phase.

## 9. Safety, RLS and data protection

- **No RLS or grant change.** Combining is the owner's own graph edit through the existing private sync functions (owner-scoped; foreign IDs are refused). Phases 1–2 need no schema change; Phase 2b needs migration M1 (§4a), which needs Guy's approval because it removes the one-Recipe-per-Dish unique index. Nothing becomes visible to anyone new.
- **No server data migration.** Existing Variation labels become folders as they are. Nothing is backfilled, renamed or deleted on the server.
- **User-initiated data changes only.** Combine tombstones Dish rows only when the owner confirms it, with Undo; it never unlinks or deletes a Recipe. Every cook, score, date, note, photo, rank and Recipe survives.
- **Before Phase 2 acceptance** capture the read-only fingerprint (Dish, cook, ranked-item, comparison, photo, Recipe-link counts and the owner's global order hash) and compare after the owner's test combine.
- Fixtures use isolated UUID stores; tests never write to production.

## 10. Owner decisions

Answered by Guy on December 10, 2026.

| # | Decision | Answer |
| --- | --- | --- |
| D1 | User-facing name "Grub Folders", actions "New Folder / Add to Folder" (reverses the November 18 "never folders" vocabulary rule) | **Yes** |
| D2 | On combine, unnamed cooks take their old Dish name as Cook Name | **Yes** |
| D3 | Undo recreates the absorbed Dishes with new internal IDs | **Yes** |
| D4 | Positions may shift after a combine, as rankings normally shift, but nothing ranked lower ever moves above something ranked higher | **Yes, with that condition** (guaranteed: no ranking change) |
| D5 | Own cooks count as Your Cooks, Sous Chefs' cooks as Sous Remakes | **Yes** (current behavior) |
| D6 | Recipes are tied to cooks, so one Dish can hold cooks made from different Recipes (replaces "pick one, unlink the rest") | **Yes**; migration M1 (§4a) **approved and deployed December 10** |
| D7 | Existing Variations become Grub Folders; nothing combined automatically | **Yes** |
