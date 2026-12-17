# StayGrubby Development Roadmap

**Roadmap B — how we build it.** This document tracks foundations, contracts, gates, sequencing and delivery risk. **Roadmap A**, [STAYGRUBBY_MASTER_ROADMAP.md](STAYGRUBBY_MASTER_ROADMAP.md), tracks *what* we build, why, and when users receive it. The two are kept in sync (see [AGENTS.md — Two roadmaps](AGENTS.md#two-roadmaps)); specialized documents (architecture, UI, food, sync, moderation, release gate) stay the detailed references. Established November 18, 2026.

**V1 feature freeze (owner, November 18, 2026):** until the first App Store release only corrections, data organization, launch polish and release work are built; new feature ideas are recorded as Post-launch in Roadmap A.

## 1. Lifecycle (LEGO: build ahead, activate later)

Every feature carries one status. These are separate states; reaching one never implies the next.

| # | State | Meaning |
| --- | --- | --- |
| 1 | Planned | Decided and scoped; no code |
| 2 | Foundation | Reusable components, models or contracts exist; no user-facing flow |
| 3 | Implemented | The flow works end to end in code |
| 4 | Verified | Focused automated tests pass (and Simulator review for UI) |
| 5 | Integrated | On `main` |
| 6 | Deployed | Backend parts live on the hosted project (where applicable) |
| 7 | Enabled | Reachable by users (no gate, or gate on) |
| 8 | Released | In a TestFlight/App Store build users have, and owner-accepted on iPhone |

**Hidden features.** Built-ahead code stays unreachable through normal navigation, including the owner's TestFlight builds, until it is enabled. Hiding UI is not security: the server enforces privacy and access on every operation, and unsafe or incomplete server functionality is never deployed because its UI is hidden. A hidden feature makes no writes, runs no background work, adds no polling and does not touch ranking or persistence.

**Gates.** Use the single server-managed `FeatureFlag` set (`StayGrubby/Social/FeatureFlags.swift`, `api.feature_flags`): off unless the server enables it for the account; offline, older servers and errors mean off. Debug review fixtures stay compile-time excluded from Release. Don't scatter one-off booleans; a gate is a `FeatureFlag` case with a comment saying what it waits for.

| Gate | State | Waits for |
| --- | --- | --- |
| `dish_aggregate_scores` | Planned (reserved) | Aggregate score/make-count backend (FOOD_ARCHITECTURE §10) |
| `account_privacy_follows` | Foundation (`SGLockedKitchenNotice`) | Follow model backend contract, RLS and client follow flow (§4) |
| `recipe_recovery` (Unlink + Recently Deleted) | **Deployed + Enabled** (owner-authorized, November 20, 2026; audience `everyone`). Build 6 failed on iPhone: `recipe_library` was missing from the client endpoint allowlist. **Integrated and owner-accepted in Build 7** November 22, including Choose a Dish, Unlink and recovery | `20261121023911_recipe_unlink_and_recently_deleted` (local `20261120180000`, renamed byte-identically); flag row inserted. Turn off with `enabled = false` |
| `dish_collections` (Dish Variations) | **Hidden in the app since December 16, 2026 (owner) via `FeatureFlag.hiddenInApp`; server flag still on.** **Deployed + Enabled** (owner-authorized, November 20, 2026; audience `everyone`); client integrated into the accepted Build 7 baseline; this audit does not claim a separate Variation-specific physical test | Migration deployed November 20, 2026 as `20261120150047_dish_collections` (local `20261118160100`, renamed byte-identically); flag row inserted. Turn off with `enabled = false`. Debug review: `--feature-flag dish_collections` |

## 2. Reusable components (LEGO inventory)

Reuse before building (AGENTS.md "Reuse Before Reinvention"). Current shared pieces worth knowing:

| Component | Where | Used by / ready for |
| --- | --- | --- |
| `SGScore` (`standard`, `outOfTen`, `medallion`, `pill`) | DesignSystem/SGScore.swift | Rows, results, Dish Details, The Pass card |
| `SGTabLabel` + tab icon assets (`TabPassFill`, `TabRankFill`, `TabKitchenFill`, `SousChefs`) | DesignSystem/SGTabIcons.swift | Tab bar; `SGToolbarIcon(asset:)` for the Sous Chefs toolbar |
| `SocialPostAuthor`, `SocialCompactScore`, `SocialPostCaption`, `SocialRecipeChip` | Social/SocialFeedView.swift, DishPostDetails.swift | The Pass card; ready for profiles and Discover cards |
| `SocialEngagementView<Accessory>` | Social/SocialCommentsView.swift | Card and Dish Details; trailing accessory slot (Recipe today, Shop This Dish later) |
| `DishDetailsSection` | Social/DishPostDetails.swift | Ordered Dish Details sections; `.shop` slots after `.recipe` |
| `SharedCookLookup` / `SharedCooksModel` | Social/SharedCookLookup.swift | Previous Cooks by exact `dishKey`, paginated, cached |
| `CookingStore.editCookDescription`, `CookDescriptionService`, `PublicDescriptionSync.attempt` | Cooking/CookDescription.swift, Social/PublicDescriptionSync.swift | Exact Cook description edits/legacy context/author lookup; old Dish fanout is a no-op |
| `DishCooksSection` + `CookMarks` / `CookTags` | Views/Cooking/DishParts.swift | Cook history (Latest / Top cook); ready for My Kitchen journal views |
| `SGLockedKitchenNotice` | Social/KitchenPrivacy.swift | Non–Sous Chef Kitchens now; private accounts later |
| `DishCollectionPolicy` / `DishCollectionStore` / `DishCollectionSummary` | Cooking/DishCollections.swift | Smart Collections: labels on Dishes, derived membership and best-cook ranking |
| `DishCollectionsField`, `KitchenCollectionsSection`, `DishCollectionView`, `MoveCookSheet` | Views/Cooking/DishOrganization.swift | Add to Collection in every Dish editor; My Kitchen; cook separation |
| `DishIdentityStore.move` | Cooking/DishIdentityStore.swift | Lossless cook separation (companion of `combine`) |
| `AuthorizedRemoteImage` + `ImageAccessCheck` | Social/AuthorizedRemoteImage.swift | One image pipeline; degrades safely without `api.image_access`; 5-minute permission reuse, off-main decode, `cachedImage` for first-frame display |
| `LocalPhotoCache` | DesignSystem/LocalPhotoCache.swift | Decoded local cook photos (40 MB memory, no disk) behind `DishPhoto`; use it for any new local photo view |
| `SocialEngagementOptimism` | Social/SocialCommentsView.swift | Optimistic Hands toggle; reads the fresh post a `socialEngagementChanged` notice carries |
| `SGLibraryHeader`, `SGCreateButton`, `SGFilterRail`, `sgTabHeader`, `sgHeaderAction` | DesignSystem/SGBrowseBar.swift | Every tab root (UI_ARCHITECTURE §13) |
| `SGPhotoViewer`, `SGLaunchView` | DesignSystem/SGPhotoViewer.swift | Full-screen photos; account restore |
| `DishPickerList` / `DishPickerRow` | Views/Cooking/DishSelectionView.swift | The one Dish picker (single and multiple selection) |
| `RecipeLibraryService`, `RecentlyDeletedRecipesView` | Social/RecentlyDeletedRecipes.swift | Unlink, Recently Deleted, Restore, Delete Permanently |
| `RecipeDishChooser` | Social/RecipeHistory.swift | Choose a Dish (relink) on the shared Dish picker; replaces the unused cook linker |
| `SupabaseAccountBackend.socialEndpoints` | Social/SocialTransport.swift | Every `api` RPC the app may call; `SocialEndpointAllowlistTests` scans the sources for endpoints the app uses |
| `TutorialPage`, `TutorialIllustration`, `TutorialView`, `FirstRunTutorial` | Tutorial/ | First-run kitchen tour, Settings replay, reusable marketing stills (UI_ARCHITECTURE "First run") |
| `FirstRunPreview`, `PreviewSocialBackend` | Tutorial/ | Debug-only first-run preview with in-memory profile setup (Settings › Developer Tools — Debug Only; [V1_RELEASE_GATE](V1_RELEASE_GATE.md#debug-only-first-run-preview)) |
| `WelcomeIntroduction`, `GrubRankEmptyState` | Accounts/AuthenticationGateView.swift, Views/Cooking/CookingRankingView.swift | Real Welcome opening and empty Grub Rank, shared with the preview |
| `check_release_excludes_preview.sh` | DevelopmentTools/ | Release, and any archive passed to it, contains no Debug-only preview code |
| `SeparateCooksSheet`, `FolderGrid`, `DishVariationsSection`, `VariationEditorSheet` | Views/Cooking/DishOrganization.swift | Dish separation and Dish Variations (cards, Create/Edit Variation) |
| `DishVariationCopy` | Cooking/DishCollections.swift | The one place the user-facing feature name is set |
| `RecipeShareChoice` / `RecipeAttachmentModel` | Social/RecipeSocial.swift | Composer Recipe consent with status line |
| `SGContentState`, `SGLoadingState`, `SGSectionHeader`, `SGBrowseSortMenu` | DesignSystem | Every empty/loading/error state and sort |
| `SGToast` | DesignSystem/StayGrubbyComponents.swift | Combine Dishes Undo; app-wide The Pass posting feedback (replaces `SGUndoToast`) |

## 3. Feature status (build view)

Product priority lives in Roadmap A; this is the implementation view. "Released" requires owner iPhone acceptance.

| Feature | Status | Notes / dependency |
| --- | --- | --- |
| Rank a Dish Recipe box + Grub Rank Recipes view (Dec 16) | Implemented on `claude/project-thread-80zoko` (Mac build/test + owner iPhone pending) | `RecipeIntakeCoordinator` (local `RecipeIntake.json` journal per account library; reuses `RecipePasteRequest` and `recipes save`), `RecipeIntakeCard`, `FoodBibleView` embedded under Grub Rank's header (`GrubRankSection.recipes`), `StayGrubbyTab.bible` removed, `GrubRankRequest.section`. Client only; no contract change. Blocker for cross-device original text: additive `recipe_content` field (owner migration approval) |
| The Pass card, comments sheet, Dish Details, Previous Cooks | Integrated (pending iPhone) | Exact `dishKey` integrated by Codex (d26b56c) |
| One canonical description per Cook ↔ Pass caption | Verified local model/sync/backend; nil-default follow-up tested against Claude `c1d6eab` (29 native tests / 33 executions) | Supersedes Dish-wide text/fanout; Claude UI binding/correction integrated in accepted main; backend **deployed** Nov 21 (`20261121161925`); Build 7 owner acceptance recorded in the release gate ([contract](COOK_DESCRIPTION_INTEGRITY.md)) |
| Standard Delete wording | Verified | Replaces "86" in actions and confirmations |
| Reliable background posting to The Pass (Dec 13) | Verified + integrated on local `main` (owner iPhone pending) | `SocialPublicationCoordinator` waits for drained sync, 1.5 s settle, retryable PT409/network/photo-not-ready with 2/5/15/30/60 s backoff, `notice` → `SGToast`. Client only; contract unchanged (`expectedRevision` must equal `accounts.sync_revision`) |
| Tab icon system | Verified (Simulator) | iPhone visual acceptance pending |
| Cook history marks (Latest / Top cook) | Verified | Presentation only; ranking unchanged |
| Locked Kitchen for non–Sous Chefs | Verified | Skips an empty profile-posts read |
| Saved Recipes / My Recipes | Enabled (Connected UI Phase 1) | Bookmarks only; no copy, no cook |
| Make This (cook another Sous Chef's Recipe) | Enabled as **Rank My Version** | Creates the user's own Dish/cook; creator attribution preserved |
| Public / private follow model | Foundation, gated | Backend contract (§4) |
| P0 The Pass / avatar photos on hosted | Verified (unit), iPhone pending | Client-only; works before and after `api.image_access` is deployed |
| Dish/Recipe integrity — separate a cook | Verified (unit + UI) | Client; server hardening `20261120171728` deployed Nov 20; share-option half deployed Nov 21 as `20261121161847` with Codex's chain |
| Grub Rank + New Dish / New Cook menu (Dec 10; replaces the Nov 18 straight-to-Rank a Dish +) | Verified (UI: `CreateAndEditMenuUITests`) | `SGCreateMenu` via `SGLibraryHeader(createChoices:)`; New Cook reuses `DishSelectionView` + `CookAgainFlow` |
| Dish Variations (Smart Collections) | Deployed + Enabled Nov 20; Create/Edit Variation, Remove from Variation; **V2 implemented + verified Nov 21** (card averages; scoped Grub Rank page, app-only) | Owner iPhone acceptance; reaches users only with the next build |
| Dish organization: Grub Folders, Combine Dishes, Split by Cook Name (Dec 10, 2026) | **Phase 1 (Grub Folders copy) implemented; Phase 2 combine engine (`DishCombine.swift`: N-way combine, folder union, Cook Name carry-over, in-memory Undo) implemented with unit tests; 2b (Recipes per cook) **deployed Dec 10** (owner-approved; `20261210185512_recipes_per_cook`, see supabase/README.md) with client sync of `recipeID`, a Recipe chooser on the Dish Recipe tab and Cook Again; **Phase 3 Combine Dishes UI implemented and verified Dec 10 (Claude; owner iPhone acceptance pending)**; 4 planned.** [DISH_ORGANIZATION_PLAN.md](DISH_ORGANIZATION_PLAN.md): Phase 0 + New Dish/New Cook and Edit on both tabs (**verified Dec 10, Claude**; owner iPhone acceptance pending); 1 Variations → Grub Folders copy (labels unchanged, no migration); 2 N-way `DishIdentityStore.combine` (folder union, Cook Name carry-over, Recipe choose/unlink, in-memory Undo); 3 Combine UI; 4 Split by Cook Name; 5 optional Sous Remakes server change. No schema/RLS change. Fixes two `combine` gaps (source folders dropped; source Recipe not unlinked) | Owner decisions D1–D7 |
| App-wide UI consistency / design system v2 | Implemented, Verified (focused UI), iPhone pending | UI_ARCHITECTURE §13; remaining exceptions §13.5 |
| Separate Cooks; Recipe → Dish details; contextual + | Implemented, Verified (UI) | — |
| Grub Rank views **Dishes / All Cooks / Grub Folders** (Dec 11, 2026, Claude; replaces All Dishes / Grub Folders) | Implemented, Verified (unit + focused UI); owner iPhone acceptance pending | `GrubRankSection` (`.dishes` default, `.cooks`, `.folders` behind `dish_collections`); Dishes uses `RankingsDisplayMode.topVersion` + `dishPositions`; app-only, no ranking/data/server change |
| Grub Folders hidden + Tickets read on open (Dec 16, 2026, Claude; owner request) | Implemented (unit `FeatureFlagTests`; UI `SharedSocialUITests`/`Stage3SocialUITests` updated); owner iPhone acceptance pending | `FeatureFlag.hiddenInApp = [.dishCollections]` makes `FeatureFlags.isOn` ignore the server flag (Debug `--feature-flag` still opts in for folder UI tests); un-hide by removing it. `SocialNotificationsView` loads the page, then calls `readAll`, keeping this visit's new dots; Mark All Read removed. No migration |
| Cook form entry order (Dec 13, 2026, Claude; owner steer) | Implemented (focused UI: `StageFAddRecipeUITests` order check); owner iPhone acceptance pending | `CookingMetadataForm` only: Photo (stays first, owner steer Dec 14) → Name (Dish name, Cook Name) → Notes (Description, Private Notes) → Cooked with (Tag a Sous Chef) → Details → Post to The Pass. Same fields, bindings and identifiers; app-only, no data/server change |
| Cook date from photo (Dec 16, 2026, Claude; owner request) | Implemented; unit tests written (`CookingMediaTests`, 3), Mac build/test pending | `LocalPhotoStore.captureDate` reads EXIF on device; `CookingDraft.usePhoto` sets `cookedAt` + caption flag. No schema, sync or upload change; saved JPEGs stay metadata-stripped |
| Suggested Cuisine from Dish name (Dec 11, 2026, Claude) | Implemented, Verified (unit: `CuisineInferenceTests`, `CuisineTests`, `CookingDiscoveryTests`, 25 tests; `CuisineUITests` custom-filter flow); owner iPhone acceptance pending | `CuisineInference.suggestion(for:)` lexicon → `CookingDiscovery.filterCuisine`; `CookingDetailsSheet` "Use suggested" (up to 3); `CuisineOptions` filter lists only present cuisines. App-only, no schema/sync/server change. Apple Foundation Models deliberately not used (not compiled in V1 per AGENTS.md) |
| AI cuisine sorting (Dec 13, 2026, Claude; owner request) | Deployed (`cuisine-classify` v1) + Implemented, Verified (unit 39/39, handler 8/8); owner iPhone acceptance pending | Opt-in `CuisineAI` → Edge Function `cuisine-classify` (Gemini, shared `reserve_recipe_import` burst guard); device cache per account; user Cuisine → AI → lexicon. No migration/sync change. Privacy Policy section added (publishes with the next `main` push) |
| Full-screen photo viewer | Implemented (Dish and post heroes) | Recipe photos and avatars next |
| Multiple-photo galleries | Planned | Reuse photo infrastructure; no new Storage writes until designed |
| Shop This Dish | Planned (post-V1) | `DishDetailsSection.shop` + engagement accessory slot; needs privacy/legal review |
| Discover | Planned (post-V1) | — |
| Website branded refresh + App Store launch switch | Deployed + Enabled (Dec 11, merge `d0b5060`, Worker `98de12c0`; Workers Build with live gate passed) | Launch flip = `Website/distribution.json` App Store URL ([Website/README](Website/README.md#app-store-launch-switch)); real app screenshots still to supply |
| Public sharing by default + Request as Sous Chef (Dec 13, 2026, Claude; owner decision "Flip all existing posts public") | Backend **Deployed** (`20261213234131_public_sharing`); app implemented (onboarding Public/Sous Chefs only, Settings → Profile Public toggle, one-time "StayGrubby is public" notice on The Pass, `LinkAuthorRequest` on unavailable post/Recipe screens); Mac build + owner iPhone acceptance pending | Contract: `social_identity audience` / `shareAudience`, `profile_link author`. Supersedes "private by default" sharing; The Pass stays Sous Chefs only. Hidden follow model (`account_privacy_follows`) not activated |
| Every profile always findable in Find Sous Chefs (Dec 13, 2026, Claude; owner decision: no search opt-out, only blocks hide) | Backend **Deployed** (`20261213234720_profiles_always_findable`: default true, trigger pins `discoverable=true`, existing profiles backfilled); app: Find Sous Chefs empty search says "No one found for @handle" (PR 5, merged); Public profile toggle removal is in the public-sharing app work; owner iPhone acceptance pending | `discoverable` column kept for payload compatibility and is always true; `social_people search` unchanged |
| Shared links tolerate tracking parameters (Dec 13, 2026, Claude; owner report: Facebook `?fbclid=` link showed "Link unavailable") | Website Worker: deployed with the main merge (Workers Build). App: implemented + unit-tested (`RecipesLinksTests`), reaches users with the next build | `link-worker.mjs` and `AppRoute` ignore every query item except a valid `ref` and never forward them; paths stay exact. No data, RLS or AASA change |
| Speed pass: optimistic Hands and comments, local photo memory cache, disk-cached shared photos, reused photo permissions, parallel Pass/comments reads (Dec 16, 2026, Claude; owner request) | Implemented; unit tests `SpeedPassTests`; Mac build/test + owner iPhone acceptance pending | App-only, no schema/server/ranking change. `socialEngagementChanged` may carry the fresh `SocialPost` (listeners patch instead of reloading). Caps: remote media 48 MB memory / 120 MB disk, local photos 40 MB memory only ([architecture](STAYGRUBBY_ARCHITECTURE.md#speed-pass-december-16-2026)) |
| Website V2 single-page homepage | Deployed + Enabled (`5395686`, Worker `e60de22b`, Nov 22; live gate passed) | Follow-up visual update: owner media (`Website/media/media.json` slots); Privacy correction + Community Guidelines published Nov 24 (`889d131`; custom Terms out of launch scope) ([Website/README](Website/README.md#website-v2-single-page-homepage)) |

## 4. Backend contracts for Codex

| Contract | Why | Client boundary today |
| --- | --- | --- |
| `cooking_attempts.public_description` / attempt `publicDescription`; owner-only `cook_description/get`; author-only post `sourceAttemptID` | One independent description per Cook, exact read-time caption, no duplicate editable field | `CookingStore.editCookDescription` + existing outbox; `CookDescriptionService.load`; remove all Dish-wide UI writes/fanout. Untouched new Cooks stay nil/omit the key; nil preserves legacy, empty string explicitly clears. `cook_description_version: 1` on the normal receipt gates durable sends; unsupported descriptions stop automatic retries with a service-update status; explicit Retry after deployment drains the unchanged causal queue. Ordinary nil-description operations continue on older servers. Backend rollout must precede UI activation ([contract](COOK_DESCRIPTION_INTEGRITY.md)) |
| ~~Integration blocker (Claude, Nov 21)~~ **Resolved by Codex `725f900` (integrated Nov 21)** — untouched new cooks keep `publicDescription = nil` and omit the key, so they sync against servers without `20261121030333`; only intentional description edits (including explicit clears) wait, visibly, with automatic retry stopped (owner-approved ordered hold, `2be24aa`) | New cooks keep syncing on today's production | Remaining gate: deploy Codex's chain before relying on description edits from a device |
| **Pre-existing UI test failure (found Nov 21)** — `Stage2OwnerCorrectionUITests.testSignatureAlignmentAtAccessibilitySize` finds no navigation bar on My Kitchen at accessibility size; fails identically on `main` 3f754bd | Test-only signal; not caused by the Cook description or Variations work | Fix the test's My Kitchen anchor (or restore the bar) in a later UI cycle |
| Follow model: `account_visibility` (`public`/`private`), `follows` with `pending/accepted`, searchable private accounts with a minimal locked card, RLS so only accepted followers read audience-scoped content | Public/private accounts (owner decision, Nov 18) | Current model stays: mutual Sous Chefs + discoverable flag; `account_privacy_follows` off |
| Cooked-at snapshot on posts | Dish Details cooking date | Shows the shared date |
| `20261120171728_dish_recipe_integrity` (owner-authorized, **deployed** November 20 ahead of the other pending files; local `20261118160000`, renamed byte-identically) | `recipes dish` returns only a Recipe whose `dish_id` is that Dish (fallback patched in place in `recipe_api_before_diet_index`); new legacy links that disagree with identity are skipped; provable legacy-only Recipes get their Dish (none in production) | `Backend/tests/hosted-order-rehearsal.test.mjs` proves Codex's pending chain still applies afterwards |
| `20261121161847_recipe_share_option_integrity` (split from the above; **deployed** Nov 21 with the moderation/text chain, local `20261118160050` renamed byte-identically) | `share_options` drops the legacy family-link step | Deployed after `20261121161446_dish_owned_recipe_share_options` |
| Public MVP moderation/text chain + canonical Cook descriptions (`20261121161421`…`20261121161925`, 11 files) | **Deployed** Nov 21, owner-authorized; data byte-identical, no backfill; one ledger-version collision repaired ([record](supabase/README.md)) | Build 7 client accepted; remaining: signed Gateway/Storage/staff rehearsal and reviewer enrollment (zero memberships verified November 22) |
| Staff moderation interface (Claude `005a178` + Codex `staff_status`, Nov 23; **integrated on main; backend deployed Nov 23**, flag `staff_moderation` **enabled Nov 24, staff only**) | Settings → Moderation over `moderation_review`: queue, report detail, reported photos, Dismiss/Hide; flag delivered only to current staff | Needs pinned owner enrollment, an App Store build containing the interface, then separate flag activation ([order](PUBLIC_MVP_MODERATION.md#in-app-staff-interface-settings--moderation)) |
| Love It reaction + Cook date label + comment layout (Claude, Nov 24; build 1.0 (10) candidate) | Implemented + Verified locally; owner device acceptance passed Nov 28. Love It: ScoreCalibration v2, compat fields for builds ≤ 1.0 (9); migration `20261128213512_love_it_reaction` **deployed Nov 28**; TestFlight 1.0 (10) pending approval |
| Grub Rank every-Cook view, View Recipe auto-attach, Cook page Share, Make My Version, Sous Remakes (Claude, Nov 28; 1.0 (10) candidate) | Implemented + Verified locally. Sous Remakes migration `20261129191910_sous_remakes` tested (PGlite) and **deployed November 29, 2026** (owner-approved); hidden until a count is above zero |
| Final UX audit (Claude, Nov 29; 1.0 (10) candidate) | Implemented + Verified (focused unit/UI tests). Cook N fallback (display-only, no data change), labelled Signature Dishes share, Recipe tab only with a Recipe, locked-Share reason, Community Guidelines always in Settings, Sharing & Privacy section, shorter composer copy. Details: V1_RELEASE_GATE “Final UX audit”. Owner physical acceptance pending |
| Owner acceptance follow-ups (Claude, Nov 29; 1.0 (10)) | Implemented + Verified (focused tests). `PostRecipeRecovery` (client, existing `share_post`, Sous Chef Recipes only), View Recipe/Make My Version chip row, Make My Version page redesign, Sous Remakes load fix + My Kitchen tile, test-kitchen examples. Repeat Cooks owner-accepted. Owner physical acceptance of the rest pending |
| The Pass post redesign + Sous Remakes verification (Claude, Nov 29; 1.0 (10)) | Implemented + Verified (focused UI/unit tests, backend flow test). Shared `SocialPostByline` / `SocialPostCredit` / `SocialPostCookActions` / `SocialPostLinkLabel` for card, Dish Details and Make My Version. Migration `20261130131959_sous_remakes_recipe_attribution` (Recipe credit only through a reserved Recipe cook) **deployed November 30** (owner-approved; stored SQL hash equals the file). Owner physical acceptance pending |
| Final pre-release UI consolidation (Claude, Dec 10) | Implemented + Verified (focused UI/unit/backend tests). Dish \| Recipe only (Cooks folded into Dish); `FoodStatsLine` + non-clipping `SGStatLine`; `RecipeStatsRow` scoped by `RecipeCookIndex`; recorded revisions on cook rows and in Recipe History; Pass post actions as side-by-side chips. Migration `20261210032035_recipe_cooks_index` (owner: Claude; deployed Dec 10, hash verified). Owner physical acceptance pending |
| Unified Recipe, Dish, Cook & The Pass design (Claude, Dec 9) | Implemented + Verified (focused UI/backend tests). Shared food parts (`SGFoodIdentity.swift`: `FoodIdentityBlock`, `FoodMetaLine`, `SGStatLine`, `ContainsLine`, `FoodNote`); Dish page **Dish · Cooks · Recipe** slider under the navigation bar, redundant View Recipe / Dish details buttons removed, unboxed stats line, Contains last; Pass post page on the same identity block with the community Sous Remakes count; `SousRemakeCache` (1 minute, memory only). Migration `20261209195639_sous_remakes_post_count` (read-only `post` action, owner: Claude; deployed Dec 9, hash verified). Attribution audit of every entry point: no gaps. Owner physical acceptance pending |
| Recipe, Dish & Cook UX overhaul (Claude, Dec 9; physical iPhone feedback) | Implemented + Verified (focused unit/UI tests). Compact Recipe reader (`RecipeFactsPanel`: `RecipeTimeStrip` + inline `RecipeServingSelector`, no servings card; actions after the facts; section titles with counts); pan-size yields scale as batches (`RecipeYield.vessel`). Missing Dish score from Food Bible fixed at the root (`ScoreUnlockEnvironment`; only Grub Rank had provided the score gate). Dish page: `DishStatsRow` (Your Cooks · Sous Remakes · Average Score over `DishStats`), no "From your Grub Rank" eyebrow or duplicate cook counts; `DishVariationsSection` after the cooks with a layers icon and Cook / Variation / Recipe History wording. Client only; no schema, sync, provider or ranking change. Owner physical acceptance pending |
| Shared Dish edit menu on The Pass (Claude, Dec 13) | Implemented; Mac build/UI test and owner physical acceptance pending. `DishEditMenuItems` (Edit Dish → Edit Recipe or Add Recipe) is the one edit group for `DishActions`, `RecipeReaderToolbar` and the owner's `SocialPostActions`. Post Add Recipe reuses `AddRecipeFlow(.dish)` then `RecipePostSharingEditor`; Edit Recipe reuses `RecipeReaderModel` + `recipeReaderPresentation`. No new request types, no migration. Test: `PublicDescriptionUITests` asserts the post ⋯ group |
| Universal Recipe scaling + paste cleanup (Claude, Dec 8; TestFlight feedback) | Implemented + Verified (focused unit/UI tests). Foundations: `RecipeYield` (yield model), `RecipeScaling` + `KitchenGrid` + `CountNoun` (deterministic engine on the accepted `IngredientParser` grammar), `RecipeServingSelector` (shared control in `RecipeReadingBody`), `RecipeTextNormalizer` (one list cleanup for Paste Ingredients, inline paste, AI review, Continue Manually, `preparedForSave` and the reader). Client only; no schema, sync or provider change. Owner physical acceptance pending |
| `20261120150047_dish_collections` (deployed November 20, 2026 as `20261120150047_dish_collections` (local `20261118160100`, renamed byte-identically); applied alone on hosted head `20261115154948`, independent of the other ten pending migrations) | `dishes.collections text[]` (≤20 labels, ≤40 chars), accepted by the cooking outbox only when sent, restored as `collections` (null when empty) | Client always sends the key; older servers ignore it |
| `api.image_access` (deployed November 21) | Permission read before reusing cached photos | Client falls back to fresh Storage downloads while it is missing |
| Optional comment Hands | Hands on comments | Not shown |

Contract rules: authenticated RPC/Edge action, DTO documented in the owning domain doc, PT409 for conflicts (never 40001/40P01), RLS on every read, backward compatible with the shipped client, migration header with growth/retention.

**Final security candidate:** `20261123225308_staff_reported_photo_operation.sql` changes only the staff reported-original GET predicate to Supabase’s existing prefix-normalizing helper; no grants/RLS/records change. 34 real local signed/byte/erasure checks and 22 new regression assertions pass. Production deployment is not authorized. Owner/admin versus moderator roles, auditable role changes and last-admin protection are locally implemented/tested, awaiting activation approval; owner-only launch staffing needs no backup/new account. Self-review remains prohibited; deliberate erasure and authenticated operator recovery are tested ([procedure](PUBLIC_MVP_MODERATION.md#owneradmin-roles--locally-implemented-activation-pending)).

## 5. Sequencing and parallel work

1. ~~Integrate the November 18 UI milestone with Codex's instant image publishing (`d475257`)~~ — done locally on `main` November 18 (one UI_ARCHITECTURE conflict, both sides kept).
1a. Integrate the P0 photo fix + Dish integrity milestone (`agent/claude`); owner iPhone check of Pass photos first.
1b. Deploy (owner-authorized) Codex's migrations with `20261118160050`. ~~`20261118160000` integrity core~~ — deployed November 20. ~~Dish Variations migration and `dish_collections` flag~~ — deployed and enabled November 20.
1c. P2 app-wide UI consistency pass (UI_ARCHITECTURE §10.1).
2. Physical iPhone acceptance of the UI milestone → next TestFlight candidate (owner authorizes upload).
3. Codex: exact-Cook description contract; Claude binds description UI, then integrated/deployment acceptance. Follow-model work stays separate; Claude builds the gated client flows against the documented DTOs in parallel.
4. Enable gates one at a time after hosted acceptance.

Ownership: Claude owns SwiftUI presentation, design system and client flows; Codex owns Supabase schema, functions, RLS, sync contracts and client transport changes that alter a contract. Shared files are reconciled at authorized integration.

## 6. Testing and release gates

**November 22 release gate:** owner accepts Build 7; Website V2 is live; all 65 production migrations match. The focused audit found no confirmed live exposure/data-loss defect. Prior SQL moderation/erasure/privacy assertions and synthetic Edge evidence are reused. **34 real local signed Auth/Storage/moderation/erasure checks now pass** with the pending operation-prefix correction; 22 focused new SQL assertions cover it. Corrected the local harness’s obsolete `image_reviews` prerequisite/cleanup assertion; production behavior is unchanged. Sole-owner launch staffing replaces the backup-reviewer requirement. Minimal admin/moderator role management/audit/last-admin protection is locally implemented and tested, not activated. Staff enrollment/workflow, correction deployment approval, legal coverage, external alert delivery/recovery plan and App Review access/disclosures remain required. [Exact evidence and next actions](PUBLIC_LAUNCH_SECURITY_REVIEW.md). No integration, deployment or upload authorized in this cycle.

- Focused tests for changed behavior plus narrow regression where shared code changed (AGENTS.md verification table). Don't rerun frozen ranking/photo-sync suites when untouched.
- Every new reusable component gets a unit or UI assertion where it carries logic (e.g. `SharedCookOrder`, `PublicDescriptionSync.needsUpdate`).
- TestFlight candidate: Debug + Release builds, focused suites, secret scan, whitespace, Simulator visual review (light/dark/large type), then owner iPhone acceptance. Upload only with explicit authorization.
- Release-state tracking: code implemented → integrated → locally verified → backend deployed → iPhone accepted → TestFlight-ready → distributed (mirrors §1).

## 7. Capacity and safety

- No writes from navigation; Cook descriptions change only after an explicit save; unchanged description saves create no operation/write. Pass captions are read-time projections; no 20-cook fanout remains.
- Read caches stay bounded (`AccountContentCache`, 120 s freshness; media cache 120 MB / 24 MB low-space).
- Locked Kitchens skip a request; Dish Details refreshes on return only when stale.
- Hidden features add no polling, background work or Storage objects.

## 8. Technical debt that affects delivery

| Debt | Impact | Plan |
| --- | --- | --- |
| Stale UI tests — **Dec 10: the Phase2CReview, Polish (2), ConnectedDish (2) and ConnectedRecipeSharing flake fixed** ([triage](V1_RELEASE_GATE.md#baseline-ui-test-triage--december-10-2026)); **Dec 11 (App Store readiness): the remaining five UI and three unit failures updated to current behavior** (SocialUX switch retry helper, Stage2Product Cuisine search, ReviewEnvironment Course row, Stage5Polish in-page Share and Add Recipe Cancel, share-sheet image + caption, per-cook description); **Simulator run Dec 11: unit 19/19, UI 7/7 pass; the ScoreUnlock locked-detail failure was a stale assertion matching the "Score locked" label, no leak** ([audit](V1_RELEASE_GATE.md#app-store-readiness-audit--december-11-2026)) | Noise in regression runs | Run once on the Mac lane before the App Store build |
| Add Manually nested navigation (`RecipeEditor` owns a `NavigationStack`) | Back + Cancel | Embedded editor mode, coordinated with the Recipe editor owner |
| Legacy caption/Dish conflicts and old Dish-bound UI | Seven active hosted value differences, three historical-caption groups (overlap possible) | No guessed overwrite; owner-only evidence and explicit per-Cook choice. Claude UI binding before release (§4) |
| Client features that silently depend on pending migrations | The Pass photo P0 (Nov 18) | Every client call to a pending function must degrade (missing-function → fallback) and be listed in §4 until deployed |
| Two search entry patterns, fixed filter rows, text Sort menus | Inconsistent library chrome | P2 pass (UI_ARCHITECTURE §10.1) |

**November 23 final security candidate:** photo normalization, staff roles and staff status are **deployed** (November 23, owner-authorized; see [supabase/README.md](supabase/README.md)); enrollment and the flag remain pending. Owner identity `grubwithguy` has one active read-only match; no enrollment performed. Twenty role assertions, real concurrent demotion and encrypted restore of all Auth/application/Storage-catalog tables plus seven photo files across four buckets pass. Free-email setup and backup destination/key custody remain owner actions. [Exact final activation package](DevelopmentTools/operations/README.md). No merge/push/deployment or Apple auth/demo change authorized.

**Staff interface integration, November 23:** Claude `005a178` is implemented/verified on its branch; Codex now supplies the compatible stable `api.staff_status` own-role projection and staff-only delivery of `staff_moderation`. Three security migrations await authorized integration/deployment; no enrollment/flag activation. [Ordered integration and activation](DevelopmentTools/operations/README.md#staff-status-and-claude-005a178-integration). No native UI or production data changed in the endpoint cycle.

**November 24 Love It preflight:** GO for the function-only migration after approval; 68 hosted predecessors match, all 73 existing scores have zero proposed delta, and 221 focused disposable assertions pass. Older builds deliberately show Liked fallback, not exact Love It scores; uniform mixed-version display is not supported. No deployment performed. [Evidence, caveats and production sequence](LOVE_IT_PRODUCTION_PREFLIGHT.md).
