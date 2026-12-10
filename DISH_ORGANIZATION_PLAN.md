# Dish organization plan: Grub Folders, Combine Dishes, no Variations

**Status:** planned (December 10, 2026). Plan only: no code, no migration. Nothing here is current behavior until a phase lands and the owning documents ([FOOD_ARCHITECTURE.md](FOOD_ARCHITECTURE.md), [UI_ARCHITECTURE.md](UI_ARCHITECTURE.md), both roadmaps, [AGENTS.md](AGENTS.md) vocabulary) are updated.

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
| + menu and Edit | Already being implemented in the Claude worktree (uncommitted as of this plan): + shows New Dish / New Cook (New Cook opens the Dish picker, then Cook Again); Edit Dish and Edit Recipe sit at the top of ⋯ on both Dish page tabs. | Covered by that change; listed here only for completeness (Phase 0). |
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
7. **Recipes** (a Dish has at most one):
   - None among the selection: nothing to do.
   - Exactly one: it becomes (or stays) the survivor's Recipe (`recipe_library set_dish` when it was on an absorbed Dish).
   - Two or more: the sheet asks *"Which Recipe should this Dish use?"*. The others are **unlinked** with the existing **Unlink from Dish** (`unlink_dish`): they stay in Food Bible under *Not on a Dish* with all photos, Recipe History and cook provenance, and can be relinked later. No Recipe is ever deleted. Each cook still shows the exact Recipe revision it was made from (`recipe_cooks`).
   - Order: server Recipe steps first (unlink, then `set_dish`); the local combine runs only when they succeed. If a server step fails, nothing local changes and the user sees a retryable error. A Recipe unlinked before a later failure stays unlinked and relinkable (no data lost); the error says which.
8. **Absorbed Dishes** are tombstoned (synced), as today.

**Never changes:** any cook's global rank, score, uncertainty, unlock state, comparisons or evidence; Signature Dishes; posts and their snapshots; Recipe content and history.

**Changes (derived, shown at once):** All Dishes numbering (the combined Dish is one row at its best cook; Dishes below move up), Dishes Ranked count, the Dish page's Your Cooks and Average Score, folder card averages and counts, cook fallback labels ("Cook N").

## 5. Ranking, social and attribution impact

- **Ranking (frozen system): no change to ranking math.** Combining moves cooks between Dishes; the ranking model has no Dish input. Comparisons already made between, say, Mushroom and Pea risotto simply become comparisons between two cooks of one Dish, which the model already supports. No owner approval is needed for ranking math; the visible Dish-level renumbering in §4 is the only ranking-adjacent effect (*D4 acknowledges it*).
- **Posts on The Pass**: reference cooks and ranked items, never the Dish. Existing posts keep their snapshot name (a post titled *Pea Risotto* still reads *Pea Risotto*). Opening the Dish from a post resolves through the cook, so it opens the combined Dish.
- **Make My Version / Sous Remakes**: origins key on posts and cooks, so remakes of your cooks move with them; the combined Dish shows the sum. Recipe-based remakes follow `recipes.dish_id`: a Recipe unlinked during a combine still counts on the Recipe, but no longer on the Dish.
- **Remaker-side effect (pre-existing, made more visible):** `sous_remakes` counts **all** of the remaker's cooks of the Dish they remade into. If a Sous Chef later combines their remake Dish with other Dishes, your count can rise. Options (*owner decision D5*): accept it (recommended for V1: honest "cooks of that Dish", no server change) or later count only cooks linked to the remake (a server function change that alters results, so it needs approval under the migration workflow).
- **Shared cooking (Tag a Sous Chef), Tickets, Hands, comments**: keyed on cooks/posts; unaffected.
- **Credit** ("Inspired by @username", "Made from [name]'s Recipe"): stored on the cook's origin and Recipe provenance; unaffected.

## 6. Undo and unmerge

- **Immediate Undo (Phase 3).** After Combine, a toast *"Combined 3 Dishes · Undo"* for about 10 seconds, plus Undo on the combined Dish page until the app leaves it. The pre-combine snapshot (Dish names, text, folders, cook→Dish map, sequence numbers, Cook Names set by step 2, Recipe links) is kept **in memory only**. Undo uses the existing Separate Cooks move to recreate each absorbed Dish with **new UUIDs** and its original name, text and folders, clears only the Cook Names the combine assigned, restores sequence numbers, and relinks the Recipes with `set_dish`. Ranking is untouched in both directions. Reusing the original UUIDs would require resurrecting synced tombstones, which the sync protocol does not do; nothing outside the account graph references a Dish UUID except `recipes.dish_id` (relinked) and an in-flight Sous Remakes request (re-read), so new UUIDs lose nothing (*D3*).
- **Later unmerge.** Separate Cooks, improved with **Split by Cook Name** (Phase 4): it groups the Dish's cooks by Cook Name and proposes one new Dish per group (named after the group), the reverse of step 2. The original Dish text and Recipe stay with the Dish that remains, as Separate Cooks does today. No merge-history storage is added.

## 7. UI flows

Reuse first (AGENTS.md): Grub Rank rows, `SGLibraryHeader` create menu, the shared Dish picker (`DishSelectionView`), Separate Cooks sheet patterns, Recipe picker rows, confirmation patterns and the folder page.

1. **Grub Folders (Phase 1).** Grub Rank's segment *All Dishes | Dish Variations* → *All Dishes | Grub Folders*. Cards, average score and the folder page are unchanged. Actions: New Folder, Add to Folder, Edit Folder, Rename Folder, Delete Folder (labels only; Dishes untouched), Remove from Folder. The Dish page shows the Dish's folders as small chips under the stats with Add to Folder; Rank a Dish, Cook Again, Edit Cook and Add a Recipe keep their Add to Folder control. Accessibility identifiers keep `variation`/`collection` names so tests stay stable.
2. **+ in Grub Rank (Phase 0, in progress).** New Dish → Rank a Dish. New Cook → Dish picker → Cook Again for that Dish. With no Dishes, + goes straight to New Dish.
3. **Combine Dishes (Phase 3).**
   - Entry points: Grub Rank ⋯ → **Select Dishes** (All Dishes view, one row per Dish, checkmarks, a bottom bar *Combine (N)* enabled at two or more); Dish page ⋯ → **Combine with Another Dish…** (shared Dish picker, multi-select, current Dish preselected); folder page ⋯ → **Combine These Dishes** (all Dishes in the folder preselected, editable).
   - Combine sheet: title *Combine N Dishes*; *Name* as a list of the selected Dish names plus *New name…* (text field); a preview line *"5 cooks · each keeps its score and rank"*; when two or more Recipes, *Which Recipe should this Dish use?* with *The others stay in Food Bible.*; folder overflow notice when needed; **Combine** (not destructive styling) and Cancel. One clear sentence: *"Cooks keep their names, photos, notes, scores and ranks. You can separate them again later."*
   - After: the combined Dish page opens, with the Undo toast.
4. **Edit on the Dish page (Phase 0, in progress).** ⋯ always starts with Edit Dish and Edit Recipe (or Add a Recipe), on both tabs.

## 8. Phased build

| Phase | Scope | Verification | Needs |
| --- | --- | --- | --- |
| 0 | + New Dish / New Cook; Edit Dish + Edit Recipe on both tabs | Build, affected UI tests (in progress) | Nothing |
| 1 | Variations → Grub Folders copy and placement; Dish page folder chips; new distinction line; AGENTS vocabulary row | Build, folder UI tests, copy audit for "Variation" | D1 (name) |
| 2 | N-way combine engine: `DishIdentityStore.combine(_ dishes:, into:, name:, keepingRecipe:)`; folder union; Cook Name carry-over; Recipe unlink/set_dish ordering; in-memory undo snapshot | Unit tests: before/after fingerprint of every cook ID, ranked-item strength/uncertainty, comparison set, photo refs, scores and global order identical; folder union; Recipe cases 0/1/2+; failure leaves local state untouched; sync payload validates; undo round-trip restores names, text, folders, Recipe links | D2, D3 |
| 3 | Combine UI (Select Dishes, Dish page and folder entry points, Combine sheet, Undo toast) | Build, UI tests for each entry point and the Recipe chooser; Simulator run of the owner's risotto scenario on a fixture | Phase 2 |
| 4 | Separate Cooks → Split by Cook Name | Unit + UI test | Phase 2 |
| 5 (optional) | Sous Remakes remaker-side counting change | Backend test, migration workflow | D5 = change |

Owner physical acceptance (after Phase 3): combine *Mushroom Risotto*, *Butternut Squash Risotto* and *Pea Risotto* into *Risotto*; check every cook's score and rank are unchanged, cooks read Mushroom/Butternut/Pea, Recipe choice works, the Pass posts still open, then Undo and redo it. Until then: **AUTOMATED ACCEPTANCE PASSED — OWNER PHYSICAL ACCEPTANCE PENDING** for each phase.

## 9. Safety, RLS and data protection

- **No RLS, grant or schema change.** Combining is the owner's own graph edit through the existing private sync functions (owner-scoped; foreign IDs are refused). Recipe steps use existing owner-checked `recipe_library` actions (`set_dish` refuses a taken Dish with `PT409`). Nothing becomes visible to anyone new.
- **No server data migration.** Existing Variation labels become folders as they are. Nothing is backfilled, renamed or deleted on the server.
- **User-initiated data changes only.** Combine tombstones Dish rows and (if chosen) unlinks Recipes, but only when the owner confirms it, with Undo. Every cook, score, date, note, photo, rank and Recipe survives.
- **Before Phase 2 acceptance** capture the read-only fingerprint (Dish, cook, ranked-item, comparison, photo, Recipe-link counts and the owner's global order hash) and compare after the owner's test combine.
- Fixtures use isolated UUID stores; tests never write to production.

## 10. Owner decisions

| # | Decision | Recommendation |
| --- | --- | --- |
| D1 | User-facing name: "Grub Folders" (section and cards) with short actions "New Folder / Add to Folder". Reverses the November 18 "never folders" vocabulary rule. | Yes |
| D2 | On combine, unnamed cooks take their old Dish name as Cook Name (only those; named cooks unchanged). This writes Cook Names. | Yes; it keeps the difference and enables Split by Cook Name |
| D3 | Undo recreates the absorbed Dishes with new internal IDs (nothing visible differs) instead of reviving the old IDs. | Yes |
| D4 | Accept that All Dishes numbering, Dishes Ranked and Dish-level averages change after a combine (cook ranks and scores never do). | Yes |
| D5 | Sous Remakes remaker-side counting (§5): keep as is for V1, or change it later (server change). | Keep for V1 |
| D6 | When two or more selected Dishes have Recipes: the user picks one; the rest are unlinked (kept in Food Bible), never deleted. | Yes |
| D7 | Existing Dish Variations simply become Grub Folders with the same names and Dishes; nothing is auto-combined. Guy can combine his risotto folder with *Combine These Dishes*. | Yes |
