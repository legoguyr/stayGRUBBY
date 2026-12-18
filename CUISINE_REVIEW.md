# Optional primary Cuisine — architecture and focused verification

October 20, 2026. Started clean on `main` at `15323eb49ded512ac1df6452ab3ffe291bd4381e`, equal to `origin/main` (0 ahead / 0 behind), remote `https://github.com/legoguyr/StayGrubby.git`. Inspection found no existing Cuisine model, column, tag kind, payload, picker, filter or fixture classification. A share-card comment mentioning cuisine-specific illustrations was unrelated. Existing tags belong to attempts, and Sources have a separate purpose.

## Domain and catalog

A Dish owns **zero or one primary Cuisine**. The value contains a stable machine `id` and a display `label`; SwiftData stores two new optional strings on Dish. CookingAttempt/RankedItem identities, score mathematics, comparisons and evidence are unchanged. All versions share the Dish's current Cuisine. New Version displays inherited Cuisine and cannot independently replace it; Edit Cook changes shared Dish metadata.

The bundled starter catalog contains **26** entries, with explicit stable IDs independent of labels: American, Italian, French, Spanish, Greek, Mediterranean, Israeli, Middle Eastern, Lebanese, Turkish, Moroccan, Mexican, Caribbean, Indian, Chinese, Japanese, Korean, Thai, Vietnamese, Filipino, Indonesian, Malaysian, Ethiopian, West African, Southern / Soul Food, Cajun / Creole. No taxonomy network request is required.

Custom Cuisine is embedded in its owning account's Dish graph, not published in a shared table. The picker reuses custom selections from Dishes in the **currently mounted account store only**. The existing guest/Debug store is separately isolated. Custom entries are suggestions while at least one Dish uses them; there is no independent unused-custom-value directory to synchronize or clean up. Deleting the last using Dish removes that active custom suggestion. Existing account/Dish deletion and tombstones therefore cover Cuisine automatically, without new ownership tables or deletion services. Stable custom IDs are `custom:` plus the normalized label, account-scoped by the owning Dish.

## Normalization and interaction

Display labels trim outer whitespace and collapse internal whitespace. Matching folds case, diacritics and width, treats punctuation separators as spaces and removes straight/curly apostrophes. The catalog is checked before custom creation. A small explicit alias map covers a few safe obvious variants (`Italain`, `Mediterranian`, `Mediteranean`, `Philipino`, `Viet Namese`, `Southern Soulfood`, `Cajun and Creole`). There is no approximate/fuzzy autocorrect; distinct values such as Sicilian and Italian or Tex Mex and Mexican remain distinct. Empty/punctuation-only values and labels over 80 Unicode scalars are not creatable. Existing equivalent custom values reuse their saved ID/label; otherwise a deterministic new ID is produced. Custom spelling is retained for display.

New Dish and Edit Cook have an optional Cuisine row in the existing Dish section. A native searchable list immediately shows the bounded catalog, marks the selected value, filters live and supports one-tap selection. A nonmatching valid query offers **Add “typed cuisine”** below results. No cuisine removes the selection; Cancel leaves the draft untouched. Draft changes persist only through the existing successful cooking save. Standard keyboard dismissal, Dynamic Type, system semantics and appearance-aware design tokens are retained. Source/Course/Contains/Dietary behavior is unchanged.

Rankings adds one Cuisine chip alongside the existing horizontally scrolling filters. It opens the same picker with creation disabled and **All cuisines** to clear. A selection combines with existing search/Course/Dietary/Avoid constraints and both Top Version / All Versions modes. The filter compares Dish Cuisine IDs and retains the authoritative `globalRank`; it never renumbers the filtered subset or recalculates a score. Nil-Cuisine Dishes remain valid and visible whenever no Cuisine filter is selected. No Cuisine-specific ranking or Unspecified mode is added. General text-search semantics are unchanged.

## Persistence, sync and backwards compatibility

The local change is additive nullable Dish metadata: no backfill, automatic assignment, data reset or forced selection. `DishTransfer` carries optional `cuisine: {id, label}`. Old snapshots without that key decode as nil. New records explicitly encode null for removal. Hydration preserves the value, validates bounded strings and account identity, and emits no outgoing echo. At the same accepted revision, decoded canonical equality handles old missing-field snapshots versus new null-field snapshots; real changed Cuisine or other graph values still reject revision collisions.

The tenth additive migration adds nullable `staygrubby.dishes.cuisine` JSONB with a bounded two-string object constraint. Only the Dish upsert branch and Dish snapshot projection change in the existing private functions; all authentication/live-session checks, account locks, owner derivation, revision/receipt/tombstone behavior and comparison validation remain intact. Snapshot `extra_float_digits=3` is explicitly preserved. Older client writes **without** the key preserve the existing server Cuisine; new explicit JSON null removes it. No new table, schema, API endpoint, policy, anonymous access or direct authenticated write grant is introduced. `Backend/schema.sql` remains the exact ordered migration concatenation.

## Verification

Focused verification passed: **32 test functions / 44 executions** (30 unit functions / 42 executions plus 2 UI methods / 2 executions), zero failures, unexpected failures or skips. Result bundle: `/private/tmp/staygrubby-cuisine-focused.xcresult`. Suites actually executed: CuisineTests (7 functions / 11 executions), CookingDiscoveryTests (12 / 16), StructuredCookingSyncTests (11 / 15), and CuisineUITests (2 / 2). The selected existing RankingsPresentation method selector matched no additional test; its top/all-version contract is explicitly covered by CuisineTests. An earlier development-only Cuisine run passed 6 functions / 10 executions before the inheritance test was added.

Debug app build/launch passed. The targeted UI flow covered dark New Dish selection, custom edit, saved custom filtering, relaunch persistence, duplicate prevention and removal, plus light accessibility-size selection/clear/cancel. A retained screenshot was visually reviewed. Both global ranks and score/evidence preservation have dedicated unit assertions.

The existing structured-sync PostgreSQL harness passed **75 assertions**, including an additive migration on already-populated legacy data, predefined/custom/null round trips, older-client preservation, malformed-value rejection, exact unchanged item/evidence/attempt graphs and existing isolation/retry/conflict/tombstone security contracts. No hosted fixture records were created. The apply-function diff was programmatically checked to change only its Dish branch.

Automatic SwiftData migration was verified by copying the original simulator store to a unique isolated UI-test filename and launching the new app against that clone. All **13 domain/relationship/sync tables** preserved every original field/row; the 12 Dishes gained nil Cuisine and SQLite integrity passed. The migrated clone launched directly into Rankings with its original scores and global order. The original development store was opened read-only for comparison and still matches the complete pre-task semantic/media baseline SHA-256 `bedd790ea8487f3b1baad442acd9092a6890b0a38cede4951aef0018469b9a51`: **1 ranking, 12 Dishes, 15 attempts/items, 356 comparisons, 10 Sources, 21 tags, 48 memberships, 190 media files**, zero sync bindings/operations/tombstones. Fixtures and migration copies remain outside tracked source and do not affect account/demo data.

Hosted Cuisine deployment was explicitly authorized by the owner and completed on October 20. Supabase assigned version **20261020222034**, so the original checkpoint filename `20261020214451_dish_primary_cuisine.sql` was renamed to `20261020222034_dish_primary_cuisine.sql`; SQL bytes are unchanged (SHA-256 `171af4fe990e4a9cd678ae7419252cdd508076adeeb199de6224362ea28526c8`, MD5 `ed44dfa9e5ce1bb2723ee879f880275a`). All ten local SQL hashes match hosted migration history and both deployed function-body hashes match the tested source. The nullable JSONB column and bounded object constraint are present; all existing Cuisine values remain null. Snapshot numeric fidelity (`extra_float_digits=3`) remains configured.

Before/after fingerprints of every existing Dish field, attempt, ranked item, comparison and account row are identical. Hosted active counts remain **20 Dishes, 24 attempts/items, 79 comparisons and 44 Storage objects**. No account, fixture or photo was created or deleted. **17/17 tables retain RLS**, no anonymous application-table grants or direct authenticated write grants exist, and anonymous callers still cannot execute either private sync function. Existing security-advisor notices are unchanged: two intentionally inaccessible RLS/no-policy tables (INFO) and the unused-password leaked-protection warning. [Advisor explanation](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy), [password advisory](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).

The original deployment attempt was rejected by automatic approval review pending explicit authorization; the subsequent owner authorization permitted deployment. Deployment reconciliation only renames the local migration and updates this review; no application changes, additional commit, push, archive or TestFlight upload were performed in the deployment pass.

The existing privileged-secret patterns were rerun over all 227 intended repository files (223 text files), with zero findings. Client configuration, account/authentication code, ranking engine/models, sharing, official assets and Xcode configuration are unchanged. Local backup/dependency/build/Supabase-state/credential artifacts are excluded. `git diff --check` passes. Verification deliberately excludes the full historical UI/regression matrix, expensive ranking simulations, unrelated photo/share/deletion suites and another optimized Release build. No Release-only settings, authentication, entitlements or signing configuration changed. No real Apple authorization/deletion, TestFlight upload, archive or App Store Connect operation is part of this task.

## Release-foundation closeout and non-goals

Owner-confirmed public staygrubby.com HTTPS/routing, canonical `/privacy`, privacy/support contacts and completed App Store Connect App Privacy questionnaire are recorded in the existing release/account/website documentation. The ninth deletion migration and delete-account v2 are deployed. **Implemented and automated/security verified; real Apple credential revocation remains physically unverified** and intentionally deferred by the owner. This task does not reopen that implementation or claim a real destructive test passed.

The Master Roadmap now records Cuisine as the approved near-term enhancement and **Personalized Taste Intelligence & Discovery** as the final long-term phase. Cuisine is clean structured data that future history/recipe/discovery/social systems may consume; none is integrated now. No inference from tags/photos, multi-cuisine classification, taste scores, recommendation weights, AI calls/embeddings/infrastructure/cost, subscription or social feature was introduced. Personal Bradley–Terry ranking remains independent, unchanged and free.

## Checkpoint file inventory

- `ACCOUNT_DELETION_PRIVACY_REVIEW.md`
- `Backend/schema.sql`
- `Backend/tests/structured-sync.test.mjs`
- `COOKING_MODEL.md`
- `CUISINE_REVIEW.md`
- `STAYGRUBBY_MASTER_ROADMAP.md`
- `SYNC_ARCHITECTURE.md`
- `StayGrubby/Cooking/CookingDiscovery.swift`
- `StayGrubby/Cooking/CookingDraft.swift`
- `StayGrubby/Cooking/CookingStore.swift`
- `StayGrubby/Cooking/Cuisine.swift`
- `StayGrubby/Cooking/Dish.swift`
- `StayGrubby/Sync/CookingGraph.swift`
- `StayGrubby/Sync/CookingGraphHydration.swift`
- `StayGrubby/Sync/CookingGraphValidation.swift`
- `StayGrubby/Views/Cooking/CookingFilterView.swift`
- `StayGrubby/Views/Cooking/CookingMetadataForm.swift`
- `StayGrubby/Views/Cooking/CookingRankingView.swift`
- `StayGrubby/Views/Cooking/CuisinePicker.swift`
- `StayGrubbyTests/CuisineTests.swift`
- `StayGrubbyUITests/CuisineUITests.swift`
- `TESTFLIGHT_READINESS_REVIEW.md`
- `Website/README.md`
- `supabase/migrations/20261020222034_dish_primary_cuisine.sql` (original checkpoint filename: `20261020214451_dish_primary_cuisine.sql`)

## Suggested Cuisine from the Dish name — December 11, 2026

Owner feedback: the Grub Rank Cuisine filter missed obvious Dishes (Pasta alla Norma was not Italian) because most Dishes have no Cuisine set. This supersedes the "no inference" non-goal above for **filtering and suggestion only**; stored data is unchanged.

- `CuisineInference.suggestion(for:)` (`StayGrubby/Cooking/CuisineInference.swift`) maps a Dish name to one of the 26 predefined catalog Cuisines using a bundled phrase lexicon. Names are normalized with `CuisineCatalog.key`, matched on whole words, longest phrase first with each matched word consumed (so "French Toast" is American, "Korean Fried Chicken" is Korean). Explicit cuisine/place words weigh 3, dish phrases weigh their word count, and a tie between cuisines returns nothing. Simple plurals match.
- `CookingDiscovery.filterCuisine(for:)` uses the Dish's own Cuisine first and the suggestion only when it is unset. Global ranks, scores and evidence are untouched; nothing is written.
- The cook Details sheet shows **Use suggested: <Cuisine>** under an empty Cuisine row. Tapping it fills the draft; it is saved only through the normal Save, and the user can change it later.
- Cost/privacy: fully on-device, deterministic, no network, model, Supabase or migration. Apple Foundation Models was considered and not used: AGENTS.md keeps it out of the V1 build, and a lexicon covers the common cases without availability checks.
- Tests: `CuisineInferenceTests` (36 positive names, 8 quiet names, lexicon integrity, user-Cuisine precedence with an unchanged graph snapshot) plus existing `CuisineTests` and `CookingDiscoveryTests`: 23 tests pass on the iPhone 17 Simulator (iOS 27.2).
- **Follow-up, same day (owner feedback):** fusion names count under every cuisine they name ("Korean Tacos" → Korean and Mexican, "Sushi Burrito" → Japanese and Mexican); `suggestions(for:)` returns all matches strongest first. Widely shared words (`weakPhrases`: curry, BBQ, dumplings, fried rice, pancakes…) count only when nothing stronger is in the name, so "Japanese Curry" is Japanese and plain "Curry" is Indian. French Toast is French. The Grub Rank Cuisine filter lists only cuisines its cooked Dishes count under, plus current selections. A stored Cuisine is still one value per Dish; several stored Cuisines would need an additive sync migration and is an open owner choice. `CuisineUITests` now asserts an absent cuisine is not offered (one earlier run hit a known timing flake at `clear-filters`; the rerun passed).
- **AI option (open owner choice):** Apple Foundation Models runs only on Apple Intelligence iPhones (not the owner's iPhone 15 or most users' phones) and is outside V1 per AGENTS.md. The accurate path for everyone would be a one-time Gemini classification per Dish name through the existing Recipe Creator Edge Function, cached on the Dish; it needs Edge Function deployment authorization and a small per-Dish cost.
- **AI cuisine sorting — December 13, 2026 (owner request).** Opt-in in the Grub Rank Cuisine filter (**Sort Cuisines with AI** → disclosure → Turn On). `CuisineAI` (`StayGrubby/Cooking/CuisineAI.swift`) sends the names of cooked Dishes with no user Cuisine, 50 per request, to the `cuisine-classify` Edge Function (Gemini) and caches the returned catalog cuisine IDs per account in UserDefaults (bounded to 3,000 names; each name asked once; a failure stops the pass and waits 10 minutes, no retry loop). Precedence everywhere: user Cuisine → AI result → lexicon (an AI "can't tell" falls back to the lexicon). Results are never written to the Dish or synced. Turn Off AI Sorting removes consent and results; local account deletion removes them too. Only Dish names leave the device; the Privacy Policy gained an "AI cuisine sorting (optional)" section and lists the use under Gemini. Apple Foundation Models was not used: it does not run on the owner's iPhone 15. Tests: `CuisineAITests` (7: consent/scope gating, batching and caching, account isolation, failure cooldown, Turn Off, deletion cleanup, catalog/taxonomy parity, precedence) with the cuisine, discovery and account-deletion suites: 39/39 pass; Edge Function handler 8/8.
- Limits: unknown or very personal names ("Mom's Special") get no suggestion; the lexicon can be extended with more phrases without any data change.

## Several cuisines per Dish — December 17, 2026

Owner feedback: one Dish often belongs to more than one cuisine (braised short ribs are Jewish and French), a word in the name should not decide it (tacos are not automatically Mexican), and recognizable dishes such as a tuna tostada should always get a cuisine. Owner asked to keep it simple.

- **No database change.** The stored Dish Cuisine stays one value. A Dish now *counts under* several cuisines in the Grub Rank filter: the user's Cuisine always first, plus the AI's cuisines (up to three) when AI sorting is on. With no user Cuisine: the AI result, else the lexicon. The lexicon never adds to a user's own choice. Letting the user pick several stored cuisines remains a post-V1 option (needs an additive sync migration and owner approval).
- **Catalog:** 11 entries appended (IDs never move): Jewish, Persian, Eastern European, German, British / Irish, Portuguese, Tex-Mex, Latin American, Peruvian, Brazilian, Hawaiian (37 total; `taxonomy.ts` parity test). Persian moved out of the Middle Eastern explicit words; Tex Mex out of American. Aliases: texmex, british, irish, iranian. A saved custom Cuisine whose label now matches a catalog entry counts as that entry (`CuisineCatalog.canonical`).
- **Lexicon:** a phrase may list several cuisines (brisket, pastrami, bagels → American and Jewish; braised short ribs → Jewish and French; latkes → Jewish and Eastern European; fajitas → Mexican and Tex-Mex). Taco, burrito, quesadilla, tostada, nachos, poke, ceviche, empanada, schnitzel, pierogi, short rib, brisket, kebab and bagel are weak hints, so "Korean Tacos" is Korean and "Fish Tacos" is still Mexican. This supersedes the December 11 "Korean Tacos → Korean and Mexican" example.
- **AI:** every cooked Dish name is classified (not only those with no Cuisine), so user-set Dishes can gain extra cuisines. The results cache moved to `cuisine-ai-results.v2` so each name is asked once more with the wider prompt; consent is kept and v1 results are deleted on activate, Turn Off and account deletion. The `cuisine-classify` prompt now asks for every tradition that genuinely fits, treats words in a name as hints, and gives a best guess for any recognizable dish; empty only for names like "Dinner".
- **Privacy:** the Privacy Policy now says the names of cooked Dishes are sent (not only those without a cuisine) and up to three suggestions come back; effective date December 17, 2026. Same data type, same opt-in.
- **Verification:** handler tests 9/9 (Node type stripping with a `Deno.test` shim), website tests 11/11, privileged-secret scan clean, and every `CuisineInferenceTests` case replayed through a Python port of the lexicon matcher. On the Mac (December 18): build succeeded and `CuisineTests` 7, `CuisineInferenceTests` 6, `CuisineAITests` 8, `AccountDeletionTests` 7, `CookingDiscoveryTests` 12 all pass (40 tests, 118 parameterized runs, iPhone 17 Simulator, iOS 26.5). AUTOMATED ACCEPTANCE PASSED — OWNER PHYSICAL ACCEPTANCE PENDING.
- **Deployment:** `cuisine-classify` v2 deployed December 18, 2026 on the owner's approval (version 2, ezbr `e8a08699…c9e9c`, source matches `supabase/functions/cuisine-classify/`). Older app builds drop the new labels they do not know. Rollback: redeploy version 1.
