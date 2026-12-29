# StayGrubby Master Roadmap

**Canonical roadmap — updated November 22, 2026 for public-launch readiness.** This is **Roadmap A (product)**: what we build, why and when users get it. **Roadmap B**, [STAYGRUBBY_DEVELOPMENT_ROADMAP.md](STAYGRUBBY_DEVELOPMENT_ROADMAP.md), covers how it is built (lifecycle states, gates, reusable components, backend contracts, release gates); the two stay in sync and no third master roadmap exists. [AGENTS.md](AGENTS.md) governs how work proceeds; [STAYGRUBBY_ARCHITECTURE.md](STAYGRUBBY_ARCHITECTURE.md) describes what is implemented; [PERSONAL_COOKING_INTELLIGENCE.md](PERSONAL_COOKING_INTELLIGENCE.md) holds the long-term intelligence direction and data inventory. Planned items are not implementation, deployment or distribution authorization.

**DISCOVER → SAVE → COOK → RANK → REMEMBER → SHARE → INSPIRE.** Personal cooking and comparison ranking stay central. Recipes, engagement, recommendations, sponsorship and commerce never change personal ranking evidence or scores.

## Development strategy — accelerated public MVP (owner decision, November 16, 2026)

**Target: public App Store MVP in January 2027; stretch: December 2026.** Classify every item as **MVP Required**, **Post-launch Priority** or **Future Roadmap**. Nothing deferred is dropped: every Post-launch and Future item stays in this document.

- **Finish and stabilize before expanding.** Completing, fixing and speeding up existing functionality outranks new features. A new feature enters the MVP only for product coherence, safety, privacy, platform compliance or data integrity.
- **LEGO-style modules.** Reuse the existing ranking, Recipe, social, authentication, migration and sync systems. Build reusable interfaces and privacy boundaries for known future features, but do not implement distant backend features early (no speculative tables, counters or event streams).
- **Operate cheaply.** Minimize Supabase storage, reads and writes: cache reads, coalesce requests, refresh only on change or staleness, never retry in storms.
- **Verification.** Focused tests that reuse existing verified evidence; Debug and Release compilation each cycle; broader regression once per release candidate. **Physical iPhone testing is owner-led through Xcode** (install over the existing app, never uninstall). **External TestFlight is optional, not a release milestone.**
- **Offline-first UX is not required.** Reliable local caching, data integrity and safe sync remain required.

### MVP phases and timeline

| Phase | Window | Scope | Status |
| --- | --- | --- | --- |
| S1 — MVP stabilization | Nov 16 – Nov 30, 2026 | Connected UI Phase 1 plus stabilization: one Dish page, consistent Dish/Recipe photos, read caching for Food Bible and The Pass, Dish cook count. Connected UI cohesion: Recipe preview on the Dish page, Food Bible cook status, My Kitchen statistics that open Grub Rank, Last cooked and Recent Cooks. Fix reproducible defects from the one consolidated owner Xcode review. | **Build 7 owner physical acceptance passed November 22**, including onboarding, Recipe recovery, launch and existing data; no new UI cycle required. |
| S2 — Public-release requirements | Dec 1 – Dec 20, 2026 | The MVP Required items below, chiefly moderation, social onboarding, legal/privacy documents and disclosures, account deletion review, security dispositions, Supabase capacity plan. | Backend deployed (65 migrations aligned November 22). Focused privacy/moderation/erasure SQL and Edge tests pass. **Remaining:** approve/deploy the staff-photo prefix correction (34 local signed checks passed), implement minimal admin/moderator controls and enroll only the existing owner, legal/safety coverage, actionable capacity alerts and App Review metadata/access. Photos publish immediately; no image classifier required. [Evidence](PUBLIC_LAUNCH_SECURITY_REVIEW.md). |
| S3 — Release candidate and submission | Stretch: Dec 21 – 31, 2026; target: Jan 2027 | Release build, one proportionate regression and Release verification, owner physical acceptance through Xcode, App Store metadata and submission (each step needs explicit owner approval). No more TestFlight rounds (owner, December 11, 2026): the next uploaded build goes to App Store review. | In progress: readiness audit December 11, updated December 19 for build 1.0 (11) (policy correction for the auto-saved Recipe box; review notes for public sharing) ([APP_STORE_SUBMISSION.md](APP_STORE_SUBMISSION.md#readiness-audit--december-11-2026-owner-no-more-testflight-next-build-goes-to-app-store-review)); every Apple requirement is built; owner App Store Connect entries and submission approval remain |

### MVP Required (public-release blockers)

Full checklist and evidence: [V1_RELEASE_GATE.md](V1_RELEASE_GATE.md).

- **Stability and performance:** Build 7 owner acceptance passed. Preserve accepted functionality; fix only evidenced release blockers, not another general stabilization cycle. December 16, 2026 owner-requested speed pass (optimistic Hands and comments, photo caching with hard size caps, fewer round trips; no ranking change) is implemented and awaits owner iPhone acceptance ([detail](STAYGRUBBY_ARCHITECTURE.md#speed-pass-december-16-2026)).
- **Moderation and safety:** backend report → review → resolution, blocking and text screening are deployed. Signed disposable acceptance passes with the pending staff-photo correction. Minimal audited admin/moderator management and last-admin protection are locally tested; deploy and enroll only the existing owner after final approval (currently zero). No backup/new staff account required. Use immediate photo posting and report-based removal; optional automated image moderation remains future-only. No paid provider or heavy model. [Moderation runbook](PUBLIC_MVP_MODERATION.md).
- **Social onboarding:** Build 7 onboarding is owner-accepted. December 18, 2026 owner steer: the kitchen tour now covers the four main things in tab order (The Pass, Grub Rank ranking, Recipes with the one Recipe box and a tomato-sauce paragraph example, Sous Chefs); implemented, owner iPhone acceptance pending ([UI_ARCHITECTURE "First run"](UI_ARCHITECTURE.md)). Preserve existing unique-username/privacy behavior and legacy-account completion. No new discovery/follow architecture is authorized by the release audit.
- **Privacy and security:** focused review of audience rules, RLS, private Storage, account isolation, revocation, shared links and counts; App Store privacy disclosures matching actual processing (including external AI); disposition of security advisories and a signed Edge Function gateway smoke test. The migrated target excludes the development session function.
- **Account deletion:** account deletion with UGC/media cleanup reviewed on isolated test identities.
- **Pre-launch refinements (November 24, 2026, owner-requested after a friend test; build 1.0 (10)):** Love It as a fourth first reaction (higher starting placement, own score band, comparisons still decide), the Cook date no longer labelled required, and the commenter's name on its own line. Love It's server migration deployed November 28. Build 1.0 (10) also adds every Cook in Grub Rank, View Recipe on posts, Cook page Share, Make My Version and Sous Remakes (counter migration deployed November 29; its Recipe-attribution fix deployed November 30), plus a redesigned post card and post page on The Pass, (December 8, from TestFlight feedback) serving adjustment on every Recipe and clean pasted Recipe formatting, and (December 9, from physical iPhone feedback) a compact Recipe reader, Dish page stats (Your Cooks, Sous Remakes, Average Score), clearer Variations and the fix for a Dish opened from its Recipe hiding its score, then (December 9, unified design) one Dish · Cooks · Recipe slider with no duplicate Recipe/Dish buttons, an unboxed stats line, a plain Contains line, and the post page's Sous Remakes count on The Pass, then (December 10, final pre-release polish) Dish | Recipe with every cook on the Dish tab, Recipe-scoped statistics, recorded Recipe revisions on cooks and in Recipe History, non-clipping statistics and Make My Version | View Recipe side by side on posts; owner physical review and TestFlight 1.0 (10) approval pending.
- **Legal (bare minimum, owner decision November 24, 2026):** the existing Privacy Policy (accuracy corrections), Apple's standard EULA, a short Community Guidelines page with a food-safety note, and support/contact. Custom Terms of Use, arbitration, liability cap, governing law and `legal_terms` activation are out of launch scope ([§0](APP_STORE_SUBMISSION.md#0-legal-scope-for-launch-owner-decision-november-24-2026)).
- **App Store:** age rating and UGC answers, App Review sign-in access, production configuration/signing, no Release development bypass, homepage and `distribution.json` switch at release.
- **Ranking presentation:** conclude the score/order consistency investigation and implement the owner-approved presentation (no math change without explicit reopening).
- **Operations:** Confirm current migrated-project Dashboard disk headroom, wire and prove the external capacity alert, run signed integration in disposable non-production infrastructure, and exercise the release candidate smoke gate. [Backend readiness and priorities](BACKEND_MVP_READINESS.md#shortest-path-to-public-release).
- **Finish what exists:** Sharing stage C (one Share action, Post to The Pass vs Share) and the copy/consistency pass (stage G) limited to existing surfaces.

### Post-launch Priority

- **Connected UI Phase 2:**
  - open my Dish from my own post (owner-only `sourceAttemptID`)
  - Recipe preview on cook posts
  - Make This with exact-revision creator attribution
  - Makes/Saves aggregates and public totals
  - Saved Recipes paging
  - retire the `fork` RPCs once no supported client uses them
- **People and invitations:** people discovery for every account, improved Find Sous Chefs, invitation links, follow-request UX, threaded comment replies.
- **Polish:** welcome screen update and the pasta-machine loading animation; a Dish identity for legacy Recipes created before Dish identity (one known on the owner account) so they open the Dish page.
- **Retire legacy data:** stop writing and serving legacy `recipe_created` activity (migration).
- **Notifications:** push notifications after reliable in-app Tickets.

### Future Roadmap

Everything under **POST-V1**, **LONG TERM** and **DISTANT / DORMANT** below, unchanged: Want to Cook, Recipe Social History, privacy-tier evolution, Collections, Scan/Share Sheet import, insights and Stars, unit conversion, photography, rich previews, Community Discover, personalization, referrals, Run It Back redesign, moderation growth, source taxonomy, Personal Cooking Intelligence and the rest.

## Recent cycles

- **Recipe formatting on the first tap, round 2 (Dec 18, 2026, Claude; owner: "it took me 4 tries … it has to work on the first try"; deployed as `recipe-import` v8, owner physical acceptance pending).** Logs for his French toast showed `gemini-3.5-flash-lite` overloaded for about a minute: three requests each failed all three attempts, the fourth succeeded on its third. `recipe-import` now keeps trying inside one request for up to about 30 s (five backoff retries, 45 s deadline) and alternates to `gemini-3.6-flash` while Flash-Lite is overloaded; a fallback the key can't use is skipped. Still one budget reservation per tap, no endless loop.
- **Retry pop-up, discard warning, AI choices on one line (Dec 18, 2026, Claude; owner: do this before the next TestFlight, nothing else).** A "Recipe didn’t format" pop-up with Retry / Cancel; Cancel in Rank a Dish / Cook Again asks before discarding entered work; Create with AI and Create Manually sit on one line, AI first. Uploaded to TestFlight as 1.0 (11) on Dec 18 with his go; owner TestFlight check pending.
- **Recipe formatting reliability and phased Recipes (Dec 18, 2026, Claude; owner feedback; implemented, owner physical acceptance pending).** Formatting often needed 2 to 5 taps because Gemini answered 503 UNAVAILABLE (overloaded) on about half the first tries (Edge Function logs, Dec 17 and 18). `recipe-import` now retries that overload at most twice inside the same request (0.7 s, 1.6 s; never quota or client errors; one budget reservation); the app's own background retry is capped at six tries. The Recipe Creator judges typical step times to order the work and splits long hands-off dishes into named phases with a rough duration ("Prep and sear", "Braise (about 3 hours)", "Finish and serve"); simple dishes stay one or two stages. The app is online-only, so checklists no longer cover airplane mode.
- **Recipe box polish after the owner's iPhone test (Dec 17, 2026, Claude; merged in PR 15; owner tested Dec 18, all working except formatting needing several taps, fixed below).** Formatted Recipes are accepted automatically with a "review it anytime" toast; formatting retries by itself (bounded), so nothing needs a force-close; the ranking result is just the Dish and Share with toast confirmations; the Gemini Recipe Creator orders steps for efficient home cooking (stages, interleaved work) instead of by component (live: `recipe-import` v6, Dec 18). Recipe view redesign and multiple cuisines are separate threads.
- **Recipes list as Grub Rank rows (Dec 17, 2026, Claude; owner request; verified on the Mac and merged Dec 18, owner physical acceptance pending).** Grub Rank → Recipes, Saved Recipes and My Kitchen's Recipes drop the large two-column photo cards for compact Grub Rank-style rows: thumbnail, Dish name, Recipe title when different, cuisine and time, cook status and the Dish's score. No data, ranking or backend change.
- **Recipe box in Rank a Dish; Food Bible folded into Grub Rank (Dec 16, 2026, Claude; owner decision; implemented, Mac build/test and owner physical acceptance pending; planned for the next TestFlight round, upload only on the owner's go).** Rank a Dish has one optional Recipe box under Name ("Paste or type your Recipe any way you like, we'll format it."). Continue goes straight to ranking while Gemini formats it; after the result a compact card shows title, servings, ingredient and step counts with Looks good / Edit. The Dish name never changes, the original text stays on the device for Edit Recipe, text that can't format yet waits and formats later, a failure says "Couldn't format it, tap to fix", and an unreviewed Recipe shows a Review Recipe nudge on its Dish page. The Food Bible tab is gone: Grub Rank's selector is **Dishes · All Cooks · Recipes**, its + is **New Dish · New Cook · New Recipe** (then Rank it now?), and the tab bar is The Pass · Grub Rank · My Kitchen. Supersedes PR 12's Add a Recipe button. No migration, Edge Function, ranking or calibration change. **Deferred (post-launch):** "What did you change?" on Cook Again ([FOOD_ARCHITECTURE §7.1.1](FOOD_ARCHITECTURE.md#711-rank-a-dish--recipe-box-owner-decision-december-16-2026-supersedes-the-add-a-recipe-button-before-ranking-proposed-in-pr-12)). Open owner decision: syncing the original text across devices needs an additive `recipe_content` field (migration approval). Website copy updated December 18 (see the website entry below); the Instagram marketing kit still says Food Bible.
- **Grub Folders hidden; Tickets read on open (Dec 16, 2026, Claude; owner request; owner physical acceptance pending).** Grub Folders are hidden for now, not deleted: the app treats the server-enabled `dish_collections` flag as off through `FeatureFlag.hiddenInApp`, so the Grub Rank Folders view, Dish page folders section and Edit menu item, My Kitchen folders row, cook-form and Add Recipe folder fields and the Separate Cooks folder option all disappear. Stored labels, sync and the server flag are untouched; removing the flag from `hiddenInApp` brings everything back. Opening Tickets now marks every Ticket read (the page loads first, so the visit still shows which were new and how many), and the Mark All Read button is gone. No migration (existing `readAll` action).
- **Grub Rank views: Dishes | All Cooks | Grub Folders (Dec 11, 2026, Claude; owner request; automated acceptance passed, owner physical acceptance pending).** Dishes is the default: one row per Dish at its best-ranked cook (score gated as before), numbered 1, 2, 3… among Dishes, opening the Dish page. All Cooks is the existing every-cook list at global ranks. Grub Folders unchanged. My Kitchen *Dishes Ranked* opens Dishes and *Cooks Ranked* opens All Cooks. Views only: no ranking math, calibration, data or server change.
- **Reliable background posting to The Pass (Dec 13, 2026, Claude; owner request; automated acceptance passed, owner physical acceptance pending).** After a New Dish the automatic share sometimes reported a failure: it raced the burst of sync saves (server "Wait for cooking sync", PT409) and was marked failed on the first try. It now waits for sync to settle, retries automatically with bounded backoff and shows only a light toast — "Dish posted" or "Not posted · Retry". No server or migration change. [Social architecture](SOCIAL_ARCHITECTURE.md#per-entry-choice-and-completed-cook-outbox)
- **View Recipe on cooks ranked from a tag; Make My Version opens the form; credits open their post (Dec 29, 2026, Claude; owner request; backend deployed; owner physical acceptance pending; reaches users with the next build).** A Recipe added through Rank It is now shared like your other Recipes, so your post shows View Recipe with the creator's credit kept. Make My Version goes straight to the ranking form instead of a page in between. A tagged post says who you cooked with; *Inspired by* and *Original by* stay for Make My Version, and tapping one opens that post. Delete Cook warns that a posted cook's Pass post, comments and Hands go too; what deleting does is unchanged.
- **Rank It from a tag, and tags in Recipes (Dec 23, 2026, Claude; owner request; backend deployed, Mac build and focused tests pass, owner physical acceptance pending).** A "tagged you" Ticket opens the actual post and has a Rank It button that opens the ranking form with the photo, title, details, source and Recipe filled in, all editable; only Private Notes start empty. Sous Chefs can also be tagged in a shared Recipe.
- **One Kitchen page for everyone, with their Sous Chefs (Dec 25, 2026, Claude; owner request; backend deployed, owner physical acceptance pending; reaches users with the next build).** Anyone's profile now has My Kitchen's layout: Sous Chefs count, Signature Dishes, two statistics, Recent Cooks, Recipes and posts, filled only from cooks they posted. Their Sous Chefs count opens a list with Request / Accept beside each person. Public Kitchens open for anyone signed in. One-way following stays in the post-launch update. [UI_ARCHITECTURE.md](UI_ARCHITECTURE.md)
- **Opens on The Pass, with + in the tab bar (Dec 28, 2026, Claude; owner request; no server change; owner physical acceptance pending; reaches users with the next build).** Every fresh launch opens The Pass. The + for New Dish, New Cook, New Recipe and Combine Dishes moved from Grub Rank to the tab bar so it works on every page. **December 29 (owner pick):** + is a red circle on its own to the right of The Pass · Grub Rank · My Kitchen, replacing the gray + between them. [UI_ARCHITECTURE.md](UI_ARCHITECTURE.md)
- **Share button on Pass posts (Dec 28, 2026, Claude; owner request; no server change; reaches users with the next build; owner physical acceptance pending).** Share moved from the ••• menu to the right end of the Hands and comments line. Send to Sous Chefs left the post menu because it only made a Ticket. **Later (post-V1, unplanned):** a better way to share inside the app.
- **Tagged people show on The Pass (Dec 28, 2026, Claude; owner request; server part live; owner physical acceptance pending; the new post layout reaches users with the next build).** A tagged Sous Chef is named on the post as soon as they are tagged, not only after ranking it themselves; declining takes the name off.
- **The same thing looks and works the same everywhere (Dec 26, 2026, Claude; owner request; no server change; owner physical acceptance pending; reaches users with the next build).** One Dish page layout (yours, a post, Make My Version), one Recipe page, one cook row, one Sous Chef picker, one Request button, one set of photo buttons, the same Source choices for Recipes and cooks, one ⋯ menu order and Block wording, tappable "Cooked with" names, tap to zoom on Recipe photos. [UI_ARCHITECTURE.md §5](UI_ARCHITECTURE.md#5-shared-components--current-inventory) Large text (Dec 28): words wrap whole and rows stack instead of breaking; Edit Recipe's Course has its label.
- **Tickets page matches The Pass (Dec 28, 2026, Claude; owner request; owner physical acceptance pending; reaches users with the next build).** New Tickets first, then Earlier. Each Ticket names the Dish or Recipe and shows its photo; tapping the avatar opens that person's Kitchen, and a Sous Chef request can be accepted right there.
- **Tag a Sous Chef lists the people you cook with most first (Dec 19, 2026, Claude; owner request; backend deployed, Mac build and owner physical acceptance pending).** The picker and the avatar strip on the cook form now lead with the Sous Chefs you tag most often and most recently, then everyone else A–Z. Required before App Store V1: no (polish).
- **Cook form in entry order (Dec 13, 2026, Claude; owner request; owner physical acceptance pending).** New Dish, New Cook, Cook Again, Rank My Version and Edit Cook now read top to bottom: photo (stays first, owner steer December 14, 2026), Dish name (locked for another cook of an existing Dish), Cook Name, public Description, Private Notes, Tag a Sous Chef, then date, Details, Grub Folders and Post to The Pass. Layout only: same fields and saves.

- **Grub Rank + asks New Dish or New Cook; Edit Dish + Edit Recipe on both Dish tabs (Dec 10, Claude; automated acceptance passed, owner physical acceptance pending).** Phase 0 of the [Dish organization plan](DISH_ORGANIZATION_PLAN.md). The + opens a compact menu: New Dish → Rank a Dish; New Cook → search your Dishes → Cook Again for that Dish (no Dish yet: + is New Dish). The Dish page ⋯ starts with Edit Dish and Edit Recipe on both the Dish and Recipe tabs. App-only; no data, ranking, Variation or server change.
- **Same edit menu on The Pass; Add Recipe from a post (Dec 13, Claude; implemented, Mac build/test and owner physical acceptance pending).** The owner's ⋯ on their own post now shows the Dish page's shared `DishEditMenuItems`: Edit Dish (same cook form), Edit Recipe, or Add Recipe (same `AddRecipeFlow`, then the existing Recipe Sharing step attaches it to the post). The Dish page ⋯ also offers Add Recipe when the Dish has none. App-only: existing `recipes` actions, no migration or ranking change.
- **Baseline UI test triage (Dec 10, Claude; automated acceptance passed, owner physical acceptance pending).** Five older failing UI tests and one flaky sharing test updated to current product behavior; one real presentation bug fixed: the Dish page header now shows the shown cook's own "#N in Grub Rank" (matching its Grub Rank row) instead of the Dish's best-cook position. Owner steer: the Dish | Recipe slider sits under the photo and pins under the top bar on scroll. Ranking untouched. Remaining open test debt is listed in the [V1 gate](V1_RELEASE_GATE.md#baseline-ui-test-triage--december-10-2026).
- **Website V2 — single-page staygrubby.com (Nov 22, Claude; owner-approved; **deployed to staygrubby.com November 22** as `5395686`, Worker version `e60de22b`).** Hero → How It Works (Cook / Rank / Remember / Share) → Grub Rank, My Kitchen · Food Bible and The Pass → Download → minimal footer, reusing the owner-approved tutorial copy and examples. Download CTAs come from `Website/distribution.json`; `/beta`, Privacy, Support and every app-link fallback are unchanged. **Waiting on the owner:** real iPhone screenshots, owned/licensed food photos, a link-preview image and approved Terms (no `/terms` page yet). Until those arrive the page shows tutorial example cards captioned "Illustrative preview". Deploy only with approval via `sh Website/deploy-production.sh` ([Website/README.md](Website/README.md#website-v2-single-page-homepage)).
- **Website branded copy refresh and App Store launch switch (Dec 11, Claude; owner-approved; **deployed December 11** via merge `d0b5060`, Worker version `98de12c0`).** Keeps the V2 layout (the owner rejected an Apple-style V3 redesign). Branded "___ it." taglines (Cook it. Rank it. Grub it. / How to stay grubby: Cook it, Rank it, Save it, Pass it), sticky Join pill, footer unchanged. Launch day is one edit of `Website/distribution.json` to the live App Store URL (download wording, Smart App Banner, no beta wording anywhere; tested). The app itself waits for the Grub Rank views work ([Website/README.md](Website/README.md#app-store-launch-switch)). **December 18 copy update (Claude; owner request; deployed with the main merge):** the page now matches the current app: Grub Rank shows Dishes · All Cooks · Recipes and cuisine filtering; Food Bible is replaced by Recipes in Grub Rank (a Dish can sit under several cuisines); Paste Recipe becomes the one Recipe box while ranking, formatted with steps in an efficient cooking order; Cook it mentions the cook date from the photo; The Pass mentions public-by-default shared posts and Recipes. Same layout, photos and launch switch ([Website/README.md](Website/README.md#current-feature-copy-december-18-2026)). **December 18 #stayGRUBBY lines (Claude; owner request; deployed with the main merge):** short lines that always land on the unchanged brand tag, delivery-truck style, about 40% short ("Lick the spoon. #stayGRUBBY") and 60% problem or Dish ("Fridge empty? Time to #stayGRUBBY", "Don’t know what’s for dinner? How about #stayGRUBBY with linguine puttanesca."). They sit as static copy under the hero, section titles, each step and feature, the footer, Support and the 404; the red Download box keeps a rotating lead-in. One shared list, `Marketing/stay-grubby-lines.json`, feeds the site, social posts and App Store captions. Owner rejected the same day: #stay___ word swaps and rolling ticker bands ([Website/README.md](Website/README.md#staygrubby-lines-december-18-2026)).
- **StayGrubby is public by default (Dec 13, Claude; owner decision).** Shared posts and Sous-Chef-shared Recipes now open for anyone signed in, so links just work; existing accounts were switched to Public and see a one-time notice with a Sous Chefs only option (also in Settings → Profile). New accounts choose in onboarding (Public preselected). The Pass still shows only Sous Chefs. People who can't open a link get **Request as Sous Chef**. Backend deployed; app reaches users with the next build. Privacy Policy updated (effective December 13); App Store privacy answers must reflect it at submission.
- **Every profile is always findable (Dec 13, Claude; owner decision).** Find Sous Chefs finds every account by username, existing ones included; nobody can hide from search, and only a block (either direction) hides one person from another. Server deployed; an empty search now says "No one found for @handle". Owner iPhone acceptance pending.
- **Shared links survive tracking parameters (Dec 13, Claude; owner bug report).** A post link shared on Facebook arrived with `?fbclid=…`, and both the website and the app treated any extra query parameter as an invalid link ("Link unavailable"). Both now ignore everything except a valid `ref`, so every existing post, Recipe and Kitchen link works without resharing. Website fix ships with the main merge; the app half reaches users with the next build ([Website/README.md](Website/README.md#beta-acquisition-and-referral-metadata)).
- **#stayGRUBBY line campaign (Dec 18, 2026, Claude; rendered for owner review; not posted).** **December 29 owner steer:** favour lines that show what the app does over food suggestions. The shared list gained a `feature` list (15 lines such as "Made it twice? Rank both cooks.", "Cooked with a friend? Tag a Sous Chef.", "Friend’s Dish looks good? Make My Version."); the App Store frames use feature lines. **Same day, second steer:** a whole mix of 10 app visuals (built from the owner's own Real Cooking snapshot and photos: Grub Rank, Signature Dishes, this-or-that, Recipes and scaling, All Cooks, his Pass posts, My Kitchen, the Recipe box; his profile only), 10 food photos and 10 plain lines; 16 of 30 lines show a feature, one is a food suggestion. **Same day, third steer (after the App Store frames):** far more feature posts: 20 of 30 feed posts now pair a feature line with a real iPhone screenshot from the owner (11 supplied) or a drawn screen, plus 5 food photos and 5 plain lines; 9 more feature lines joined the shared list ("Rank it in a tap.", "Too close to call? Too Tough.", "Something new? Hit the +."). **Fourth steer (same day):** the social side is the big seller, so feed 31–39 and App Store frames 7–8 are social (The Pass, tag Tickets with Rank It, remake credit, Sous Chefs, Tickets, Sous Remakes), drawn from a Sous Chef's side so only the owner's name appears. One line bank for the website, socials and App Store: the tag is always exactly #stayGRUBBY, mixed about 40% short lines ("Garlic. #stayGRUBBY") and 60% problem/Dish lines ("Cold out? #stayGRUBBY with French onion soup."). 30 feed posts (12 with owner Real Cooking photos), 4 Stories, captions, and six 1320×2868 App Store screenshot designs (feature headline + line) that show a DRAFT pill until real demo-persona screenshots are dropped into `Marketing/stay-grubby/screens/`. Instagram automation: schedule natively (Instagram scheduler / Meta Business Suite) now; the Instagram publishing API is post-launch and needs a Professional account and a Meta app. [Marketing/stay-grubby/README.md](Marketing/stay-grubby/README.md).
- **Marketing launch kit — Instagram campaign (Nov 22, Claude; visual direction owner-approved November 22; not yet posted).** Six 4:5 feed posts (Introducing, How it works, Grub Rank, My Kitchen, Food Bible, The Pass), two 9:16 beta Stories, a Letter flyer with a staygrubby.com QR code, a 1200×630 link preview and reusable "New in #stayGRUBBY" announcement templates. Red/cream alternating frame, official wordmark derivatives, editable `Marketing/campaign.json` rendered by `Marketing/render.py`. Examples are website tutorial cards captioned "Illustrative preview" until real screenshots/photos arrive; never fabricated screens, rankings, activity or testimonials. **Waiting on the owner:** demo-account screenshots and owned/licensed food photos ([Marketing/README.md](Marketing/README.md#media-the-owner-needs-to-provide)). Adopting the link preview on staygrubby.com is a separate approved website deploy. **Creative library (Nov 24):** 20 more feed designs, 12 Stories, 4 carousels and 4 silent MP4 Reels for owner selection, covering all ten campaign features with live-V1 behaviour only (Sous Chefs, not followers). Labelled contact sheets are in `Marketing/export/review-*.jpg`. **Real Cooking, Real Rankings (Nov 24):** a separate `Marketing/real-cooking/` campaign built from a read-only snapshot of @grubwithguy's own data. It has 23 feed posts, 13 Stories, 3 carousels and 4 MP4 Reels. Scores are reproduced exactly from ScoreCalibration v1 and only real head-to-head picks are used. **Waiting on the owner:** cook photos, which exist only on the iPhone (media sync pending; private buckets were not accessed), before photo-led designs can be posted.
- **Dish/Recipe integrity + unified UI overhaul (Nov 18, Claude; automated acceptance passed, owner physical acceptance pending).** **V1 feature freeze in effect**: only corrections, data organization and launch polish; new ideas go to Post-launch.
  - Owner iPhone result on `426eb19`: Pass photos and avatars PASS. Risotto still combined because the hosted data was never separated (one Dish, three cooks, renamed "Mahi Mahi Risotto" through Edit Cook).
  - **Separate Cooks** (Dish page): choose which cooks are different Dishes, name them, rename the Dish that keeps its Recipe, optional folder. Edit Cook warns that the Dish name renames every cook's Dish.
  - Food Bible → Recipe → **Dish details** by Dish ID; the page leads with the cook made from that Recipe.
  - Grub Rank **All Dishes | Dish Variations**: one row per Dish numbered by its best cook; Dish Variations gated. Grub Rank **+** asks **New Dish | New Cook** (December 10, 2026; New Dish directly with no Dish yet); Food Bible **+** offers Create Manually / Create with AI.
  - **Design system v2** across the app: one tab header, search, filter rail with circular Sort, shared states, compact unlock banner, white pages, photo viewer, launch screen and a concise opening story (UI_ARCHITECTURE §13).
- **Dish & Recipe integrity, Smart Collections, P0 Pass photos (Nov 18, Claude; automated acceptance passed, owner physical acceptance pending).**
  - **P0 The Pass photos:** feed photos and avatars showed the logo placeholder on the hosted project because the integrated image code required `api.image_access`, which only exists in a pending migration. Fixed in the client: uncached photos download straight from Storage (which authorizes them); cached photos still need the check and fall back to a fresh Storage download when it is missing. No data, Storage or server change.
  - **Dish/Recipe integrity:** the owner's "one Recipe on several risottos" was three different risottos logged as cooks of one "Risotto" Dish (hosted data is otherwise consistent). New explicit **Make This Cook a Separate Dish** (Dish page ⋯): lossless, ranking-neutral, never automatic. Server hardening migration (pending): a Dish only shows a Recipe whose identity is that Dish; legacy family links no longer decide sharing or the Dish's Recipe.
  - **Grub Rank shows every cook** (owner, Nov 18): the Top / All Cooks toggle is removed.
  - **+ menu:** **Rank a Dish** and **Add a Recipe** replace New Dish / Cook Again. Inside Rank a Dish, a known Dish name offers *Add Another Cook of …*; nothing merges by name.
  - **Combined V1 integrity & UI milestone (Nov 21, Claude):** Dish Variations V2 (average best-cook score on cards; a variation page that is Grub Rank scoped to it) built and tested. **Cook descriptions** (one per Cook, read by The Pass): Codex owns the contract and backend (`agent/codex`); Claude binds the editors once Codex hands over the helpers. Recipe safety owner acceptance rolled into this milestone's iPhone checklist.
  - **Backend chain deployed (Nov 21, owner-authorized):** report-based moderation, prospective text screening, private Recipe authorization, per-creator Dish identity, immediate image publishing and canonical Cook descriptions are live on the server; no data changed. Users get the Cook-bound description UI with the next build; signed staff/Gateway rehearsal and reviewer enrollment remain before public release.
  - **Build 7 (Nov 22; integrated and owner accepted).** Onboarding, Recipe recovery, launch experience and existing data passed physical iPhone acceptance; release security/operations gates remain separate.
    - **Unlink from Dish and Recently Deleted:** a client endpoint allowlist omission broke both. Choose a Dish (relink) and Use a Recipe for unlinked Recipes are added, and deleting a Recipe never deletes its Dish.
    - **Launch:** the old-onboarding flash during session restore is fixed.
    - **New first run:** Welcome → kitchen setup → kitchen tour → Grub Rank with a first action. It shows once per new account, existing accounts bypass it, and it can be replayed in Settings.
    - No backend change.
  - **Recipe safety (P0, Nov 20):** the deleted Butternut Squash Risotto Recipe was restored from its surviving revision-4 snapshot (later edits unrecoverable; Free plan has no backups); a Dish now shows only its own Recipe (integrity migration deployed). **Unlink from Dish**, a clearer Delete and 30-day **Recently Deleted** are deployed and enabled (Nov 20; `recipe_recovery`); owner acceptance passed in Build 7. One shared Dish picker replaces the separate Variation picker.
  - **Dish organization (December 10, 2026, owner direction; Grub Folders copy, Recipes per cook and Combine Dishes implemented December 10, Split by Cook Name planned):** Variations become **Grub Folders** (same labels, nothing migrated), a different take is a cook with a Cook Name, and **Combine Dishes** joins Dishes that are really one (multi-select, pick or type the name, every cook keeps its score, rank, photos and notes, Undo). Plan and owner decisions: [DISH_ORGANIZATION_PLAN.md](DISH_ORGANIZATION_PLAN.md). Required before V1 only if the owner says so; otherwise desirable, deferrable.
  - **Dish Variations** (Smart Collections; backend deployed and flag enabled November 20, 2026; reaches users with the next build; owner iPhone acceptance pending): Dish-level labels; Grub Rank variation cards with Create Variation; My Kitchen cards; a variation page ranking its Dishes by each Dish's best cook, with Edit Variation and Remove from Variation; Add to Variation in Rank a Dish, Add a Recipe, Edit Cook and the Dish page.
- **Master UI milestone — The Pass, Dish/Cook/Recipe, icons, two roadmaps (Nov 18, Claude; automated acceptance passed, owner physical acceptance pending).** Client-only; no schema, endpoint or migration.
  - The Pass card: creator → Dish name with compact score → cook line → photo → caption → Hands · Comments · Recipe on one row; no repeated comment line or large Recipe card.
  - **One description per Cook (V1 correctness):** each Cook owns `publicDescription`; its Pass post reads that field. No Dish-wide overwrite or caption fanout. Codex's model/sync/backend candidate preserves legacy Dish/caption conflicts for explicit owner reconciliation; Claude's exact-Cook SwiftUI binding is combined at `c1d6eab` on its branch. The Option A correction keeps untouched new Cooks nil/old-server compatible and preserves intentional text/clears. Unsupported intentional edits stop retry loops and wait for deployment plus Retry without changing receipt order. Main integration, authorized deployment and physical acceptance remain required. See [contract](COOK_DESCRIPTION_INTEGRITY.md).
  - Standard **Delete** replaces "86" everywhere.
  - Previous Cooks (exact `dishKey`), sort only when useful.
  - Dish page cook tags (Latest / Top cook) and aligned thumbnails.
  - Composer Recipe status line.
  - Locked Kitchen for non–Sous Chefs.
  - New tab icons: ticket rail, podium, chef-hat Kitchen, plus the Sous Chefs toolbar icon.
  - Roadmap B created; AGENTS.md requires both roadmaps.
  - Public/private follow accounts stay gated (`account_privacy_follows`) pending the backend contract.


- **Build 6 preparation (Nov 15).** Build 5 is the owner-accepted internal baseline on the migrated Supabase target. The Build 6 candidate combines the local-first sync work (`f7b0c19`) with the deployed capacity monitor and acknowledgment write reductions (`5391519`, `7cffc50`) ([gates](V1_RELEASE_GATE.md#build-6-internal-candidate--november-15-2026)). Under the accelerated plan, external TestFlight distribution is optional. Build 5 remains supported, and server-side sync write throttling stays disabled.
- **Connected UI Phase 1 (Nov 15, `5862747`; integrated and pushed).** One Dish page with Dish & Ranking and Recipe tabs; Food Bible My Recipes / Saved Recipes (saves are access-rechecked references; copying retired from the new UI); My Kitchen Total Makes. The owner's Xcode test (Nov 16) confirmed tab switching, Link a Recipe, "Not cooked yet" and general navigation and sync. It reported:
  - inconsistent Dish/Recipe photos and relationships
  - an over-interactive Makes line
  - slow, repeated reloads in Food Bible and The Pass
- **MVP stabilization (Nov 16, Claude).** Hosted read-only audit: Recipe ↔ Dish linkage was already correct (every owned Recipe with a Dish identity points to a live cooked Dish; no conflicting legacy links). The defects were client-side:
  - **Header photo flipped between tabs.** The two Dishes whose Recipe has its own photo showed the cook photo on Dish & Ranking and the Recipe photo on Recipe. Food Bible cards and the Dish page also picked different cooks.
  - **Photos re-downloaded on every appearance.** Recipe photos were fetched (one RPC plus one download) each time they appeared, with no cache, and a failed fetch left an empty frame.
  - **Screens cleared and refetched.** Food Bible and The Pass cleared and refetched on every tab switch, return from background and back navigation, and every Storage download bypassed caching.

  The fixes:
  - one stable header photo rule
  - photo fallback to the Dish's own cook photo
  - an account-scoped bounded read cache with request coalescing and change-based invalidation
  - the noninteractive "Cooked N times" beside score and rank (replaced December 9, 2026 by the Your Cooks · Sous Remakes · Average Score stats row)

  See [Read caching](STAYGRUBBY_ARCHITECTURE.md#read-caching-mvp-stabilization-november-16-2026).

- **Public MVP onboarding, moderation UI and cache lifecycle (Nov 16, Claude; automated acceptance passed, owner physical acceptance pending).**
  - New-account setup: unique username, explicit Private (default) / Public choice, optional photo; resumable; an existing account is offered it once.
  - Block confirmation and consistent privacy wording.
  - Hard-bounded, account-isolated media cache with expiry, orphan cleanup and cleanup on account switch, sign-out and deletion ([detail](STAYGRUBBY_ARCHITECTURE.md#read-caching-mvp-stabilization-november-16-2026), [UI](UI_ARCHITECTURE.md)).
  - **Codex dependencies:** an optional profile bio field; deploying the integrated [moderation and sharing migrations](PUBLIC_MVP_MODERATION.md#rehearsal-and-deployment), which enable revision-specific Recipe reports and the staffed queue.

- **Grub Rank navigation and connected Recipe sharing (Nov 16, Claude; automated acceptance passed, owner physical acceptance pending).**
  - My Kitchen statistics open Grub Rank in the counted view.
  - The composer recognizes the Dish's Recipe, with explicit consent for private Recipes.
  - Posts link the live Recipe and keep the posted revision.
  - A Recipe can join an existing post.
  - **Codex dependencies:**
    - deploy the verified `owned_recipe_share_option` fallback to `recipes.dish_id`. The existing owned-post lookup resolves the cook server-side, so post cards need no extra private identifier.
    - optionally, a post-card field for the latest accessible revision, so cards can label "updated since posted"

- **MVP UI stabilization and experience milestone (Nov 17, Claude; automated acceptance passed, owner physical acceptance pending).** Client-only; no schema, endpoint or write added.
  - Baseline UI failures root-caused (no app defect, no assertion removed):
    - the Food Bible test expected an empty library from a fixture that seeds an owned Recipe (Food Bible lists every owned Recipe since V2)
    - the Recipe-sharing test tapped the row's centre, which lands on the label; the switch itself is now tapped
  - Two stale Re-rank tests now open Re-rank from the Dish actions menu.
  - The Pass / Dish Details polish:
    - shared loading and error states
    - 86 returns to where the post was opened
    - the duplicate shared date was removed
    - refresh on return only when stale
    - the comments sheet has no keyboard pill over Send, and a failed Hands tap no longer hides the comments
    - `SharedCookLookup` is the single Dish identity integration point
  - Core flow fixes from the UI defect queue:
    - re-ranks say *Re-ranked*
    - the score-unlock milestone follows the cook's own result (Continue)
    - Edit Cook Save and the result Done are full width
    - the share composer copy says Sous Chefs and is shorter
  - Still open: Add Manually nested navigation (needs an embedded `RecipeEditor` mode; coordinate with Codex), low-score result wording (owner decision), result-screen button stack and composer Publish placement (Stage G/C).

- **The Pass redesign — feed, comments and Dish Details (Nov 17, Claude; automated acceptance passed, owner physical acceptance pending).** Client-only; no schema, endpoint or write added.
  - Cards lead with the Dish, photo and score and show the description as an expandable caption.
  - Comments stay in a sheet with Hands.
  - Dish Details shows the facts, Recipe and the creator's other shared cooks of the Dish (Recent / Highest Rated; locked scores never ranked) ([UI](UI_ARCHITECTURE.md)).
  - **Backend dependencies (Codex, Post-launch Priority unless noted):**
    - **Implemented locally in the Supabase/iOS integration milestone:** viewer-safe `dishKey`, exact per-Dish pagination and server Recent/Highest Rated sorting through `SharedCookLookup.swift`. Pending backend deployment; legacy responses omit inferred grouping.
    - a cooked-at snapshot on posts, so Dish Details can show the cooking date instead of the shared date
    - an optional comment Hands field (comment likes do not exist)
  - **Future (post-V1, not designed):** a *Shop This Dish* section (equipment, specialty ingredients, creator recommendations, affiliate links) fits as another Dish Details section. It needs its own privacy, disclosure and legal review before any product data exists.

## NEXT — TestFlight candidate after the November 18 UI milestone

Candidate scope (only accepted, enabled functionality):
- modernized The Pass and Dish Details with Previous Cooks
- one canonical description per Cook / its Pass caption
- Delete wording
- Dish page cook history marks
- composer Recipe status
- locked Kitchen notice
- new tab icons
- the November 17 stabilization fixes
- **P0:** The Pass and profile photos load on the hosted project (client fix)
- Separate Cooks; Recipe → Dish details; All Dishes (Dish Variations gated); contextual + buttons; design system v2 across the app

Not in scope (built but hidden, or not built): the follow model, multiple-photo galleries, Shop This Dish and Discover.

**UI consistency:** implemented in the Nov 18 overhaul (UI_ARCHITECTURE §13); remaining exceptions are listed there.

| Readiness | State |
| --- | --- |
| Code implemented | Done (UI milestone `bc8c3e2`; P0 photos + Dish integrity on `agent/claude`) |
| Integrated on `main` | Accepted main/origin `c6fb1c3` verified November 22; no merge or push in the security audit |
| Locally verified | Focused tests, Debug + Release builds, Simulator light/dark |
| Backend deployed | All 65 accepted-baseline migrations aligned November 22; moderation, immediate image publishing, identity/recovery and Cook-description chain deployed. One locally verified staff-photo operation correction awaits approval/deployment |
| Physical iPhone accepted | Owner accepts Build 7 onboarding, Recipe recovery, launch and existing-data checks; no new physical run required by this audit |
| TestFlight-ready | Existing Build 7 acceptance preserved. Public submission still waits for the explicit security/operations/legal gates; no new upload authorized |
| Distributed | Not authorized |

## VERY NEAR TERM — Social & Discovery

*Classification (Nov 16): onboarding (username + privacy choice), reporting/blocking and moderation are **MVP Required**; discovery for all accounts, Find Sous Chefs, invitations, contact matching and threaded replies are **Post-launch Priority**.*


- Make people discovery available to every account by default with no feature-level off switch. Keep Public/Private choices and existing content authorization independent of discovery. Define the minimum profile identity discoverable under each choice before rolling out changes to existing privacy settings.
- Require a unique username and explicit privacy selection in new-account social onboarding. Photo and bio are optional. Legacy accounts with incomplete profiles get a resumable completion flow, with their accounts, existing choices and private cooking libraries preserved.
- Improve **Find Sous Chefs** with better bounded search using public profile fields. Add personalized invitation links and native sharing. Investigate optional, consent-based contact matching before collecting anything. Plan share/invitation achievements around genuinely new qualified signups and keep participation voluntary. Avoid rewards for raw sending volume.
- Carry forward follow-request UX improvements for the existing mutual Sous Chef relationship, threaded comment replies, reporting/blocking and moderation. Public rollout still requires the privacy and moderation gates below.

### Backend dependencies for the connected experience

| Area | Reuse now | Required before the dependent feature ships |
| --- | --- | --- |
| Dish and Recipe navigation | Owner-scoped Dish identity, `recipes.dish_id`, Recipe revisions, cook-post pointers, authorized profile/Recipe routes and existing owner recipe indexes | Shared UI routes and a safe unavailable state. Keep post-pinned revisions distinct from the current Recipe. |
| Saved Recipes and Make This | Private, idempotent `recipe_tickets` bookmark relation and existing save/remove/list actions. The Recipe reader checks current access. `recipe_cooks` already records the exact revision, source creator and accepted cook. | Check list paging and behavior after unshare, blocking or deletion before resurfacing legacy bookmarks. Keep My Recipes ownership separate. Retire the foreign-copy action in the new UI and make a compatibility decision for still-supported clients before changing its RPC. |
| Makes and Saves | Accepted completed cook provenance and unique account/Recipe bookmark pairs. Recipe and cook audiences and block rules already exist. | Define eligible completed cooks, save attribution and profile totals. Add narrowly scoped aggregate reads only when the surfaces need them. Private raw rows, identities, snapshots and counts of hidden events are excluded from public responses. No speculative counters or event stream. |
| Discovery and profile completion | Existing profiles, case-insensitive unique handles, handle reservation, avatar Storage, bounded username search, blocks, mutual relationship/request state and owner identity RPC. | Privacy-aware search projections separate from today's `discoverable` opt-in, plus explicit privacy selection, completion handling and optional bio. Preserve legacy private access during rollout. No blind discoverability backfill. |
| Invites and optional contact matching | Native share sheets, profile/deep-link routes and optional parsed `ref` parameter. Existing shared-cook invitations and Tickets are in-app flows. | Issue and redeem safe attribution once on genuine signup, with expiry, deduplication and abuse limits. Explicit consent, purpose and retention are prerequisites for optional Contacts exploration. No address book collection or new identity matching store in this phase. |
| Social safety | Existing request transitions, block enforcement, flat comments, report APIs and moderation states. | Thread parentage and visibility checks for replies, followed by focused authorization, reporting and staffed moderation review before public launch. |

## Existing Dish and UI foundations

**Foundation sequence recorded November 8, 2026.** The current priorities above extend the approved Dish identity and its existing UI foundation. The unified Dish foundation now comes first. Specification: [FOOD_ARCHITECTURE.md](FOOD_ARCHITECTURE.md). Plan, component candidates and the queued defect list: [UI_ARCHITECTURE.md](UI_ARCHITECTURE.md#9-system-wide-ui-overhaul--plan). The table preserves the original stage labels and their scope.

| Order | Stage | Scope | V1 |
| --- | --- | --- | --- |
| done | A — Foundations | **Implemented Nov 7 — owner accepted.** Shared photo/score/state/section/toolbar foundations, spacing tokens | — |
| done | B — Pickers / Search / Filtering | **Implemented Nov 7–8 — owner physical acceptance pending.** Direct Grub Rank chips, separate Sort, the projection toggle, Photo filter removed, Dietary groups | — |
| 0 | Integration + data prerequisite | **Integration done Nov 8** (`main` fast-forwarded to `7630e96`; push through GitHub Desktop pending). **Lifecycle migration deployed Nov 8** (fingerprints unchanged). The owner integrates `agent/claude` (contains Codex `a6de6b8` plus this checkpoint) into `main`. Authorize and deploy `20261108171024_recipe_cook_lifecycle` with fingerprints (release-gate item). **In parallel (other agent lane):** the score/order investigation below | Required |
| 1 | **D1 — Unified Dish Foundation** | **Implemented Nov 8; `dish_recipe_links` deployed Nov 8; owner physical acceptance pending.** Read model and association rules are app-side types; D2 wires them into Dish Detail. Data, model and terminology; no Dish Detail redesign. (a) `dish_recipe_links` additive migration (several Recipes per Dish, one Main, legacy `dish_recipes` read or copied with fingerprints, RLS, owner RPCs, compare-and-swap); needs Supabase authorization. (b) `Food` read model: related-Recipe union, deterministic Main default, Recipe-only Dishes. (c) Association policy as testable logic: automatic for explicit provenance, suggestions for loose matches. (d) `CookName` resolver plus a Rename path that leaves IDs, strengths and evidence unchanged (tests). (e) **Terminology rebrand across existing screens:** Version Title → Cook Name, New Version → Cook Again, All Versions → All Cooks (labels only; raw preference values kept), Version History → Recipe History, "N versions" → "N cooks", accessibility. (f) Confirm the Recipe content contract accepts the `dietary` key | Required |
| 2 | **D2 — Dish Detail** | **Implemented Nov 8; `food_bible_dish_resolution` deployed Nov 8; owner physical acceptance pending** ([§8.1](FOOD_ARCHITECTURE.md#81-dish-detail-and-the-recipe-face-current)). One Dish Detail from Grub Rank and Food Bible: `DishIdentityHeader`, `DishCooksSection` (Rename, Cook Again), `DishRecipesSection` (Main Recipe, Set as Main, Recipe used vs Linked), `DishActions` shell; Recipe-only "not cooked yet" state; Food Bible Cooked / Not cooked yet toggle; tagged collaborators on detail; owner validation of All Cooks wording in context | Required |
| 2b | **D3 — One Dish identity (owner decision)** | **Implemented and deployed Nov 8; owner physical acceptance pending.** Dish and Recipe become two views of one Dish (`recipes.dish_id`); Food Bible lists Dishes with Recipe content; Dish Detail "View Recipe"; no Rename, Link a Dish or Main Recipe UI; The Pass cook activity only ([FOOD_ARCHITECTURE §3](FOOD_ARCHITECTURE.md#3-one-dish-identity-owner-decision-11)) | Required |
| 3 | **F — Flows and editors** | **Implemented Nov 8–9; migrations deployed; owner physical acceptance pending.** `AddRecipeFlow` (New Dish + Recipe → Rank Now / Not Now; Add to a Ranked Dish; Use a Food Bible Recipe), post-ranking "Add a Recipe?", Cook Again start (Cook from the Recipe / Without), cook editor grouped This Dish / This cook, Recipe Diet (editor, reader, Food Bible Diet filter, cook prefill), search clear button, feature flag foundation. Nothing deferred within F | Required |
| 3b | **Filters + one-Dish audit (Nov 9)** | **Implemented; owner physical acceptance pending.** Grub Rank filters Course · Cuisine; Food Bible on the same chip/sheet components; one clear X for search + filters; Dish combine for the "Recipe Dish A + ranked Dish B" case ([§3.4](FOOD_ARCHITECTURE.md#34-one-canonical-dish-universe--combining-identities-owner-decision-12)); Recipe Diet suggested from ingredients at import | Required |
| 3c | **Suggested Cuisine from Dish name (Dec 11)** | **Implemented; automated acceptance passed; owner physical acceptance pending.** Grub Rank Cuisine filter counts Dishes with no Cuisine by an on-device name lexicon (e.g. Pasta alla Norma → Italian), fusion names under every cuisine they name, and lists only cuisines present in the user's Grub Rank; editor offers "Use suggested". **AI cuisine sorting added Dec 13 (owner request):** opt-in in the Cuisine filter; Dish names only go to Gemini through `cuisine-classify`; suggestions stay on the device and never replace a user-set Cuisine. **Several cuisines per Dish, Dec 17 (owner request):** a Dish now counts under every cuisine it belongs to in the filter (your Cuisine plus up to three AI cuisines; shared lexicon phrases such as brisket → American and Jewish), names are hints not answers (Korean Tacos is not Mexican), and 11 cuisines joined the catalog (Jewish, Persian, Eastern European, German, British / Irish, Portuguese, Tex-Mex, Latin American, Peruvian, Brazilian, Hawaiian). `cuisine-classify` v2 deployed Dec 18; Mac tests 40/40 pass; owner iPhone acceptance pending. Picking several stored Cuisines yourself remains post-V1 (needs a sync migration). Never overwrites or stores; no server/AI cost; no migration ([CUISINE_REVIEW](CUISINE_REVIEW.md#suggested-cuisine-from-the-dish-name--december-11-2026)) | Desirable, in V1 build |
| 3d | **Cook date from photo (Dec 16)** | **Implemented; Mac build/test and owner physical acceptance pending.** Choosing a cook photo sets the date cooked to when the photo was taken, with a "From when your photo was taken" caption until the owner changes it; photos without a capture date leave the date alone. On-device EXIF only; nothing new stored or uploaded ([FOOD_ARCHITECTURE §7](FOOD_ARCHITECTURE.md)) | Desirable, in V1 build |
| 3b | F — Recipe Diet (as written) | Author-selected Recipe Diet field and Food Bible Dietary (Diet) filter | Desirable, deferrable |
| P0 | **Incident recovery — Nov 11** | **Repaired, deployed and owner-accepted (Nov 11: existing phone, fresh install, second phone). Open: Supabase reclaiming ~1.6 GB System disk; client fixes ship in the next TestFlight build.** Retry storm from `40001` business errors put the database in read-only mode ([record](supabase/README.md#p0-incident-retry-storm-read-only-database--november-11-2026)). `PT409` conflicts, schema guard, classified sign-in errors, revision-aware share retry, sharp Recipe fallback photos, database health check and the release smoke gate. Follow-ups, required before V1: a dedicated non-production Supabase project for live integration tests, an automated daily health check with an alert, and a Pro/disk capacity decision before public launch | Required |
| P1 | **iOS sync efficiency — Nov 15** | **Implemented; automated acceptance passed; owner physical acceptance pending.** Cloud-revision probe skips unchanged library downloads, coalesced foreground/connectivity triggers, settled photo pass, ambiguous-upload reconciliation, bounded jittered retries, recoverable server cooldowns, lighter The Pass polling ([sync](SYNC_ARCHITECTURE.md#current--local-first-sync-efficiency-november-15-2026)). **Backend dependency (Codex):** any server write throttle must use the documented cooldown contract and stay off until this client is the minimum supported build | Required |
| 4 | **C — Sharing** | **Nov 11 groundwork done:** "Grub List" renamed **The Pass**; The Pass is posted cooks only (client no longer models Recipe activity); cook photos post by default and render sharply. **Deferred until the Supabase infrastructure hold lifts:** retire legacy `recipe_created` items from `activity_page` and stop writing `recipe_activity` (migration). The November 11 Privacy Policy is already live and matches the app copy. Remaining: Post to The Pass vs external Share; one Share action (image + short `#stayGRUBBY` message + exact link) built into `DishActions`; composer simplification | Required |
| 5 | **E — Social / Kitchens** | The Pass, Tickets relocated to The Pass, My Kitchen stats (Dishes Ranked → Grub Rank · Recipes → Food Bible · Sous Chefs), Sous Chef Kitchen, Requests; tagged collaborators on cards; cook names on cards per snapshot rules | Required |
| 6 | **G — Copy / Celebrations / Final consolidation** | Copy purge, ranking result and celebrations (after the investigation concludes), accessibility/consistency | Required |

**Operational gate (November 14).** [Build 1.0 (5)](supabase/CLEAN_MIGRATION_PHASE_2A.md#endpoint-cutover-and-rollback) targets the migrated project and is available to internal Alpha Testers only. The owner waived the two live signed Edge Function probes for this rollout. The owner verified the in-place update, account, library, photos and sync. The target [automatic capacity monitor](supabase/README.md#automatic-target-monitoring) runs on the migrated project. The repeat-acknowledgment write reduction is live. Build 5 [Apple-only new-account signup](supabase/CLEAN_MIGRATION_PHASE_2A.md#build-5-apple-signup-check) is enabled and has produced new linked accounts. The [client sync changes](SYNC_ARCHITECTURE.md#current--local-first-sync-efficiency-november-15-2026) are included in the Build 6 candidate. The server remains compatible with Build 5. Wider distribution requires separate approval.

Why this order:

- D1 contains the only schema change. It also contains the copy rebrand, so every later stage is built on final words and data.
- D2 establishes the single screen that C, E and F attach to.
- F comes before C because the new-cook flow and the result screen that sharing starts from are reshaped in F.
- C and E are presentation work on top of that foundation.

D1 (a) and (d)/(e) touch different files and can be split across the two agent lanes. Avoid running D2 and F in parallel, because both edit Dish Detail and the cooking forms.

**Required pre-V1 investigation — Grub Rank score/order semantic consistency.** The displayed score is banded by reaction, while order follows Bradley–Terry strength, so a lower-ranked entry can show a higher score (observed: #9 · 2.6 above #11 · 7.6).

- Investigate how to keep score and order understandable while preserving all evidence, history, re-rank behavior, calibration and uncertainty.
- Investigation comes first; any math or calibration change needs the owner to explicitly reopen ranking.
- It can start now in parallel. It must conclude before D2 settles how Dish Detail presents score and rank, and before G finalizes results.

[Mechanism](STAYGRUBBY_ARCHITECTURE.md#ranking--protected).

**Unified food architecture — final, November 8, 2026 (documentation only).** The owner decided:

- Dish is the user-facing identity.
- A Dish can have several Recipes, with a selectable Main Recipe.
- Food Bible is the Recipe lens.
- Recipe revisions are Recipe History.
- Cooking Attempts can be renamed, with a "Cook N" fallback (was "Version N" until November 29, 2026).
- All Cooks and Cook Again are the new labels.
- Explicit provenance associates automatically; loose matches are suggested.
- As written vs as made applies to Diet as well as Contains.

The checkpoint `6214900` was reconciled with Codex `a6de6b8` (exact-revision provenance, link lifecycle, dated reactions — all preserved). Saved Recipes and attributed Make This move into the connected experience above. Want to Cook, Collections, contextual rank boards, Scan Recipe and Share Sheet import remain **post-V1**.

Each stage: implement → focused verification → owner acceptance where needed → update canonical docs as decisions become durable.

## THEN — V1 Release Gate

Moderation (UGC filtering, report → review → resolution, block enforcement), privacy/security review, account deletion and UGC cleanup review, Terms, Community Guidelines, Privacy Policy, Recipe/allergen/serving disclaimers, support/contact, Apple App Privacy, age rating, App Review access/sign-in, production configuration, advisories (leaked-password warning, production `development-test-session` function), incompatible-build retirement. Checklist: [V1_RELEASE_GATE.md](V1_RELEASE_GATE.md). Privacy/moderation dependencies may move earlier.

Data integrity before V1 includes authorizing and deploying the locally verified Recipe cook lifecycle migration, confirming hosted restore and current-link retirement, and carrying forward the dated private reaction record. Personal Cooking Intelligence remains post-V1. [Data foundation follow-up](V1_DATA_FOUNDATION_AUDIT.md#november-8-follow-up).

## THEN — Release Candidate

Release candidate build (external TestFlight optional; owner physical testing through Xcode), one proportionate broader regression and Release verification, physical acceptance (including two-device Universal Links and real-device photos/auth/sync/sharing). Archive, build-number change, upload and distribution each need explicit owner approval.

## THEN — App Store V1

Metadata, screenshots, reviewer instructions, switch `Website/distribution.json` to the App Store listing and redeploy the full Worker, submission with explicit owner approval.

**V1 scope:** reliable cooking records, Grub Rank, Food Bible/Recipe workflows, My Kitchen, Sous Chefs, chronological The Pass, sharing, authentication/sync, privacy/account controls, moderation/compliance and polished dependable UX. **Not V1:** Discover, Personal Cooking Intelligence, Want to Cook, Collections, advanced recommendations.

## POST-V1 — near / medium term (Future Roadmap unless listed as Post-launch Priority above; order not final)

- **Want to Cook** — cooking intention distinct from cooking; bookmark + attributed cooking workflow. Targets a Dish (cooked or Recipe-only) or a Recipe — the first candidate to justify a stored Food identity. [Concept](PERSONAL_COOKING_INTELLIGENCE.md#5-approved-future-concepts-not-implemented), [fit](FOOD_ARCHITECTURE.md#10-future-compatibility-post-v1-nothing-here-is-authorized)
- **Recipe Social History** — an authorized detailed activity timeline beyond the near-term aggregate Makes and Saves.
- **Privacy/access-control evolution** — account maximum audience Public / Sous Chefs Only / Private with per-item visibility bounded by it; new items private by default
- **Collections / Cooking Series** (name not final) — Collection ↔ Dish many-to-many thematic context (members may be Recipe-only Dishes), distinct from a Dish's cooks; contextual rank boards are projections of the one global ranking
- **Scan Recipe** and **Share Sheet import** — additional Import Recipe sources feeding the same Gemini → review → Save pipeline
- **Cooking insights** and private **Stars ⭐** achievements/challenges
- **Recipe unit conversion** when reliable (implementation retained, controls hidden)
- **Photography** — crop/reposition, advanced gallery, editing
- **Rich external previews** — explicit share-safe preview artifact; never public general buckets; documented cache/revocation limits
- **Community Discover** as a major update (distinct Dishes & Rankings / Recipes areas). Basic people discovery is near-term. **Planned December 16, 2026** together with system-wide search + hashtags, Flavor Profile, a streamlined My Kitchen and cook-date memories (calendar, Year in Grub, On This Day) in [POST_LAUNCH_MAJOR_UPDATE_PLAN.md](POST_LAUNCH_MAJOR_UPDATE_PLAN.md); open owner decisions Q1–Q5 there, including moving Supabase to Pro before launch marketing.
- **Early personalization** — interpretable, cost-efficient
- **Push notifications** (APNs) after reliable in-app Tickets
- **Referrals** — counts only a genuinely new attributed signup; rewards undecided; core functionality never requires recruiting
- ~~Run It Back redesign~~ → **Make My Version** shipped in the 1.0 (10) candidate (November 28, 2026): visible on others' posts, reusing the recreate flow and provenance. Since December 23, 2026 (server deployed; app in the next build) a remake credits the last person and the original creator, and a Recipe its original creator only. Future on the same foundations (not V1): Discover popularity, most-remade creations, creator recognition, challenges and competitions; personal Grub Rank scores stay independent of popularity.
- **Moderation/administration growth** — roles separate from entitlements; broader dashboards only when scale requires
- **Source taxonomy** — My Own, Online, Cookbook, Restaurant, Friend / Family, Sous Chef, Other; optional metadata later
- Dedicated Recipe-only posts, feed filters, automatic Recipe-update posts (deferred)

## LONG TERM

Personal Flavor Profiles · Cooking Ability / Experience Profiles · advanced Personal Cooking Intelligence · sophisticated recommendations · social/group intelligence and shared cooking experiences · creator/commerce exploration (possible following model, partnerships, affiliate commerce; no conventional display ads; personal ranking stays free) · other justified intelligence features. All private by default; no new AI/paid infrastructure is authorized now. [Direction](PERSONAL_COOKING_INTELLIGENCE.md).

## DISTANT / DORMANT

Intelligent meal planning — do not prioritize, design or raise it until the owner explicitly revisits it.

## EXPLICITLY REJECTED / EXCLUDED

Do not resurrect without an explicit owner decision:

- Cookbook barcode / ISBN indexing or a cookbook search database
- Apple Foundation Models as a Recipe provider (not compiled in V1; on-device quality was insufficient)
- Lexical source-vocabulary guards, token-overlap checks, source reconstruction, method-to-ingredient recovery, a second AI judge or culinary fact-checking heuristics in Recipe Creator
- A StayGrubby daily AI allowance or date/30-day expiry
- Manual ranking order
- Speculative AI/data infrastructure or event collection without a current feature
- Renaming My Kitchen (e.g. "Knife Roll")
- Making general photo buckets public for link previews
- Algorithmic ordering of the current The Pass

Hidden but retained (not rejected): Custom Tags, unit-conversion controls, dormant Want to Cook storage. (Run It Back's entry returned as Make My Version, November 28, 2026.)

## Evidence and document ownership

Future planning lives **here** only. Historical stage plans and reviews ([NEXT_RELEASE_SPEC.md](NEXT_RELEASE_SPEC.md), stage reviews, [V1_PRODUCT_CLOSEOUT_REVIEW.md](V1_PRODUCT_CLOSEOUT_REVIEW.md), [V1_RANKING_INTEGRITY_REVIEW.md](V1_RANKING_INTEGRITY_REVIEW.md), [NEXT_TESTFLIGHT_IMPROVEMENTS_REVIEW.md](NEXT_TESTFLIGHT_IMPROVEMENTS_REVIEW.md) and earlier milestone reviews) retain dated decisions, commands, tests and deployments; their pending gates and sequences are not current instructions. Owner acceptance is never inferred from automated tests.

### Required first App Store release milestone

**S1 MVP stabilization (Nov 2026) → S2 public-release requirements (Dec 2026) → S3 release candidate and App Store submission (stretch late Dec 2026, target Jan 2027) → Post-launch Priority → Future Roadmap.** App Store MVP is a concrete milestone that optional ideas must not keep postponing. The earlier Build 4 → D1 → D2 → F → C → E → G sequence is complete through F and filters; C and G continue only as MVP Required finishing work on existing surfaces. No submission or distribution is authorized by a development checkpoint.

**November 23 final security candidate:** photo normalization, staff roles and staff status are **deployed** (November 23, owner-authorized; see [supabase/README.md](supabase/README.md)); enrollment and the flag remain pending. Owner identity `grubwithguy` has one active read-only match; no enrollment performed. Twenty role assertions, real concurrent demotion and encrypted restore of all Auth/application/Storage-catalog tables plus seven photo files across four buckets pass. Free-email setup and backup destination/key custody remain owner actions. [Exact final activation package](DevelopmentTools/operations/README.md). No merge/push/deployment or Apple auth/demo change authorized.

**Staff interface integration, November 23:** Claude `005a178` is implemented/verified on its branch; Codex now supplies the compatible stable `api.staff_status` own-role projection and staff-only delivery of `staff_moderation`. Three security migrations await authorized integration/deployment; no enrollment/flag activation. [Ordered integration and activation](DevelopmentTools/operations/README.md#staff-status-and-claude-005a178-integration). No native UI or production data changed in the endpoint cycle.

**November 24 Love It preflight:** GO for the function-only migration after approval; 68 hosted predecessors match, all 73 existing scores have zero proposed delta, and 221 focused disposable assertions pass. Older builds deliberately show Liked fallback, not exact Love It scores; uniform mixed-version display is not supported. No deployment performed. [Evidence, caveats and production sequence](LOVE_IT_PRODUCTION_PREFLIGHT.md).
