# StayGrubby V1 Release Gate

Canonical release checklist — reconciled November 22, 2026 against accepted main `c6fb1c3` and owner-accepted Build **1.0 (7)**; MVP timeline (target January 2027, stretch December 2026) and the MVP Required / Post-launch classification live in the [roadmap](STAYGRUBBY_MASTER_ROADMAP.md#development-strategy--accelerated-public-mvp-owner-decision-november-16-2026). External TestFlight is optional; physical iPhone acceptance is owner-led through Xcode. Sequence: internal TestFlight → Connected UI Overhaul and near-term product work → **this gate** → Release Candidate → App Store V1 ([roadmap](STAYGRUBBY_MASTER_ROADMAP.md)). The UI overhaul is the last normal product work before this gate; Discover, Personal Cooking Intelligence, Want to Cook and Collections are not V1 requirements. This gate authorizes no submission, upload, credential change, paid service or destructive real-account test. Record evidence/owner decisions here during the separately requested gate; unchecked items are not compliance claims.

- [x] **Cook / Pass description integrity:** backend chain deployed November 21, client correction integrated into the accepted baseline. Owner approves Build 7 and existing-data checks. Blank new Cooks use nil; intentional unsupported descriptions preserve the causal queue without retry storms. [Contract](COOK_DESCRIPTION_INTEGRITY.md).

## App Store release — 1.0 (15) live January 1, 2027

- [x] **Released:** the public listing is https://apps.apple.com/us/app/staygrubby/id6822883725 (free, 18+).
- [x] **Website launch switch:** `Website/distribution.json` holds the listing; the homepage, `/beta` and shared-link pages offer the App Store download ([details](Website/README.md#app-store-launch-switch)).

- [x] **Submitted for App Review** by Guy on December 30, 2026 (owner: "submit approved"). Release was set to **manual**.
- App Store Connect state at submission: build 15; listing text, review notes (public demo post for Report/Block, no recording), review contact; sign-in not required; 18+ (questionnaire computes 13+); App Privacy published; Free in 174 regions (all except China mainland); China compliance answered No; EU DSA: non-trader; eight 1206×2622 screenshots in the medium Dynamic Island iPhone slot.
- Next update, if it turns on cooking videos: update App Privacy and the review note ([draft](APP_STORE_SUBMISSION.md#3-videos-next-update-with-cooking-videos-proposed-january-1-2027-not-submitted)), re-read the YouTube, TikTok and Meta embed terms, add the YouTube Terms of Service line to the Terms of Use, and play one video of each kind on an iPhone.
- Next update: the under-18 Declared Age Range check (draft PR 78), see Roadmap A Post-launch Priority.

## TestFlight 1.0 (15) — prepared December 29–30, 2026 (replaces the unuploaded 1.0 (12), (13) and (14) archives)

Owner order (December 29): finish "Rank dishes from tag notifications", quick owner test, then TestFlight. Later that day Guy changed the ranking question to **"Which tastes better?"** (wording only, no ranking change), so the 1.0 (12) archive was never uploaded and is superseded by 1.0 (13) from the updated `main`. TestFlight only; App Store review is separate and needs its own "submit approved".

- **Build number: 1.0 (15).** Last upload was 1.0 (11) on December 18 (`main` `d2ab7c6`); 1.0 (12), (13) and (14) were archived but never uploaded. Pass `CURRENT_PROJECT_VERSION=15` at archive time only; the checked-in value stays unchanged, as for 7 and 11. Version stays 1.0.
- **Source:** `main` after the tag-notifications PR merges and Guy's quick test passes. Merging also redeploys the website (policy unchanged since December 28).
- **Steps (Mac, one session, after Guy's go):** pull `main` → `sh DevelopmentTools/check_release_excludes_preview.sh` → `xcodebuild archive -scheme StayGrubby -configuration Release -destination 'generic/platform=iOS' CURRENT_PROJECT_VERSION=15` (automatic signing, Guy's Apple ID already in Xcode) → check the archive with the same script plus the archive path → Xcode Organizer → Distribute App → App Store Connect → Upload (or `xcodebuild -exportArchive` with an App Store Connect upload export). Record the archive commit and upload here.
- **Only Guy:** the go after his quick test; the Mac awake with Xcode signed in; after processing (about 15–30 minutes) paste the What to Test notes below in App Store Connect → TestFlight → 1.0 (15), and install from TestFlight. Export compliance is answered by `ITSAppUsesNonExemptEncryption = NO`. Internal testers get it automatically; an external group would need Apple's beta review.

- [x] **1.0 (12) archived December 29, 2026 (superseded, not uploaded)** from `main` `47d3d49` (includes PR 54 What to Test and PR 55 rerank-after-delete), built from a clean `git archive` copy. `check_release_excludes_preview.sh` PASS on the source and on the archive. Archive: `CFBundleVersion` 12, `CFBundleShortVersionString` 1.0, `ITSAppUsesNonExemptEncryption` false, `com.guyrettig.StayGrubby`. Archive copied to `~/Library/Developer/Xcode/Archives/2026-12-29/StayGrubby 1.0 (12).xcarchive`.
- [x] **1.0 (13) archived December 29, 2026** from `main` `73ac52d` (PR 58, "Which tastes better?"), built from a clean `git archive` copy. `check_release_excludes_preview.sh` PASS on the source and on the archive; `CFBundleVersion` 13, version 1.0, `ITSAppUsesNonExemptEncryption` false. 0 errors, the same 102 existing Swift concurrency warnings as 12. In Organizer as StayGrubby 1.0 (13). 1.0 (12) was confirmed never distributed.
- [x] **1.0 (14) archived December 30, 2026 (superseded, not uploaded)** from `main` `383c023`: adds the December 30 bundled Privacy Policy (link previews). Same checks passed.
- [x] **1.0 (15) archive** (December 30, from `main` `75811c0`) from `main` after the Post to The Pass audience wording fix (December 30): the composer said "Only your Sous Chefs see posts" even for Public accounts, whose posts open for anyone with the link. The copy now follows the Public / Sous Chefs only setting. Wording only; visibility is unchanged and server-enforced.
- [x] **Upload 1.0 (15)** (December 30: Guy clicked Distribute in Xcode Organizer; processed the same evening, What to Test notes saved in TestFlight). For 1.0 (12), `xcodebuild -exportArchive` (App Store Connect upload, automatic signing) failed with "Failed to Use Accounts": the Apple ID credentials need an interactive keychain unlock. Guy uploads from Xcode Organizer → StayGrubby 1.0 (15) → Distribute App → App Store Connect → Upload. Tick this when App Store Connect shows the build.
- Report/Block review recording exists: `Grub Ranked/AppStoreDrafts/report-block-demo.mp4` (November 23, 2026, 54 s, 1320×2868; git-ignored). It predates the December UI changes; re-record before App Store review if it no longer matches.

**What to Test (paste into TestFlight):**

```text
New since build 11:
• Ranking now asks "Which tastes better?" when you pick between two cooks.
• Post to The Pass now says who can see the post: with Public sharing, anyone with the link; with Sous Chefs only, just your Sous Chefs.
• The in-app Privacy Policy is updated for link previews.
• StayGrubby opens on The Pass. The red + beside the tab bar starts a New Dish, New Cook or New Recipe from anywhere.
• The Pass has a new post layout: tagged Sous Chefs at the top, credit under the Dish, and Share next to Hands and comments.
• Tag a Sous Chef lists the people you tag most first, and tagged people show on the post right away.
• Tickets has a new page. A tag Ticket opens the post, and Rank It fills in the Dish for you so you can rank your own cook.
• You can tag Sous Chefs in a Recipe you share.
• Remakes credit the person you made it from and the original creator.
• Every Kitchen page looks the same, with that person's Sous Chefs and a Request button.
• Large text sizes now wrap whole words across the app.
• Posts ranked from a tag show View Recipe. Make My Version opens the ranking form straight away.
• Tap "Inspired by" or "Original by" to open that post.
• Deleting a cook now warns that its post on The Pass, with its comments and Hands, goes too.
Please check: posting, tagging and ranking from a Ticket, Make My Version, Share from a post, and the + button with the keyboard open.
```

## App Store readiness re-check — December 28, 2026

- [x] Re-checked after PRs 31–37 ([details](APP_STORE_SUBMISSION.md#readiness-update--december-28-2026-last-changes-before-the-release-build)): Apple requirements still met; Privacy Policy updated for tagged people on posts (effective December 28); review notes and description updated.
- [ ] Release build after the in-progress UI threads merge (large-text wrapping, bottom-bar + and opening on The Pass, Tickets page, Pass post layout); screenshots from that build; owner approves upload and submission.

## App Store readiness update — December 19, 2026

Owner restarted App Store release prep on 1.0 (11). Details and the remaining owner steps: [APP_STORE_SUBMISSION.md](APP_STORE_SUBMISSION.md#readiness-update--december-19-2026-build-10-11-on-testflight).

- [x] Re-audit after public-by-default sharing, Recipes in Grub Rank and the auto-accepted Recipe box: every Apple requirement still met.
- [x] Privacy Policy corrected for the auto-saved Recipe box, Create with AI and Recipes vocabulary (effective December 19); bundled-policy test updated. Consent sheet copy matches the auto-accept flow.
- [x] App Review notes and description updated (no "private by default", no Food Bible; reviewer path to Report/Block through a public post link).
- [ ] Owner: approve publishing the policy, choose 1.0 (12) (recommended, after Tag a Sous Chef ordering) or 1.0 (11), App Store Connect entries, then "submit approved".

## Shared link previews — December 30, 2026

- [x] Previews show the Dish or Recipe name and photo card for Public items only (owner decision); everything else shows the brand card. Backend `20261230002737_link_preview` and Edge Function `link-preview` deployed; backend, function and website tests pass. No app change: 1.0 (13) works with it as archived.
- [x] Privacy Policy updated, effective December 30. The bundled copy in 1.0 (13) keeps the December 29 text until the next build; the website copy is the one App Store Connect links.
- [ ] Owner: send a new link in Messages and check the preview.

## Make and rank a deleted cook again — December 29, 2026

- [x] Backend `20261229133323_rerank_after_delete` deployed (one nullable column, four private helpers, five function bodies); `rerank-after-delete.test.mjs` (39) and the full backend suite pass. No app, ranking, privacy or access change; works in shipped builds.
- [ ] Owner iPhone acceptance.

## View Recipe on tagged cooks; Make My Version opens the form; credits open their post — December 29, 2026

- [x] Backend `20261229030531_credit_opens_post` deployed (one read-only function body); full backend suite passes. No ranking change. Privacy Policy says a Recipe copied from a tag is shared like your other Recipes (effective December 29); bundled-policy test updated.
- [x] Mac build, 55 focused unit tests and 22 focused UI tests pass (iOS 27.2 Simulator, December 29). Two needed a test-data or expectation fix; `testCaptionExpandsAndCommentsSheetWorksWithoutLeavingTheFeed` failed once on a busy Mac and passed on rerun.
- [ ] Owner iPhone acceptance.

## Red + to the right of the tab bar — December 29, 2026

- [x] No migration, privacy, ranking or share-card change.
- [x] Mac build, 2 focused unit tests and 7 focused UI tests pass on the iOS 27.2 Simulator, and the + test passes on iOS 26.5; + hides while the keyboard is open (checked on iOS 27.2); light and dark pages inspected on iPhone 17 and an iPhone SE, December 29. No iOS 17 or 18 Simulator is installed, so the flat-bar layout there is not checked.
- [ ] Owner iPhone acceptance.

## Opens on The Pass; app-wide + — December 28, 2026

- [x] No migration, privacy, ranking or share-card change.
- [x] Mac build, 11 focused unit tests and 31 of 40 focused UI tests pass on the iOS 27.2 Simulator, December 28.
- [x] The other 9 (CreateAndEditMenu 1, ProductStructure 1, FoodBible 7) and `PublicDescriptionUITests.testEachCookKeepsItsOwnDescriptionAndThePassEditsTheExactCook` fixed in the tests, no app change: all 10 pass on iOS 27.2 and 26.5. iOS 27 no longer gives XCTest a menu item's identifier, so tests use `menuItem(_:)`.
- [ ] Other UI tests that look up ⋯ menu items directly (FoodBibleV2, DishOrganization, Stage5Polish, RecipeSocial and more) still need `menuItem(_:)` to be reliable on iOS 27; run them on iOS 26.5 until then.
- [ ] Owner iPhone acceptance.

## Tickets page matches The Pass — December 28, 2026

- [x] Backend `20261228134637_ticket_food` deployed (additive): `tag-tickets.test.mjs` and the full backend suite pass.
- [x] Mac build, 18 focused unit tests and 15 of 15 focused UI tests pass (iOS 26.5 Simulator); light, dark and largest-text pages inspected, December 28.
- [ ] Owner iPhone acceptance.

## The same pieces everywhere — December 26, 2026

- [x] No migration, privacy, ranking or share-card change.
- [x] Mac build, 79 focused unit tests and 51 of 57 focused UI tests (December 26). The other 6 fail the same way on `main`: ConnectedDish 2, DishOrganization 3, Stage4Recipe 1.
- [ ] Owner iPhone acceptance.

## One Kitchen page for everyone — December 25, 2026

- [x] Backend `20261225205027_kitchen_pages` deployed (additive, read-only): `kitchen-pages.test.mjs` and full backend suite pass.
- [x] Privacy Policy says who sees your Sous Chefs list (effective December 25); bundled-policy test updated.
- [x] Mac build, 16 focused unit tests and 23 focused UI tests pass (December 26, `e7ecfd2`).
- [ ] Owner physical acceptance on iPhone.

## Rank It from tags; tags in Recipes — December 23, 2026

- [x] Backend `20261224001332_tag_tickets` deployed (additive): `tag-tickets.test.mjs` and full backend suite pass.
- [x] Privacy Policy says what a tag shares (effective December 23); bundled-policy test updated.
- [x] Mac build with 53 focused unit tests and 13 focused UI tests, including those suites (December 24; two test-only expectation fixes).
- [ ] Owner physical acceptance on iPhone.

## Remake and Recipe credit — December 23, 2026

- [x] Backend `20261223210221_remake_original_creator` deployed (additive); backend tests pass.
- [x] Credit visible to everyone who can open both posts: `20261224001625_credit_visible_to_everyone` deployed (owner-approved); Privacy Policy sentence added.
- [x] Mac build and `SocialCookingAttributionTests` (December 24).
- [ ] Owner physical acceptance on iPhone.

## Tag a Sous Chef ordered by most tagged — December 19, 2026

- [x] Backend `20261219014006_sous_chef_tag_order` deployed (read-only, additive); backend tests pass.
- [x] Mac build and `SocialEndpointAllowlistTests` (December 24).
- [ ] Owner physical acceptance on iPhone.

## Retry pop-up, discard warning, AI choices on one line — December 18, 2026

- [x] Implemented with UI tests (`StageFAddRecipeUITests` format-failure, discard and one-line tests).
- [x] **1.0 (11) uploaded to TestFlight** December 18, 2026 (owner: "great new testflight upload now"), Release archive of `main` `d2ab7c6`, build number set at archive time only (checked-in value unchanged), release check PASS, automatic signing; not submitted for review. Previous archive on the Mac: 1.0 (10).
- [ ] Owner TestFlight check of 1.0 (11).

## Recipe formatting on the first tap, round 2 — December 18, 2026

- [x] Root cause (logs 15:58–15:59 UTC): Flash-Lite 503 for about a minute; two in-request retries were not enough. Now five bounded retries in a 45 s deadline with a second Flash model alternated in. Handler tests 36/36 (new fallback test), Gemini-first 26/26, diagnostic review 9/9.
- [x] `recipe-import` version 8 deployed December 18, 2026 (ezbr `8d2d83bc…`, recorded in supabase/README.md).
- [ ] Owner iPhone check: format the French toast text on the first tap.

## Recipe formatting reliability — December 18, 2026

- [x] Root cause from `recipe-import` logs: Gemini 503 UNAVAILABLE on roughly half of first attempts. Edge Function retries a 500/502/503/504 at most twice in-request (one reservation); app background retry capped at six. Prompt: time-aware ordering and named long phases with durations. Handler tests 35/35 (new bounded-retry test), Gemini-first 26/26, diagnostic review 9/9 (Node type stripping with a `Deno.test` shim).
- [x] `recipe-import` version 7 deployed December 18 (owner standing rule "just do the recommended one", plus his request to fix formatting); hash recorded in supabase/README.
- [x] Mac build (no errors) and focused tests at `0c81d51`, December 18: unit `RecipeIntakeTests` 5/5; UI `StageFAddRecipeUITests` 7/7 including `testRecipeBoxWriteItMyselfSkipsAI`. Merged in PR 25.
- [ ] Owner iPhone check (see thread checklist).

## Recipe box polish — December 17, 2026

- [x] Client: automatic acceptance with toast, retry with backoff and on reconnect, ranking result reduced to Dish + Share with toasts. Edge Function `recipe-import`: prompt-only change for efficient step order.
- [x] `recipe-import` version 6 deployed December 18 on the owner's go; hash recorded in supabase/README.
- [x] Mac build (no errors) and focused tests at `c124d33`, December 18: unit `RecipeIntakeTests` 5/5; UI `StageFAddRecipeUITests` 6/6, `OneDishIdentityUITests` 1/1, `SocialUXUITests` 4/5. The one failure (`testDefaultOffCanShareCompletedCookWithLockedScore`) opened the social-review fixture's own post instead of the new one; the test now opens the post by title (merged in PR 15, not yet re-run on the Mac).
- [ ] Owner iPhone check (see thread checklist).

## Recipes list as Grub Rank rows — December 17, 2026

- [x] Implemented client-only (no data, ranking, calibration, backend or identifier change): Grub Rank → Recipes, Saved Recipes and My Kitchen's Recipes use compact Grub Rank-style rows instead of two-column photo cards. New unit `RecipePhotoLinkTests.recipeRowScoreUsesTheDishsBestRankedCook`; `PassAndPhotoRenditionTests` updated for the removed `.cookbook` photo role.
- [x] Mac build (iPhone 17 Simulator, iOS 26.5, December 18) and focused tests at `4d882e3`: unit `RecipePhotoLinkTests` + `PassAndPhotoRenditionTests` 5/5; UI `FoodBibleUITests` + `FoodBibleV2UITests` 15/15 (two timing failures on the first run, `testPasteIngredientLinesStaysInSelectedSection` and `testReorderMoveAndDeleteRowsAndSections`, both passed unchanged on rerun; neither touches the changed rows).
- [ ] Owner iPhone check: Grub Rank → Recipes shows one row per Recipe with a square thumbnail, Dish name, cuisine · time, cook status and score; tap opens the Dish's Recipe tab; Saved and My Kitchen → Recipes look the same; largest text size stacks text under the photo.

## Recipe box in Rank a Dish; Food Bible folded into Grub Rank — December 16, 2026

- [x] Implemented client-only (no migration, Edge Function, ranking or calibration change). External-AI consent unchanged: the existing one-time notice shows before the first background format; declining keeps the text unformatted and never sends it.
- [ ] Mac build, new unit `RecipeIntakeTests`, updated `DishOrganizationTests` and the UI tests moved from the Food Bible tab to Grub Rank → Recipes (`openRecipes()` / `tapNewRecipe()`), plus new `StageFAddRecipeUITests.testRankADishRecipeBoxKeepsTextAndGoesStraightToRanking`. Not compiled in the cloud container (no Xcode).
- [ ] Owner iPhone check: tab bar is The Pass · Grub Rank · My Kitchen; Grub Rank shows Dishes · All Cooks · Recipes; + offers New Dish · New Cook · New Recipe; Rank a Dish with pasted Recipe text → ranking starts at once → review card (title, servings, counts) → Looks good / Edit; Dish name unchanged; skipped review shows Review Recipe on the Dish page.
- [x] Website copy tracks the current app (December 18, 2026): no Food Bible tab, Recipes in Grub Rank, the one Recipe box, cuisines, cook date from the photo, public-by-default sharing. The older Instagram kit still says Food Bible; the December 18 #stayGRUBBY line campaign (`Marketing/stay-grubby/`) uses current vocabulary and has App Store screenshot designs waiting on real screenshots.

## Reliable background posting to The Pass — December 13, 2026

- [x] Cause: automatic share raced post-save sync commits (server `PT409` "Wait for cooking sync") and was failed on the first try; now waits for drained sync, retries with bounded backoff and reports with a light toast. Client only; no migration or Edge Function.
- [x] Unit `SocialPublicationTests` (new sync-race retry, exhausted→failed→user Retry, waits for journal, retry classification), `AutomaticPostRecipeTests`, `SharedCookingTests`: 23/23. UI (iPhone 17 Simulator, iOS 27.2): `CombineDishesUITests` (shared toast Undo), `SocialUXUITests.testDefaultOnOverrideOffAndNewVersionUsesCurrentDefault`, `PublicDescriptionUITests.testEachCookKeepsItsOwnDescriptionAndThePassEditsTheExactCook`, `StageFAddRecipeUITests.testCookAgainStartOffersTheDishRecipeOrWithout` pass. `SocialUXUITests.testDefaultOffCanShareCompletedCookWithLockedScore` fails at line 81 ("Score locked" after opening the first My Kitchen post, which is the review fixture post) — identical on unchanged `main` `ae36e48`, so pre-existing and not caused by this change; queued for test triage.
- [ ] Owner iPhone check: New Dish with Share on → "Dish posted" toast, post on The Pass.

## App Store readiness audit — December 11, 2026

Owner decision (December 11): no more TestFlight rounds; the next uploaded build goes to App Store review (submission still needs explicit approval). Requirement-by-requirement audit and the owner's App Store Connect steps: [APP_STORE_SUBMISSION.md](APP_STORE_SUBMISSION.md#readiness-audit--december-11-2026-owner-no-more-testflight-next-build-goes-to-app-store-review).

- [x] Account deletion with Apple token revocation, Sign in with Apple only, Report/Block/text screening/staff moderation, live Privacy/Support/Community Guidelines pages, export compliance and permissions: already built and verified present.
- [x] Privacy manifest declares collected data types (`NSPrivacyCollectedDataTypes`) matching the privacy labels; new `PrivacyManifestTests.collectedDataTypesMatchThePrivacyLabels`.
- [x] Stale baseline UI tests updated to the current UI (no app change): `Stage5PolishUITests.testDishToolbarEditAndRerankUseNativeActionsMenu` (Share sits in the page beside Cook Again, the toolbar keeps the ⋯ menu), `…testNewRecipeDefaultAndThePassShowsNoRecipeOnlyActivity` (Add Recipe closes with Cancel, `add-recipe-done`), `ReviewEnvironmentUITests` (measures a Course filter row; Grub Rank no longer offers Avoid).
- [x] Simulator run (iPhone 17, iOS 27.2, one lane, `agent/claude` branch `claude/app-store-readiness`): unit `PrivacyManifestTests`, `RankingsPresentationTests`, `SharingPresentationTests`, `Stage2OwnerCorrectionTests` 19/19 pass; UI `Stage5PolishUITests` (toolbar ⋯ menu, New Recipe default/The Pass) 2/2, `ReviewEnvironmentUITests` 2/2, `SocialUXUITests.testDefaultOnOverrideOffAndNewVersionUsesCurrentDefault`, `Stage2ProductUITests.testCookEntryDishTextMetadataTaggingAndPersistence` and `ScoreUnlockUITests.testLockedDetailAndCompletionExposePositionsWithoutScoresOrSharePreviews` all pass. One compile fix in the patch (duplicate `search` variable in Stage2ProductUITests renamed `cuisineSearch`).
- [x] **Score-lock verdict: stale test, no leak.** The only "Score …" text on the locked Dish page is the header's `dish-cook-score` label "Score locked, #1 in Grub Rank" (`DishIdentityHeader` passes a nil score while locked). The test now asserts that header begins with "Score locked" and that no other "Score …" text appears, on both the Dish page and the ranking completion screen. No app, ranking or calibration change.
- [ ] Owner iPhone check, then App Store Connect entries and submission approval.

## Grub Folders hidden; Tickets read on open — December 16, 2026

- [x] Grub Folders hidden in the app (not deleted) via `FeatureFlag.hiddenInApp`; every folder entry point is gated by `dish_collections`, so none appears. Labels keep syncing unchanged.
- [x] Opening Tickets marks all read; Mark All Read removed. Unit `FeatureFlagTests`; UI tests updated.
- [ ] Owner physical acceptance on iPhone.

## Grub Rank views: Dishes | All Cooks | Grub Folders — December 11, 2026

- [x] Unit `DishOrganizationTests` 6/6. UI: CombineDishes, CookingDiscovery (4, one keyboard-focus flake passed on rerun), DishOrganization 3, Profile 6, V1Revision 6, ScoreUnlock 3/4. The UI helper `showAllVersions()` now selects All Cooks; tests that need every cook use it.
- [x] `ScoreUnlockUITests.testLockedDetailAndCompletionExposePositionsWithoutScoresOrSharePreviews` line 84: triaged December 11 as a stale assertion, not a score leak; fixed in the [App Store readiness audit](#app-store-readiness-audit--december-11-2026).
- [ ] Owner physical acceptance on iPhone.

## Baseline UI test triage — December 10, 2026

Current state of the "older test debt" named in the sections below (those claims are superseded). Run on `agent/claude` from `8b2893b`, one Simulator lane (iPhone 17, iOS 27.2).

| Test | Failure seen on `8b2893b` | Verdict | Change |
| --- | --- | --- | --- |
| `ConnectedDishUITests.testKitchenStatisticsOpenGrubRankInTheMatchingView` | line 187: 5 rows > 4 Dishes, "All Dishes lists one row per Dish" | Stale (Grub Rank lists every cook since Nov 28) | Asserts both statistics open the every-cook list: fixture 4 Dishes / 5 cooks, rows == Cooks Ranked. Stale `CookingRankingView` comment fixed |
| `ConnectedDishUITests.testDishPageTabsShareOneHeaderAndSwitchWithoutLosingTheRanking` | line 60: no label ending "overall"; then stats label "2 of your cooks of this Dish" | Stale (rank is "#N in Grub Rank" inside the combined `dish-cook-score`; stats label scoped Dec 10) | Reads `dish-cook-score` and asserts "#1 in Grub Rank"; scoped stats label |
| `Phase2CReviewUITests.testDetailVersionSelectionLongNamesAndLargeTypeForms` | line 11: could not reach "Edit Cook" | Stale (Edit Cook is in the cook's ⋯ menu); no large-type clipping found | `cookAction("detail-edit-cook")`; Cook Again via `detail-new-version` first match (two buttons share it) |
| `PolishUITests.testContainsEditPersistence…` (renamed `…AndCourseFilterWithIndependentClear`) | "Edit Cook" not found; then `cook-contains` outside the Details sheet; then `ranking-filter-avoid` missing | Stale (Edit Cook menu; Contains in Details; Grub Rank filters are Course · Cuisine since Nov 9) | Opens Edit Cook from the menu and the Details sheet; Grub Rank half now covers Course any-of, true ranks (2, 3, 5), empty state and group clear. Avoid matching stays in `CookingDiscoveryTests` |
| `PolishUITests.testParentDishSearchEmptyClearAndHeroAppearances` | line 134: Golden sear has no `hero-placeholder` | Stale (a cook without a photo shows the Dish's representative photo, Nov 16) | Golden sear asserts `hero-photo`; the placeholder is asserted on Sea Bass (no photo anywhere) |
| `ConnectedRecipeSharingUITests` (×3, then ×2 after the first fix) | run 2: line 51, Share Recipe switch stayed off; later runs: line 85, the Add Recipe to Post switch stayed off (2 of 2) | Flaky (synthesized switch tap swallowed; the second test used a fixed-offset coordinate tap) | Shared `turnSwitchOn()` helper taps the switch element and retries the gesture up to 3 times while it is still off; value assertions kept. Both tests pass |

**Owner steer — Dish | Recipe slider position:** the slider now sits directly under the photo and pins under the navigation bar when the page scrolls (sticky section header, opaque background; same identifiers, same photo on both tabs, no reload). New `testDishSliderSitsUnderThePhotoAndPinsUnderTheNavigationBar` (light default text and dark large text, screenshots reviewed).

**Real bug fixed (presentation only):** the Dish page header showed the Dish's best-cook position ("#1 in Grub Rank" on Golden sear, which is #2 in Grub Rank). `DishIdentityHeader` now shows the shown cook's own global rank, matching its Grub Rank row and All Cooks "#N"; new `testDishHeaderShowsTheShownCooksOwnGrubRank`. Ranking evidence and order untouched.

- [x] Final, on the slider build: all of the above plus the two new tests pass; every suite that uses the slider passes (ConnectedDish 7, ConnectedRecipeSharing 2, UnifiedDishDetail 2, FinalConsolidation 4, DishOrganization 3, OneDishIdentity 1, StageFAddRecipe 5, Polish 3, Phase2CReview large type); unit `DishStatsTests` 3/3. Stage5Polish 7/9: the two failures below fail identically on the untouched `8b2893b` build.
- [ ] Still open, not triaged this cycle: unit `RankingsPresentationTests`, `SharingPresentationTests`, `Stage2OwnerCorrectionTests` (3 known failures); UI `SocialUXUITests.testDefaultOnOverrideOff…`, `Stage2ProductUITests.testCookEntryDishTextMetadata…`, and `ReviewEnvironmentUITests` (calls the removed Grub Rank Avoid chip; not run this cycle, expected to fail); `Stage5PolishUITests.testDishToolbarEditAndRerankUseNativeActionsMenu` (expects Share in the toolbar; it moved into the page December 9) and `…testNewRecipeDefaultAndThePassShowsNoRecipeOnlyActivity` (no "Done" on the Food Bible add sheet) — both stale, confirmed failing on `8b2893b`.

## Final pre-release UI consolidation — December 10, 2026

- [x] Dish | Recipe only: Cooks folded into the Dish tab (shown cook, stats, Cook Again, All Cooks with their own rank and score, Separate Cooks, Variations). Ranking untouched.
- [x] Repeat cook / Recipe revision / Variation kept distinct; a cook's revision shown only where recorded ("Recipe rev. N"; Recipe History "You cooked this revision"). Nothing inferred for older cooks.
- [x] Recipe page statistics, *From this Recipe*: your cooks recorded as made from it, their average score, owner's Sous Remakes. Never the Dish's numbers, never a Recipe score; hidden when unknown.
- [x] Statistics never clip (`SGStatLine`: full labels → short labels → two columns → one per line); checked at large text and in dark mode.
- [x] The Pass post page: **Make My Version | View Recipe** side by side (feed chips), no explanatory paragraphs; existing remake flow and credit unchanged.
- [x] Migration `20261210032035_recipe_cooks_index` (new read-only `api.recipe_cooks`, your own rows only; deployed under the standing workflow; hash verified, counts unchanged, anon denied, health and advisor ok). Backend: Sous Remakes flow (34), schema (101), hosted-order rehearsal pass.
- [x] Tests: new `FinalConsolidationUITests` (4) and `RecipeScopedStatsTests` (2) pass; affected suites rerun (results in the owner report).
- [ ] Owner physical acceptance on iPhone; TestFlight upload needs owner approval.

## Unified Recipe, Dish, Cook & The Pass design — December 9, 2026

- [x] Dish page: **Dish · Cooks · Recipe** slider pinned under the navigation bar on every route; *View Recipe* (`dish-view-recipe`) and *Dish details* (`recipe-open-dish`) buttons removed. Shared `FoodIdentityBlock` header (score and #N in Grub Rank on the right); one meta line; unboxed stats line **Your Cooks · Sous Remakes · Avg. Score**; Cook Again + Share; allergens last as a plain *Contains:* line (also in the Recipe reader, no safety disclosure). All Cooks, Separate Cooks and Variations on the Cooks tab; Recipe History linked from the Recipe footer.
- [x] The Pass post page uses the same identity block and shows the post's Sous Remakes count (community aggregate, above zero only). Feed cards keep creator, Dish, shared score, View Recipe and Make My Version and never request counts; counts are cached in memory for one minute.
- [x] Attribution audit, every entry point (Make My Version with/without a Recipe, Rank My Version from an own/shared/saved Recipe, a private copy, Cook Again of a remake, a plain cook, blocks, deletions, retries): all go through `recipes begin` or `social_cooking recreate` and are counted once by `sous_remakes`; backend flow test extended (29 assertions). Production read-only check: no stuck reservations or origins.
- [x] Migration `20261209195639_sous_remakes_post_count` (read-only `post` action; deployed December 9 under the standing workflow, hash verified, counts unchanged, health and advisor ok). Local schema (101), Sous Remakes flow and hosted-order rehearsal pass.
- [x] Tests: focused UI run over the Dish page, Recipe and Pass suites (ConnectedDish, UnifiedDishDetail, DishOrganization, OneDishIdentity, Stage5Polish, StageFAddRecipe, ConnectedRecipeSharing, PublicDescription) passes; UI tests now use the slider (`openDishTab`). Five failures were older test debt (triaged and fixed December 10 — see Baseline UI test triage) and failed identically on the unchanged `04a299b` baseline: `ConnectedDish…TabsShareOneHeader…` ("overall" label), `…KitchenStatistics…`, `Phase2CReview…LongNamesAndLargeTypeForms` and two `PolishUITests` cases (they look for a visible "Edit Cook" button / hero placeholder). Unit: `DishStatsTests`, `RecipeScalingTests`, `RecipeEngineAcceptanceTests` pass. Backend: schema (101), Sous Remakes flow (29), Sous Remakes, hosted-order rehearsal pass. Light and dark screenshots reviewed (Dish, Cooks, Recipe tabs; locked score).
- [ ] Owner physical acceptance on iPhone; TestFlight upload needs owner approval.

## Recipe, Dish & Cook UX overhaul — December 9, 2026 (physical iPhone feedback)

**Missing score root cause:** stale environment, not data or ranking. The score-unlock gate (`scoreUnlockState`) was injected only by the Grub Rank tab, so a Dish page opened from its Recipe in Food Bible (or from My Kitchen) read the default `.locked` and showed a lock instead of the cook's score. It is now provided once at the app root (`ScoreUnlockEnvironment`), so every tab and sheet reads the same gate.

- [x] Compact Recipe reader: Prep · Cook · Total on one row, Yield once with − / + beside it, no servings card, Reset only after an adjustment, actions after the facts, section titles with counts; universal scaling, offline use and Recipe History unchanged. Pan sizes ("9 × 9-inch tray") scale as batches, never servings ([FOOD_ARCHITECTURE §5.1](FOOD_ARCHITECTURE.md#51-serving-adjustment-and-pasted-list-formatting)).
- [x] Dish page: no "From your Grub Rank" eyebrow or duplicate cook counts; one stats row Your Cooks · Sous Remakes · Average Score (`DishStats`: same eligible entries as Grub Rank; average of your own displayed cook scores, "—" when locked or unscored, never zero, never stored). Ranking engine, calibration and data untouched.
- [x] Variations: layers icon, own section after the Dish's cooks, one line distinguishing Cook Again / a Variation (different Dish) / Recipe History. No Dish, relationship or ranking change.
- [x] Tests: `DishStatsTests` (3, new), `RecipeScalingTests` (11, pan sizes added); full unit suite 536/539 (the same 3 older failures listed below). UI: new `testDishOpenedFromItsRecipeShowsTheSameScoreAsGrubRank` passes; UnifiedDishDetail, DishOrganization (Separate Cooks passed on rerun after one flaky run), Stage4Recipe and FoodBibleV2 serving tests pass. `ConnectedDishUITests.testDishPageTabsShare…` (looks for an "overall" rank label) and `testKitchenStatisticsOpenGrubRank…` (expects one row per Dish) failed identically on the unchanged baseline: older test debt (fixed December 10 — see Baseline UI test triage).
- [x] Light and dark screenshots reviewed (Dish page from Food Bible with score and stats; scaled Recipe reader).
- [ ] Owner physical acceptance on iPhone; TestFlight upload needs owner approval.

## Universal Recipe scaling and paste cleanup — December 8, 2026 (TestFlight feedback)

- [x] **Every Recipe scales** (reader, shared Recipe, Recipe History, Cook snapshots): root cause was a strict yield match ("Serves 4" only) plus free-text lines scaling only with a recognized unit. Shared `RecipeYield` / `RecipeScaling` / `RecipeServingSelector`; missing yields start from 4, labelled and changeable, never saved; rounded amounts marked "≈"; ambiguous amounts, steps, times and temperatures unchanged; no AI call, offline, view-only ([FOOD_ARCHITECTURE §5.1](FOOD_ARCHITECTURE.md#51-serving-adjustment-and-pasted-list-formatting)).
- [x] **Pasted bullets removed** by one `RecipeTextNormalizer` on every entry path, on explicit Save and in the reader (older Recipes display clean; stored text changes only on the owner's Save). Fixed in passing: an AI-drafted "- 2 tbsp …" line was rejected as a negative quantity and failed the whole Paste Recipe draft.
- [x] Tests: `RecipeScalingTests` (10), `RecipeTextNormalizerTests` (5) and the existing Recipe parser/units/editor/AI/Social suites (64 total) pass; UI `testRecipeWithoutYieldScalesFromAStartingPointAndPastedBulletsAreClean` (new), `testRecipePhotoSaveRemoveAndServingProjection`, `testUnitsServingsAndCompactActionsLeaveCanonicalRecipeIntact` (extended with Reset) pass.
- [x] Regression: full unit suite 532/535, plus Stage4Recipe, FoodBible, FoodBibleV2 and ConnectedRecipeSharing UI suites. The 3 unit failures (`RankingsPresentationTests.normalTopThreeOmitsMilestoneClaim…`, `SharingPresentationTests.nativeCompletionDelivers…`, `Stage2OwnerCorrectionTests.hiddenLegacyMetadataSurvives…`) fail identically without this change; they are older failures outside Recipes, still open.
- [x] Permanent migration workflow recorded in AGENTS.md and supabase/README.md (no migration in this cycle).
- [ ] Owner physical acceptance on iPhone; TestFlight upload needs owner approval.

## 1.0 (10) features and UX pass — November 28, 2026

**Missing repeat Cook root cause:** presentation filter, not sync/eligibility/data. Grub Rank was hard-coded to one row per Dish (its best-ranked cook, owner decision November 18), so a repeat Cook ranked below an earlier Cook of the same Dish was hidden. Now every ranked Cook has its own row and global rank; Dish Variation pages stay one row per Dish.

- [x] Grub Rank lists every Cook; rows and the #1 hero show "Cooked N times"; the Cook page lists "Other Cooks of This Dish" (others only) with Cook Again.
- [x] View Recipe on The Pass: automatic "Share with Sous Chefs" posts never attached a Recipe (only the manual composer did; 1 of 22 live posts had one). They now attach the cook's/Dish's own Recipe only when it is already shared with Sous Chefs (no privacy change); the chip reads "View Recipe". Older posts: author can add it from the post ⋯ › Recipe Sharing.
- [x] Persistent sharing: a labelled Share button on every Cook page (same renderer/share sheet: image + caption, Save Image); the duplicate toolbar icon was removed.
- [x] UX: "Total Makes" → "Cooks Ranked"; "1 Hands" → "1 Hand"; principle "Simple on the surface, powerful underneath" recorded in UI_ARCHITECTURE §1.
- [x] Make My Version on others' posts (feed and post detail), reusing the existing recreate flow and provenance; credit "Inspired by @username" (tappable to their profile) on the Cook page and posts; Recipe-based cooks read "Made from [name]’s Recipe".
- [x] Sous Remakes: `api.sous_remakes` (migration `20261129191910_sous_remakes`, **deployed November 29, 2026**) counts other people's saved, non-deleted cooks linked to your post, Recipe or a private copy of it, including Cook Again of a remake; one cook counts once; own/blocked/inactive excluded; unique-people figure returned but not shown. Shown as "28 Sous Remakes" in My Kitchen, on the Cook page (Dish) and your Recipes, only when above zero; no live remakes yet (production count 0).
- [x] Deploy `20261129191910_sous_remakes` (owner-approved November 29, 2026; see supabase/README.md).
- [ ] Build 1.0 (10) owner physical review, then TestFlight approval.
- Deferred (post-launch): one Make My Version origin per person per post (repeat cooks count via the remaker's Dish instead); first-launch splash duration.

### Owner device acceptance feedback — November 29, 2026 (1.0 (10))

Owner: Grub Rank repeat Cooks **passed** on iPhone. Three follow-ups fixed:

- [x] **View Recipe on The Pass.** Root cause: most Recipes were written after their Cook was posted (production, read-only: 22 live posts, 3 with a Recipe; 5 more belong to a Cook whose Dish has a Recipe already shared with Sous Chefs), and attaching only ran at publish. Now `PostRecipeRecovery` runs on the author's own device when The Pass or My Kitchen loads: for the author's own active posts without a Recipe it attaches the Cook's/Dish's Recipe through the existing `recipes share_post` call, only when that Recipe is already shared with Sous Chefs. Private Recipes are never attached and no visibility changes; a Recipe the author removed is never re-attached on that device; at most 5 lookups per load, each post re-checked after 6 hours or right after a Recipe is saved. No migration. The labelled "View Recipe" and "Make My Version" chips moved to their own row under Hands and Comments and are drawn as icon + text (a SwiftUI `Label` was collapsing to its icon). Other authors' older posts gain their Recipe when that author opens this build. Edge: a Recipe removed on one device could be re-attached by another device that never saw the removal.
- [x] **Make My Version screen** rebuilt in the post page's language: hero photo, Make My Version eyebrow, Dish title and Cook line, "Inspired by @username" with avatar, the shared View Recipe row, three short steps and one prominent Make My Version button (View My Version once saved). Same `social_cooking recreate` claim, provenance and independent ranking; Cooked Together invitations unchanged.
- [x] **Sous Remakes.** The counter never loaded anywhere: its `.task` was on an empty `Group`. Fixed; My Kitchen shows a third statistic tile ("28 Sous Remakes") beside Dishes Ranked and Cooks Ranked, the Cook page and owned Recipes show an accent line ("3 Sous Remakes"); hidden at zero. The isolated test kitchen ("StayGrubby Love It Test") returns fixture counts and now also seeds Avery's post with a shared Recipe and an own Red Lentil Soup post that gains View Recipe automatically (the private cake Recipe stays private). No production activity created.

### The Pass post redesign and Sous Remakes verification — November 29, 2026 (1.0 (10))

- [x] **Post redesign** (feed card and Dish Details; UI_ARCHITECTURE "The Pass"): food first (creator → photo → Dish name and score → Cook line → caption), tappable *Inspired by @handle* credit on the creator line of both, View Recipe / Make My Version as one equal-width labelled pair above Hands and Comments, and a post page with a *cook this* group (View Recipe, Recipe as posted, Make My Version), your own post's Dish Sous Remakes and a slimmer facts panel. Same APIs, routes, privacy, identifiers and accessibility labels; no new requests except the owner's own Sous Remakes read on their own post page.
- [x] **Sous Remakes verified through the real call sequence** (`Backend/tests/sous-remakes-flow.test.mjs`, 17 checks: post → `social_cooking recreate` → own cook synced → `recipes complete` + `social_cooking complete`, as `SharedCookingCoordinator` does): nothing counts until the remake is saved; saving raises the creator, the source Dish and (when the post carried a shared Recipe) the source Recipe by one; one cook linked to both Dish and Recipe counts once; completion retries never double-count; Cook Again of a remake counts again; the remake keeps credit to the creator (`social_cooking own`, opened from the tappable *Inspired by*); a remaker reads no one else's counts; blocks either way withdraw and unblocking restores; deleted cooks stop counting.
- [x] **Fixed and deployed November 30:** a Recipe attached to a post *after* someone remade it (⋯ › Recipe Sharing or automatic post Recipes) was credited with that earlier remake. `20261130131959_sous_remakes_recipe_attribution` credits a remake to a Recipe only through the Recipe cook it actually reserved. Read-only function replacement; creator and Dish counts unchanged; production currently has no affected remakes (owner total 0).
- [x] Deployed `20261130131959_sous_remakes_recipe_attribution` (owner-approved November 30; 71 hosted migrations; stored SQL SHA-256 equals the file; no counts changed).
- Known limits (unchanged, documented): deleting the source post keeps the remake in the creator's total but no longer in that Dish's count (the origin loses its post link); moving a remake's cooks into another Dish would count that Dish's cooks.

### Final UX audit — November 29, 2026 (1.0 (10))

Reviewed Food Bible, Add Recipe, Recipe reader, Settings and its sub-pages, Profile, Sharing Preferences, Sous Chefs, a Sous Chef's Kitchen, the Post to The Pass composer, My Kitchen, The Pass and the Cook page.

- [x] Unnamed repeat cooks read **Cook N** (was "Version N"), including older posts and the server's post snapshot (display-only mapping of an exact "Version N"; no data rewritten, no migration).
- [x] My Kitchen: the Signature Dishes share is labelled "Share", distinct from the header's Share My Kitchen icon.
- [x] Cook page: the Recipe tab appears only when the Dish has a Recipe; otherwise one Add Recipe row (no empty tab, no second Add action). With a Recipe, the View Recipe preview row (time, yield, ingredients) stays as the in-page entry to the tab.
- [x] Locked Share on the Cook page says why: "Share unlocks at 10 cooks ranked".
- [x] Grub Rank rows 2–3 read "Signature Dish" (each one is), matching the #1 hero.
- [x] Settings: the published Community Guidelines link is always shown (it was hidden behind the off `legal_terms` flag); Social and Privacy & Safety merged into one "Sharing & Privacy" section.
- [x] Add Recipe chooser: "Cancel" instead of "Done" until a Recipe is saved.
- [x] The Pass: View Recipe and Make My Version chips stay on one line (superseded the same day by the post redesign's equal-width pair).
- [x] Post to The Pass and Sharing Preferences copy shortened; the repeated section title and the share-sheet footnote were removed.
- Deferred, documented: Tickets is reachable from both The Pass and My Kitchen headers (intentional quick access; revisit with usage); Sharing Preferences keeps its explicit Save; Settings shows the project build number (currently 4), which the TestFlight archive sets; the server-side "Version N" post snapshot text (display already reads "Cook N"; a server change is optional post-launch).

## Pre-launch UX refinements — November 24, 2026 (friend test)

- [x] **Cook date:** new cooks already default to today and save without touching the date; the label no longer says "(required)" ("Date cooked"; fallback button "Add date cooked"). No data or validation change.
- [x] **Comments:** the commenter's name is its own semibold line above the comment text in the Comments sheet (the only comment surface); time, Delete, Report, profile tap and accessibility unchanged.
- [x] Focused tests pass: PassRedesign comments sheet (new name-above-text assertion), Stage 2 new-cook form (no "required" date label), SocialInteraction comment create/delete, Stage 3 comments keyboard, V1FinalUX unit suite. Three UI tests needed one rerun for a Simulator keyboard-focus failure.
- [x] **Love It (fourth reaction), full implementation (owner chose it November 24).** Display order Loved it / Liked it / It was fine / Didn't like it. Placement prior 0.05 (higher starting comparison); comparisons decide the final order. Score band `7 + 3·σ(s/1.6 + 0.4)` (7.0–10.0; −4/−2/0/2/4 → 7.3/7.9/8.8/9.5/9.8, Liked 7.2/7.5/8.2/9.1/9.7); existing bands and every existing score unchanged. Compatibility: Love It lives in `initialSemanticReaction` / `semanticReaction` (+ `scoreCalibrationVersion` 2); the original fields and reaction history carry Liked it, so builds ≤ 1.0 (9) and the current server show the Liked band instead of failing or using the legacy mapping, and an older build's later re-rank wins over a stale Love It.
- [x] Tests: new `LoveItReactionTests` (order, band, placement, Love It below Liked by comparisons, re-rank to/from all four, older-build read and re-rank, historical scores, sync restore on another device, Grub Rank / share card score) plus ScoreCalibration, re-ranking, engine, integrity, simulation, analysis and structured-sync suites pass; backend: full suite (27 files) and `score-calibration.test.mjs` with Love It vectors, precedence cases and a The Pass snapshot. Simulator (isolated persona store): four reactions shown; Love It + all comparisons won → new #1 at 9.6; existing persona scores unchanged. Pre-existing, unrelated failures: `SharingPresentationTests.nativeCompletion…`/`RankingsPresentationTests.normalTopThree…` (share-sheet item count) and `CookingUITests` row lookup (also fails on the baseline).
- [x] **Owner device test environment (November 24):** shared Debug scheme `StayGrubby Love It Test` runs the isolated persona kitchen (`--ui-test-store 4C0E1B2A-7D11-4F6E-9A3B-1A2B3C4D5E6F --development-persona`). That path never creates an Auth session or backend client (`DevelopmentLibraryAccess`), so ranking writes stay on the device and never reach production; it is compiled out of Release. No hosted development project exists (branching needs a paid plan; a second project needs Apple sign-in secrets), so the migration is verified in the local PostgreSQL harness only. Debug build installed on the owner's iPhone 15 via `devicectl`. **Owner physical acceptance passed (reported November 28, 2026):** four reactions, This or That comparisons, re-ranking and score persistence in the isolated kitchen. Codex preflight ([LOVE_IT_PRODUCTION_PREFLIGHT.md](LOVE_IT_PRODUCTION_PREFLIGHT.md)): GO for the function-only migration after approval; remaining approvals are the migration deployment, then TestFlight 1.0 (10).
- [x] **Migration `20261128213512_love_it_reaction`** — **Deployed November 28, 2026** (owner-approved "Approve migration"): connector applied `20261128213512_love_it_reaction` (local `20261124230000`, renamed byte-identically; stored SQL SHA-256 `83239433…cf21` equals the reviewed file). Fresh pre-deploy baseline (owner activity since the preflight): 68 migrations, 14 accounts, 73 Dishes, 78 cooks/ranked items, 408 comparisons, 40 posts, 133 Storage objects, 0 Love It markers. After: 69 migrations; all counts, ranked-item (diagnostics + strength) and post (score text) fingerprints and the fingerprint of every existing item's computed score identical; helper ACL `{postgres=X/postgres}`, security invoker, immutable. Read-only vectors: Love It 8.7961 vs Liked 8.2039 at strength 0; older-build re-rank (version 1) wins (3.4). Health ok (writable, 34 MB, no retry codes, no busy backends, no bloat); security advisor unchanged. Recovery source: the predecessor body from `20261022220341_semantic_score_presentation.sql` (single-function forward migration only). Remaining: TestFlight/App Store 1.0 (10) needs separate approval.
- [ ] These changes need a new build **1.0 (10)** (1.0 (9) predates them); archive/upload needs owner approval.

## Legal scope — November 24, 2026 (owner decision: bare minimum)

Required for submission: the existing Privacy Policy (accuracy corrections only), Apple's standard EULA, the built Guideline 1.2 safeguards (Report, Block, text screening, staff Moderation, published contact) and a short Community Guidelines page. 18+ comes from the age rating plus one sentence in the Privacy Policy and the Guidelines. Removed from launch scope: custom Terms of Use, arbitration, liability cap, governing law/venue, legal-notice address, custom EULA and `legal_terms` activation (flag off; app links dormant and unchanged). [Detail](APP_STORE_SUBMISSION.md#0-legal-scope-for-launch-owner-decision-november-24-2026)

- [x] Custom Terms draft removed (`Legal/TermsOfUse.md`, kept in history); Community Guidelines shortened to about 200 words with no placeholders; superseded branch `claude/legal-pages-activation` deleted.
- [x] Privacy Policy corrections and the `/community-guidelines` page prepared on branch `claude/legal-minimum` (website tests pass).
- [x] **Published November 24** (owner-approved; `main` `889d131`, Cloudflare Workers Builds): `/privacy` serves the November 24 policy (18-and-older statement present), `/community-guidelines` returns 200 and is in the site footer, `/terms` stays 404. Both pages match a fresh build byte-for-byte; the live-link gate passes (32 hosted GET/HEAD checks).

## Final integration — November 23, 2026 (on `main` `28028df`; backend deployed)

Local branch `integration/v1-final` in the Claude worktree: accepted `main` `9ee1359` plus, by cherry-pick (no branch merges, no duplicated marketing commits), Codex's security checkpoint through `07f2a9c`, the Build 7/8 release notes, the approved privacy-manifest and inactive Terms/Guidelines integration with App Store drafts, the staff moderation interface (`005a178`) and one integration fix for migration-order tests.

- [x] Migration chain: main's 65 hosted-aligned files plus exactly three new files (`20261123225308_staff_reported_photo_operation`, `20261123225337_moderation_staff_roles`, `20261123225402_staff_status`), byte-identical to Codex's; all 17 checked hashes match; reference schema equals the chain.
- [x] Backend: the full in-memory PGlite suite (27 files) passes. The Dish/Recipe integrity test failed on `main` too since the November 21 hosted renaming; it now replays the hosted span. The hosted-order rehearsal expects the 3 new migrations by name.
- [x] App: Debug build; 499/502 unit tests in the full run, and the 3 failures (Rankings presentation, share-sheet save, Stage 2 legacy metadata; untouched code) pass when rerun alone. UI: all three ModerationUITests (hidden for non-staff and with the flag off; queue, pagination, Dismiss, Hide, deleted content, concurrent handling), the legal-terms flag test and the new/existing-account tests pass.
- [x] Release: iPhone Release build compiles; no review fixtures, `--feature-flag`, preview or developer tools in the binary; privacy manifest valid; preview-exclusion and secret scans pass.
- [x] Production read-only baseline (before any deployment): 65 migrations, no role column, no `staff_status`, 0 reviewer memberships, flags `dish_collections` and `recipe_recovery` only, `@grubwithguy` one active account. Counts: 13 accounts, 68 Dishes, 72 Cooks, 72 ranked items, 13 rankings, 9 Recipes, 26 Recipe revisions, 6 Recipe photos, 35 posts, 0 reports, 0 moderation actions, 119 Storage objects. Health: 33 MB database, 112 MB WAL, no retry codes, no busy backends, no bloat. Compare after every deployment step.
- [x] Pushed to `origin/main` (`28028df`) and the three staff-security migrations deployed November 23 (owner-authorized); counts, grants and health unchanged ([record](supabase/README.md)).
- [x] `staff_moderation` enabled November 24 for staff only (see Launch activation); `legal_terms` stays off for launch (November 24 legal scope). Deployment, enrollment, merge, push and the App Store build each need explicit owner approval.

## Launch activation preparation — November 23, 2026

- [x] `@grubwithguy` resolved read-only to one active permanent account (unique username, one sign-in link, no staff yet); Codex's enrollment script prepared with the pinned ID, not run.
- [x] Terms of Use and Community Guidelines drafted in `Legal/`; unpublished preview renderer. *Superseded November 24: Terms removed from launch scope; see Legal scope above.*
- [x] **1.0 (9)** archived as Release (build number at archive time; checked-in value unchanged), release checks pass, local App Store Connect export signed by Apple Distribution. **Not uploaded.**
- [x] App Store Connect checklist and activation order: [APP_STORE_SUBMISSION.md §6–§8](APP_STORE_SUBMISSION.md).
- [x] **AI and age — final (owner, November 23):** Gemini unchanged (unpaid), all App Store regions, minimum age 18 (Privacy Policy and Community Guidelines since November 24); 18+ age rating; Other Purposes privacy label. Submission build stays 1.0 (9). Residual, owner-accepted: Google allows only Paid Services for apps offered to EEA/UK/Swiss users. [Record](APP_STORE_SUBMISSION.md#3c-global-availability-review-november-23-2026-research-only-not-legal-advice)
- [x] `@grubwithguy` enrolled as the sole admin (November 23, owner-approved; one admin, one audit row, counts unchanged). `staff_moderation` stays off until the owner tests the new build.
- [x] **1.0 (9) uploaded** to App Store Connect (November 23, owner-approved); not submitted for review or released.
- [x] Draft 6.9" screenshots and a Report/Block recording captured from the synthetic persona kitchen (local `AppStoreDrafts/`, git-ignored). Final screenshots need owner food photos.
- [x] `staff_moderation` — **Enabled November 24** (owner-approved after installing 1.0 (9)): guarded `enable_staff_interface.sql` run with the owner ID pinned; checks passed (sole active admin `@grubwithguy`, `api.staff_status` present). Flag reader rule evaluated per active account: 1 account (owner) receives `staff_moderation`, the other 13 receive only `dish_collections` and `recipe_recovery`. Migrations (68), reviewers (1), role audit (1), all content counts and account/post fingerprints identical before and after; health ok (not read-only, 33 MB, no retry codes, no busy backends, no bloat); security advisor unchanged. Rollback: set only this flag's `enabled` to false. Owner physical check of Settings › Staff › Moderation on 1.0 (9) pending.
- [ ] Owner approvals: App Store submission. (Privacy correction + Community Guidelines published November 24; `staff_moderation` enabled November 24.)

## Builds 7 and 8 — November 22, 2026

- [x] Build 6 physical review: every checklist item passed except three, which are fixed on `agent/claude`: Unlink from Dish, Recently Deleted/Restore, and the launch flash. Focused unit and UI tests pass. Airplane Mode is excluded from this round.
- [x] The first-time onboarding journey is implemented, with automated tests for new, returning and interrupted accounts.
- [x] **Preview First-Time Experience** is Debug-only and installed from Xcode, never distributed through TestFlight (owner decision, November 22, 2026; replaces the short-lived Internal configuration). Release excludes it, and the focused isolation and exit tests pass.
- [x] **1.0 (7) uploaded to TestFlight, internal testing only** on November 22, 2026, with owner authorization. It was archived as Release from `main` `2dfb241`, with the build number passed at archive time; the checked-in setting is unchanged.
  - `check_release_excludes_preview.sh` passed on the archive: no preview code and no developer tools.
  - Info.plist and entitlements were checked, and the privacy manifest is present.
  - Export used `testFlightInternalTestingOnly`, so it can't go to external testers or App Store review.
  - Since Build 6: no data model, migration or backend changes. Database health is ok (149 MB).
- [x] Owner physical acceptance: complete onboarding, Recipe recovery, launch experience and existing data checks passed. Archive metadata is **1.0 (7)** (owner shorthand “1.0.7”), iOS 17.0 minimum; the archived Release passes the Debug-preview exclusion scan. This audit authorizes no new upload or distribution.
- [x] **1.0 (8) uploaded for external TestFlight** on November 22, 2026 (owner-authorized). It has the same app code as accepted build 7: `main` `c6fb1c3` differs from `2dfb241` only in website and doc files. It used the Release configuration and standard App Store Connect distribution, and the archive passed `check_release_excludes_preview.sh` (no preview code, no developer tools).
- [ ] Beta App Review submission for the existing external group: the owner chose to submit it personally (November 22); outcome not recorded here. No further TestFlight release is required (owner, November 23). Never submit for public App Store release without a separate decision.

## Debug-only first-run preview

Settings › **Developer Tools — Debug Only** › *Preview First-Time Experience* exists only in Debug builds installed directly from Xcode. It is compiled out of Release, and TestFlight and App Store builds are always Release, so it can't be distributed by mistake. The AGENTS.md rule is unchanged: developer and test controls never compile into Release. There is no Internal configuration or scheme.

- **Check:** `sh DevelopmentTools/check_release_excludes_preview.sh` verifies that Release doesn't compile `DEBUG` and that the StayGrubby scheme archives Release. It then builds Release and confirms the preview is absent. Pass an `.xcarchive`, `.app` or `.ipa` to scan a specific build.
- **Owner use:** connect the iPhone and run the **StayGrubby** scheme in Xcode (Product → Run, which builds Debug). Reinstall from TestFlight afterwards to return to the normal build.

## Current public-launch decision — November 22, 2026

**Not yet cleared for public submission. No confirmed live cross-account exposure or data-loss defect was found.** Owner acceptance of Build 7 and live Website V2 is preserved. [Current security evidence and exact remaining actions](PUBLIC_LAUNCH_SECURITY_REVIEW.md) supersede the older pending-deployment/build statements below.

- [x] Read-only production parity: all **65** migration versions and ordered statements match; 40 critical function/grant definitions and 31 application/Storage policies match the isolated current schema. No pending migration or deployment is required by this audit.
- [x] Four photo buckets remain private. RLS/grants and focused disposable tests cover owner/shared/blocked/moderated access and erasure peer isolation. Missing/foreign-signature Edge requests are rejected; both hosted functions retain JWT verification and match checked-in source.
- [x] Disposable signed Auth/Gateway/Storage/erasure rehearsal: **34 actual HTTP/SQL checks pass** using CLI 2.120.0 native runtime and synthetic accounts; original private peer bytes survive erasure. No Gemini or Apple revocation. This verifies the local candidate, not a live signed production-user probe.
- [x] **Deployed November 23** with staff roles and staff status (owner-authorized): `20261123225308_staff_reported_photo_operation.sql`: actual Storage uses `storage.object.get_authenticated`; the deployed staff predicate directly compares the unprefixed name. The correction reuses the existing normalized allowlist helper and passes 22 focused assertions plus the real local byte path. No grants, records or policies change.
- [ ] Prepare the minimal admin/moderator distinction and audited role controls, then enroll **only the owner’s existing account** with separate approval and exercise the authenticated staff workflow. No backup/new account is required. Production has **zero** reviewer memberships; API contracts exist, but no staff-facing operations client was found. Agree response/escalation coverage and App Review 1.2 filtering disposition. No mandatory image approval or paid classifier.
  - **November 23 integration candidate:** roles/audit (`20261123225337`), `api.staff_status` (`20261123225402`) and the Settings → Moderation client are on `main` (`28028df`); the three migrations were deployed November 23. Not yet enrolled; `staff_moderation` off.
- [x] Privacy correction and Community Guidelines (with its food-safety note) published November 24 (`889d131`). Custom Terms are out of launch scope (November 24); `/terms` stays unpublished. Privacy/Support render correctly; hosted Privacy HTML matches the current build output.
- [ ] Complete owner App Store privacy/age-rating answers and a working Apple-only reviewer-access procedure. The privacy manifest is not a substitute for App Store privacy disclosures.
- [ ] Prove an external capacity alert reaches a named operator; document a practical backup/recovery procedure. Cron is active, but delivery is log-only and the Free project has no managed backups.
- [x] Dashboard disk headroom: **0.31 GB / 2 GB (16%)**; current monitor has no alerts. No upgrade, throttling activation or sync rewrite is justified. Keep structured-sync throttling off while Build 5 is supported.


## Historical Build 6 internal candidate — November 15, 2026

- [x] Combined `f7b0c19` with the previously deployed backend safeguards and the Build 5 target configuration. Generic iPhone Release compile succeeded with Xcode 27.2. Signing was disabled for the compile.
- [x] Hosted read-only check confirmed both safeguards, a fresh healthy capacity sample, authenticated-only sync RPCs, private owner photo metadata operations and no structured sync throttle. The database health SQL returned six OK verdicts. Prior backend and migration verification remains the same.
- [ ] Complete the physical smoke gate on a signed Build 6 candidate. Include a first-time Apple setup, existing-account in-place update with any pending local work preserved, a new private photo with restore/second-device read, and the ranking → immediate share → The Pass path. Confirm the Dashboard's full disk distribution in addition to PostgreSQL-visible health.
- [ ] Confirm the next available App Store Connect build number at release time. Obtain separate approval for signing/archive and internal TestFlight upload/group assignment. The branch retains the checked-in build settings.

Keep the write throttle off while Build 5 remains supported. Future changes require minimum-build enforcement and verification of the real cooldown response on supported client transports. The two signed Edge Function probes waived for Build 5 remain unverified; any Build 6 waiver requires an explicit decision.

## Hard V1 blockers / required gate evidence

- [x] Implement and locally verify Recipe reports, a staff-authorized review queue and audited hide/dismiss. The populated local upgrade rehearsal preserved accounts, cooking/ranking evidence, Recipes, prior reports and the synthetic Storage catalog, and verified report access, peer isolation and erasure. Existing post, comment and profile reports and server blocks remain in use. [Moderation runbook and API contracts](PUBLIC_MVP_MODERATION.md).
- [x] Integrate the optional social `dishKey` and exact-Dish paging into iOS, preserving renamed Dish identity, locked scores, first-page cache bounds and legacy-card behavior. Focused native and affected Dish Details UI checks passed. Hosted migration/acceptance remains a separate gate.
- [ ] **Staff moderation interface (Settings → Moderation):** client and `api.staff_status` on `main` and in 1.0 (9); backend deployed; owner enrolled; flag `staff_moderation` **enabled November 24, staff only**; automated acceptance passed, owner physical acceptance pending. Before enabling: deploy the three security migrations, enroll the pinned `@grubwithguy` account, ship a build with the interface, then enable the flag. [Interface and activation order](PUBLIC_MVP_MODERATION.md#in-app-staff-interface-settings--moderation)
- [x] Ordered moderation, owner-private Recipe, sharing, text-screening and canonical Cook-description chain deployed November 21; all 65 migration entries match on November 22. No redeployment is needed. [Deployment record](PUBLIC_MVP_MODERATION.md#rehearsal-and-deployment). Staffed end-to-end rehearsal remains separately unchecked above.
- [ ] Confirm an actionable capacity alert reaches its assigned operator. The active five-minute Cron currently logs to Supabase Postgres Logs. The read-only external check passed offline. Approve the monitoring login and delivery destination, verify receipt and confirm Dashboard disk headroom. [Delivery and response](supabase/README.md#external-capacity-alert-delivery).
- [ ] Accept text-screening boundaries and rehearse immediate image publishing, report-based staff removal and privacy/cache revocation. Enroll named report reviewers and establish coverage; do not require approval of every image. No image provider, key, classifier or scheduler is required. Record the App Review 1.2 filtering disposition and approve Community Guidelines/contact coverage without claiming that file validation filters objectionable images. Coordinate `PT422` explanations and pending photo states for social clients. Confirm staffed response and a reachable support/contact path. [Filtering acceptance and operating responsibilities](PUBLIC_MVP_MODERATION.md#technical-safeguards). Keep the public release gate open until these are verified.
- [x] Focused read-only SQL/configuration and disposable security review completed November 22; signed HTTP/byte-transport acceptance remains separately open above. No private activity may leak through profiles/counts.
- [x] Deploy the Recipe cook lifecycle and D1 Dish Recipe links migrations with scoped before/after fingerprints. Deployed November 8 (hosted `20261108171024` lifecycle, `20261108171120` Dish Recipe links); all 43 hosted/local migration hashes match; before/after counts and content hashes of dishes, cooks, ranked items, comparisons, Recipes, revisions, legacy Dish links, cook links, used snapshots, posts and sync operations were identical, and the 1 legacy link was copied once (not Main). ([food architecture §3](FOOD_ARCHITECTURE.md#3-one-dish-identity-owner-decision-11)).
- [x] Deploy D2 `20261108210256_food_bible_dish_resolution` (read path only). Deployed November 8: all 44 hosted/local hashes match; counts and content hashes of every cooking, Recipe, link, post and sync table identical; predecessor function body byte-identical; client privileges unchanged.
- [x] Deploy `20261108221250_dish_recipe_identity` (adds `recipes.dish_id`, narrows the Recipe History archive trigger). Deployed November 8: all 45 hosted/local hashes match; every table count and content hash unchanged except the new column; all 5 Recipes took exactly the predicted existing, active Dish; no Recipe History rows added; replaced function bodies byte-identical; client privileges and RLS unchanged.
- [x] Deploy `20261108234407_feature_flags`. Deployed November 8: all 46 hosted/local hashes match; every existing table count and content hash unchanged; the table is empty, RLS-closed with no client grants; only authenticated callers can execute `api.feature_flags`; no new advisor findings beyond the expected RPC-only note.
- [x] Deploy `20261109002508_food_bible_diet_index` (read path only). Deployed November 9: all 47 hosted/local hashes match; every table count and content hash unchanged; replaced function body byte-identical; privileges unchanged.
- [ ] On authorized test identities, confirm exact-revision restore, owner privacy and stale-link retirement on authorized test identities. Review dated reaction retention and disclosure alongside the cooking sync/deletion contract. [Data foundation follow-up](V1_DATA_FOUNDATION_AUDIT.md#november-8-follow-up). This deployment precedes D1 because Dish Recipe links and Main Recipe build on it ([food architecture §2.1](FOOD_ARCHITECTURE.md#21-accepted-provenance-and-integrity-codex-a6de6b8)).
- [ ] Account deletion and associated UGC/media cleanup review using isolated test identities. The [cooking-photo manifest fix](supabase/CLEAN_MIGRATION_PHASE_2A.md#account-erasure-blocker) passed the disposable import, erasure, retry and peer-isolation checks. The hosted source remains read-only on the old function. The target correction was applied before the verified November 13 import. See [Phase 2B live progress](supabase/CLEAN_MIGRATION_PHASE_2A.md#phase-2b-live-progress) for reconciliation and controlled Apple/JWT acceptance gates. Real Apple revocation testing requires a separately authorized disposable account/device.
- [x] Community Guidelines page published November 24 (`889d131`). Custom Terms and `legal_terms` activation are out of launch scope (owner, November 24); the flag-gated Settings links and agreement line stay dormant. If App Review asks for agreement to zero-tolerance terms, publish `/terms` and enable the flag; no new build ([§0](APP_STORE_SUBMISSION.md#0-legal-scope-for-launch-owner-decision-november-24-2026)).
- [x] *Launch scope (owner, November 24):* a short food-safety note in the Community Guidelines (estimates, allergens informational, check labels) plus the app's existing informational allergen wording. Fuller coverage below is post-launch. Appropriate Recipe/allergen/serving/quantity-estimate disclaimers and actionable safety coverage in Terms/disclaimer/safety documents. Cover AI/editor interpretation and missing/estimated amounts, scaling/serving estimates, ingredient-derived Contains/Possible, product-label/substitution/cross-contact limitations and user review. The November 6 UI correction intentionally removes repeated generic estimate paragraphs and collapses draft review; it does not fulfill this legal obligation. Do not put non-privacy limitations solely in the Privacy Policy or repeat them throughout readers.
- [x] Hosted Privacy Policy matches the current generated canonical page byte-for-byte (November 24, effective-date November 24 policy). December 11: owner-approved wording-only refresh to current product vocabulary (effective December 11, no data-practice change), deployed with the website merge; the app bundle copy ships with the next build. December 13: owner-approved public-sharing change (effective December 13; shared posts and Recipes open for any signed-in user by default, Sous Chefs only optional), deployed with the website merge; App Store privacy answers must describe this at submission. For any production website publish, run the [Worker and assets deployment](Website/README.md#source-verification-and-deployment) and require its live-link gate before release. Verify browser fallbacks as well as AASA.
- [ ] Confirm current Privacy Policy, external-AI consent and actual social/cloud/photo/data processing; update App Store privacy disclosures accordingly. Privacy manifest corrected November 22, 2026: disk space E174.1, file timestamp C617.1, no tracking. Proposed labels are in [APP_STORE_SUBMISSION.md](APP_STORE_SUBMISSION.md).
- [x] *Decided by the owner November 23 (Gemini unchanged, 18+, all regions; EEA/UK/CH unpaid tier owner-accepted).* **Gemini API terms (found November 22, 2026):** Paste Recipe uses the unpaid Gemini API. Google's current terms require users to be 18 or older, exclude apps likely to be accessed by under-18s, and allow only paid services for users in the EEA, UK and Switzerland. This needs an owner decision with legal advice ([APP_STORE_SUBMISSION.md §3a](APP_STORE_SUBMISSION.md)).
- [ ] Verify public Support/contact and policy destinations, contact ownership and response process. Stage 5 supplies Settings access, not an operations/compliance certification.
- [ ] Complete age-rating/social-media/UGC considerations using current platform requirements during the gate.
- [ ] Verify Sign in with Apple, account readiness/sign-out, offline ready-account behavior and App Review access strategy. The migration target passed native Apple sign-in, original-account restore, photos, signed target library HTTP access and relaunch on the owner’s iPhone. Separate issuers and signing keys were verified. The local update path preserved pending work in focused tests. Build 1.0 (5) is available to the four internal Alpha Testers. The owner waived the two live signed Edge Function probes for this rollout; both remain unverified. The owner verified the build 5 update in place, original account, library, photos and sync. Wider distribution requires separate approval. [Final staging acceptance](supabase/CLEAN_MIGRATION_PHASE_2A.md#final-staging-acceptance)
- [ ] Disposition existing security advisories, including the leaked-password linter warning against the intended Apple-only Auth configuration. Do not change Auth settings merely to suppress a warning.
- [x] Verify the migrated target excludes `development-test-session`. Hosted probes returned 404 and the checked-in default configuration skips deployment.
- [ ] Verify signed target Edge Function calls to `recipe-import` and `delete-account` on an authorized session. Hosted missing and malformed JWT probes returned 401 for both. Local tests cover handler authorization and refusal before mutation. The earlier internal waiver does not satisfy this public gate.
- [ ] Grub Rank score/order semantic consistency investigation concluded and its owner-approved presentation implemented (no ranking math change without explicit reopening). See [architecture](STAYGRUBBY_ARCHITECTURE.md#ranking--protected).
- [ ] At release, switch `Website/distribution.json` to the verified App Store listing. That one edit turns every CTA into "Download on the App Store", adds the Smart App Banner and removes all beta wording (tested; see the [launch switch](Website/README.md#app-store-launch-switch)). The December 11 website refresh is already live (merge `d0b5060`). Use `sh Website/deploy-production.sh` for production, including from the Cloudflare Git build trigger, and require the live HTML and acquisition-link checks to pass.
- [ ] Production configuration/signing/entitlements/portrait identity, iOS 17+ physical smoke and retirement of incompatible historical TestFlight builds where needed, client-safe configuration, secrets/local-artifact scan and no Release development bypass.
- [ ] One release-candidate regression/crash review proportionate to final changes, including real-device photos/auth/sync/sharing/accessibility where needed; resolve actual blockers without reopening frozen systems.
- [ ] Prepare and owner-approve a release TestFlight candidate; obtain owner approval before archive/build-number changes/upload/distribution.
- [ ] Prepare App Store metadata/screenshots, reviewer instructions and final submission checklist. Obtain explicit owner approval before submission/publication.

## Pre-TestFlight / pre-App Store smoke gate (every candidate)

Added after the [November 11, 2026 P0 incident](supabase/README.md#p0-incident-retry-storm-read-only-database--november-11-2026): automated suites ran on PGlite/mocks and never exercised the hosted PostgREST retry behavior, the read-only database or physical Apple sign-in. **A TestFlight build is not release-ready until all of these pass on a production-like (Release) build against the hosted project:**

1. Backend: `npm test` in `Backend/tests` passes, including the schema guard that no function raises a PostgREST-retried SQLSTATE.
2. Database health: `DevelopmentTools/database_health.sql` shows no STOP verdict, and the dashboard Disk Size Distribution is below 70% (between 70% and 80% only with a written explanation).
3. Fresh install → Sign in with Apple completes to the ready library.
4. Existing-account sign-in restores the same account (same Dishes, cooks, Recipes and history).
5. An existing private photo loads.
6. A new photo backs up and loads after reinstall or on a second device.
7. Ranking completes.
8. Share immediately after ranking succeeds.
9. The The Pass shows the post.
10. A second device restores the account.

Record the build, date, device and result here. A failure message on the gate screen now carries a support code (`SG-NET` connection, `SG-SVC` service, `SG-AUTH` sign-in, `SG-ERR` other) that points to the failing layer.

- [ ] Smoke gate recorded for the next TestFlight candidate.
- [ ] Build 6 candidate includes the November 15 sync-efficiency client. Before enabling any server write throttle, establish a compatible minimum supported build and verify transport cooldown behavior.
- [x] November 11, 2026 incident repaired and accepted: `20261111020303_non_retryable_conflicts` deployed; all 48 hosted/local migrations aligned; all 43 table fingerprints unchanged; retry storm stopped. Owner physical acceptance PASSED on TestFlight Build 4: existing phone (sign-in, photos, sync, ranking, share), fresh install and second-phone restore.
- [x] Current migrated target is below 70%: 0.31 GB / 2 GB on November 22. The old-source disk incident is historical; do not modify the frozen source.
- [ ] Next TestFlight build carries the incident client fixes (PT409 conflicts, classified sign-in errors, share revision retry, stale share-draft retirement, sharp Recipe fallback photos) and passes the smoke gate above.

## Recommended but deferrable

- Additional device/text-size coverage beyond supported representative checks, low-impact copy/pixel refinements, expanded beta feedback and nonessential analytics.
- Broader performance profiling only if observed latency/memory/crash evidence warrants it. The December 16, 2026 speed pass (owner-observed slowness in ranking and comments) is implemented; owner iPhone acceptance pending ([detail](STAYGRUBBY_ARCHITECTURE.md#speed-pass-december-16-2026)). Speed round 2 (saved screens, 300 MB photo cache, Clear Saved Data; January 1, 2027) is implemented for the next release; owner iPhone acceptance pending.
- Larger moderation tooling only when necessary scale/operations evidence exists; roles and entitlements remain separate.

- Recipe Box, Components and Build a Dish (January 1, 2027): server deployed, app implemented for the next release. Before that release: owner iPhone acceptance and one live check of each new AI mode. The Privacy Policy (effective January 1, 2027) already describes what Components and Build a Dish send. [Design](RECIPE_COMPONENTS_PLAN.md)

## Post-V1 — not release blockers

- Crop/reposition/advanced galleries/editing and optional photography improvements; existing upload/ownership/multi-photo/sync/restore remain V1.
- Recipe Unit Conversion improvements (controls hidden), detailed Recipe Social History beyond the near-term Makes and Saves counts, Run It Back redesign and broader Source integrations.
- Want to Cook, Collections / Cooking Series, Stars, Personal Cooking Intelligence (Flavor/Ability Profiles), Discover, rich external link previews and meal planning (dormant).
- Public discovery/feed, optional Contacts, referral/invite analytics, five-tier referral progression/rewards, manual entitlements/tester tooling, broader admin/follower/push/community/creator systems and monetization.
- A referral counts only after an attributed genuinely new successful signup. Core functionality cannot require recruiting friends. Rewards are undecided; no AI daily allowance, billing or paid-provider setup is introduced by this roadmap.

Follow [AGENTS](AGENTS.md) and [Master Roadmap](STAYGRUBBY_MASTER_ROADMAP.md): only product coherence, safety/privacy/platform compliance, integrity and a credible first public release justify moving a feature ahead of V1. Do not start another normal feature stage automatically.

**November 23 final security candidate:** photo normalization, staff roles and staff status are **deployed** (November 23, owner-authorized; see [supabase/README.md](supabase/README.md)); enrollment and the flag remain pending. Owner identity `grubwithguy` has one active read-only match; no enrollment performed. Twenty role assertions, real concurrent demotion and encrypted restore of all Auth/application/Storage-catalog tables plus seven photo files across four buckets pass. Free-email setup and backup destination/key custody remain owner actions. [Exact final activation package](DevelopmentTools/operations/README.md). No merge/push/deployment or Apple auth/demo change authorized.

**Staff interface integration, November 23:** Claude `005a178` is implemented/verified on its branch; Codex now supplies the compatible stable `api.staff_status` own-role projection and staff-only delivery of `staff_moderation`. Three security migrations await authorized integration/deployment; no enrollment/flag activation. [Ordered integration and activation](DevelopmentTools/operations/README.md#staff-status-and-claude-005a178-integration). No native UI or production data changed in the endpoint cycle.

**November 24 Love It preflight:** GO for the function-only migration after approval; 68 hosted predecessors match, all 73 existing scores have zero proposed delta, and 221 focused disposable assertions pass. Older builds deliberately show Liked fallback, not exact Love It scores; uniform mixed-version display is not supported. No deployment performed. [Evidence, caveats and production sequence](LOVE_IT_PRODUCTION_PREFLIGHT.md).
