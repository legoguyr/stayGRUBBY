# StayGrubby

Native iPhone cooking journal with comparison ranking, personal Recipes (Food Bible) and intentionally shared social activity. Official identity: **#stayGRUBBY**.

**January 1, 2027: StayGrubby 1.0 (15) is live on the App Store** (https://apps.apple.com/us/app/staygrubby/id6822883725; free, 18+). The website links to it. Release state: [V1_RELEASE_GATE.md](V1_RELEASE_GATE.md). The checkpoints below are history.

**Earlier product checkpoint (November 7, 2026):** Build 1.0 (4) is uploaded to TestFlight (`c09c18e`). November 8: `agent/claude` integrated into local `main`; D1 Unified Dish Foundation implemented; the lifecycle and Dish Recipe links migrations are deployed. D2 Unified Dish Detail implemented and its Food Bible index migration deployed. One Dish identity (Dish and Recipe as two views of one Dish) implemented and deployed. Stage F complete (creation/linking, Cook Again start, grouped cook editor, Recipe Diet); its migrations are deployed and no feature flag is enabled. November 9: filter simplification, one-Dish-universe combine and import Diet suggestions. Next: C → E → G → V1 Release Gate → Release Candidate → App Store V1.

**November 13–14 infrastructure checkpoint:** [Phase 2B](supabase/CLEAN_MIGRATION_PHASE_2A.md#phase-2b-live-progress) reconciled 1,077 rows and 109 photos. The owner accepted iPhone staging. Target-configured StayGrubby 1.0 (5) is available to the four-member internal **Alpha Testers** group only. The owner waived both live signed Edge Function probes for this rollout. The owner updated their existing iPhone installation in place and verified the original account, library, photos and sync. Build 4 and earlier still use the frozen source. November 15: the migrated target now runs the [automatic capacity monitor](supabase/README.md#automatic-target-monitoring). The owner-approved [acknowledgment write reduction](supabase/README.md#automatic-target-monitoring) is also live.

**November 18 local integration candidate:** completed Claude stabilization and the backend foundation are integrated locally. Exact social Dish identity/pagination is wired into iOS. Immediate photo publishing with report-based moderation supersedes manual image approval locally; production moderation and signed staging acceptance remain gated in [Backend MVP readiness](BACKEND_MVP_READINESS.md).

## Read first

| Document | Answers |
| --- | --- |
| [AGENTS.md](AGENTS.md) | How to work: rules, vocabulary, protected systems, verification, Git/deployment |
| [PARALLEL_DEVELOPMENT.md](PARALLEL_DEVELOPMENT.md) | Where to open Claude and Codex, refresh branches, and integrate accepted work |
| [STAYGRUBBY_ARCHITECTURE.md](STAYGRUBBY_ARCHITECTURE.md) | What exists now: product, Build 4 state, system map, ranking, Recipes, sync/photos, Supabase, social, links/website, privacy, fixtures |
| [STAYGRUBBY_MASTER_ROADMAP.md](STAYGRUBBY_MASTER_ROADMAP.md) | Roadmap A — product: what comes next, NOW / NEXT / THEN / post-V1 / long term / rejected |
| [STAYGRUBBY_DEVELOPMENT_ROADMAP.md](STAYGRUBBY_DEVELOPMENT_ROADMAP.md) | Roadmap B — development: lifecycle, feature gates, reusable components, backend contracts, sequencing, release gates |

## Then, by task

| Document | Purpose |
| --- | --- |
| [POST_LAUNCH_MAJOR_UPDATE_PLAN.md](POST_LAUNCH_MAJOR_UPDATE_PLAN.md) | Planned (Dec 16, 2026): post-V1 major update — Discover algorithm, system-wide search + hashtags, Flavor Profile, My Kitchen redesign, cook-date memories; Supabase capacity check |
| [RECIPE_COMPONENTS_PLAN.md](RECIPE_COMPONENTS_PLAN.md) | Reusable Recipe Components (a sauce, a steak), the Recipe Box tab and Build a Dish (Jan 1, 2027): design, decisions and state; server live, app in the next release |
| [DISH_ORGANIZATION_PLAN.md](DISH_ORGANIZATION_PLAN.md) | Planned (Dec 10, 2026): Dish Variations become Grub Folders, Combine Dishes (multi-select, chosen name, lossless, Undo), Split by Cook Name; owner decisions D1–D7 |
| [FOOD_ARCHITECTURE.md](FOOD_ARCHITECTURE.md) | One Dish over separate Dish/Recipe/cook records: relationships, Main Recipe, renameable cooks and final terminology, as written vs as made, lenses and filters, Add Recipe / Cook Again flows, reusable Dish UI parts |
| [UI_ARCHITECTURE.md](UI_ARCHITECTURE.md) | Current design-system spec, known UI defects, overhaul stages and their run order |
| [COOK_DESCRIPTION_INTEGRITY.md](COOK_DESCRIPTION_INTEGRITY.md) | Per-Cook description contract, legacy conflicts, Codex/Claude ownership and pending rollout |
| [V1_RELEASE_GATE.md](V1_RELEASE_GATE.md) | V1 release requirements and state |
- [APP_STORE_SUBMISSION.md](APP_STORE_SUBMISSION.md) — draft App Review notes, privacy labels, age rating and reviewer-access risks (owner review)
| [PERSONAL_COOKING_INTELLIGENCE.md](PERSONAL_COOKING_INTELLIGENCE.md) | Long-term intelligence direction, per-cycle data check, verified data inventory, Want to Cook / Collections concepts |
| [Website/README.md](Website/README.md) | Cloudflare Worker, Universal Link fallbacks, safe production deployment |
| [Backend/README.md](Backend/README.md), [supabase/README.md](supabase/README.md), [DevelopmentTools/README.md](DevelopmentTools/README.md) | Backend tooling, hosted deployment history, development tools |
| [PUBLIC_MVP_MODERATION.md](PUBLIC_MVP_MODERATION.md), [IMAGE_MODERATION.md](IMAGE_MODERATION.md), [BACKEND_MVP_READINESS.md](BACKEND_MVP_READINESS.md) | Moderation contracts, pending rollout, report-based image moderation and backend release evidence |
| Domain specs | [COOKING_MODEL.md](COOKING_MODEL.md), [RANKING_MODEL.md](RANKING_MODEL.md), [ACCOUNT_ARCHITECTURE.md](ACCOUNT_ARCHITECTURE.md), [SYNC_ARCHITECTURE.md](SYNC_ARCHITECTURE.md), [MEDIA_SYNC_ARCHITECTURE.md](MEDIA_SYNC_ARCHITECTURE.md), [SOCIAL_ARCHITECTURE.md](SOCIAL_ARCHITECTURE.md), [V1_SHARING_ARCHITECTURE.md](V1_SHARING_ARCHITECTURE.md), [RECIPE_STYLE_GUIDE.md](RECIPE_STYLE_GUIDE.md) |

All other `*_REVIEW.md` files, [NEXT_RELEASE_SPEC.md](NEXT_RELEASE_SPEC.md) and [UI_ARCHITECTURE_HISTORY.md](UI_ARCHITECTURE_HISTORY.md) are dated evidence. They are not a competing roadmap or instruction system, and their pending gates/counts are not current. Future prompts need only name the cycle, its unique requirements and acceptance criteria.

## Build

Open `StayGrubby.xcodeproj`, scheme `StayGrubby`. iOS 17.0 minimum, iPhone upright portrait only. Do not reset data to build or review; Debug review fixtures require an isolated `--ui-test-store <UUID>` (see [fixture rules](STAYGRUBBY_ARCHITECTURE.md#debug-fixtures-and-test-safety)).

### Test app on an iPhone

Run on a physical iPhone installs **Grubby Test** (`com.guyrettig.StayGrubby.test`, red icon with a TEST band) beside the App Store **StayGrubby**. Neither replaces the other. Nothing needs selecting: the Debug configuration changes the identity for `sdk=iphoneos*` only. Archives are Release and keep `com.guyrettig.StayGrubby`; Simulator builds also keep it, so tests, tools and Simulator libraries are unchanged. `check_release_excludes_preview.sh` fails if the test identity reaches a public build.

- **Same backend, same account.** Only on-device storage is separate. Anything saved, edited, posted or deleted in Grubby Test is real and appears in the App Store app.
- **Sign in with Apple** needs `com.guyrettig.StayGrubby.test` in Supabase → Authentication → Providers → Apple → Client IDs, beside the original ID.
- **Links** to staygrubby.com open the App Store app. The test app's own scheme is `staygrubby-test`, so "Open StayGrubby" is never ambiguous.
- **Delete Account** stops with an error in the test app before anything is deleted, because `delete-account` verifies Apple authorization for the App Store ID only. Test deletion with a Release or TestFlight build.
- **TestFlight** builds use the App Store ID and do replace the App Store app.

Recipe Creator uses the [Gemini-first boundary](STAYGRUBBY_ARCHITECTURE.md#recipe-creator--gemini-first-contract-4): Gemini is the only V1 AI provider; the app validates structure and the user reviews before Save. The production website is deployed only with `sh Website/deploy-production.sh`; assets-only publishing is invalid. No distribution is authorized by a development checkpoint.
