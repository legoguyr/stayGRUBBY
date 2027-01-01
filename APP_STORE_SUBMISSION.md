# App Store submission drafts (for owner review)

Status: **DRAFT, updated December 11, 2026 (readiness audit below; earlier sections from November 24). Not legal advice, and not entered in App Store Connect.** The owner reviews and enters everything below. Legal scope is §0. Release requirements live in [V1_RELEASE_GATE.md](V1_RELEASE_GATE.md).

## Readiness update — December 28, 2026 (last changes before the release build)

Owner (December 28): the changes being built now are the last before the App Store release; the post-launch update is paused. Re-checked against `main` `43f337e` (PRs 31–37: tag ordering, Tag Tickets with Rank It, remake credit, one shared Kitchen page, shared components, tagged people on posts right away).

| Item | State |
| --- | --- |
| Apple requirements (deletion, Sign in with Apple only, Report/Block/screening/moderation, live pages, manifest, export compliance) | Still met. Block now also sits on every Kitchen page; Report covers Kitchen pages. No new permission prompt or required-reason API |
| Privacy Policy | Other threads kept it current through December 25 (Kitchen pages, remake credit, what a tag shares). **December 28:** tagged Sous Chefs show on a post right away (to that person and their Sous Chefs). Merging publishes it |
| Review notes §2 | Updated: no claim about the opening screen (the build in progress opens on The Pass with + in the bottom bar), Block wording "Block → Block Person", Block on Kitchen pages |
| Description §6a | Still accurate; adds one line on tagging |
| Screenshots | Capture **only after** the last UI work lands (new Pass post layout, Tickets page, bottom-bar +, large-text wrapping); frame designs in `Marketing/stay-grubby/` wait on them |
| Build | **1.0 (15)** for TestFlight and then App Store review: "Which tastes better?" (December 29), the December 30 in-app Privacy Policy, and Post to The Pass audience copy that matches Public / Sous Chefs only. 1.0 (12)–(14) were archived but never uploaded ([steps and What to Test](V1_RELEASE_GATE.md#testflight-10-15--prepared-december-2930-2026-replaces-the-unuploaded-10-12-13-and-14-archives)); App Store submission still needs its own go |

## Released — January 1, 2027 (submitted December 30, 2026)

**Live:** https://apps.apple.com/us/app/staygrubby/id6822883725. Guy submitted 1.0 (15) for App Review on December 30, 2026, with manual release. Screenshots: eight 1206×2622 images (medium Dynamic Island iPhone), from real build-15 screens; iPad isn't needed (iPhone-only). EU DSA: non-trader. Release gate: [V1_RELEASE_GATE.md](V1_RELEASE_GATE.md).

## App Store Connect entries — December 30, 2026 (entered by Claude in Guy's signed-in browser; nothing submitted)

| Area | Saved state |
| --- | --- |
| Version 1.0 page | Promotional text, description (§6a, **no emoji**: App Store Connect rejects them, so "Give Hands 🙌" became "give Hands"), keywords, support and marketing URLs, copyright "2026 StayGrubby", review notes §2, sign-in not required. Release option left at the default (automatic). Build 15 selected December 30. Review contact: owner. No Report/Block recording (owner, December 30): the notes point to the public demo post, where ⋯ offers Report Post and Block Person |
| App Information | Subtitle "Rank what you cook"; primary category Food & Drink, no secondary (Lifestyle would block Afghanistan); content rights: has the necessary rights |
| Age rating | Questionnaire answered honestly: user-generated content, social media and messaging/chat Yes; alcohol Infrequent; everything else None or No. It computes **13+**; overridden to **18+** (owner, December 30: "keep the 18+", for Gemini's under-18 bar) |
| App Privacy | Data types now match `PrivacyInfo.xcprivacy`: Name, Email, Photos, User ID (App Functionality, linked, no tracking) and Other User Content (App Functionality + Other Purposes). Product Interaction removed. **Entered, not published**: Publish is a legal attestation the owner clicks |
| Pricing and availability | Free. **174 countries or regions: all except China mainland**, which needs an AIGC/security assessment for generative AI apps. EU distribution also needs the owner's **trader status (DSA)** in App Store Connect |

### US state age-assurance laws (checked December 30, 2026; not legal advice)

Texas SB 2420 (App Store Accountability Act) has been enforceable since June 4, 2026 for new Apple Accounts in Texas; the Supreme Court declined to block it on July 6, 2026. It asks developers to read the store's age category (Apple's Declared Age Range API, iOS 26.2+, with the `com.apple.developer.declared-age-range` entitlement), get parental consent for minors and honor revocations. California and Alabama follow on January 1, 2027, Utah on May 6, 2027 and Louisiana on July 1, 2027. These laws cover every app, whatever its age rating: California (AB 1043) requires each app to request the age signal when it is downloaded and launched and treats the answer as actual knowledge of the user's age; Texas and Alabama require developers to use the store's age category to enforce age limits. Build 1.0 (15) does not use the API (deployment target iOS 17). With the 18+ rating, Apple's default restrictions for child accounts hide the app unless a parent changes them; the remaining gap is a minor whose parent approves anyway. **Owner decision (December 30, 2026): submit 1.0 (15) as is and put the check in the next update.** It is built on the `claude/age-check-next-update` branch: on iOS 26.2+, at each launch, it asks Apple only where Apple says an age law applies and stops anyone Apple says is under 18 with one screen. If the person declines (possible only where no law applies), the check passes. If Apple can't answer, the last result stands, so a known minor stays blocked and an adult is never locked out. No birthday is collected; the app only gets Apple's age band and keeps one local flag.

## Readiness update — December 19, 2026 (build 1.0 (11) on TestFlight)

What changed since the December 11 audit and what it means for submission. Every Apple requirement from December 11 still holds (account deletion, Sign in with Apple only, Report/Block/screening/moderation, live pages, privacy manifest, export compliance).

| Change since Dec 11 | Effect on submission | Done |
| --- | --- | --- |
| Public by default (Dec 13): shared cooks and Recipes of Public accounts open for any signed-in user; every profile findable | Review notes no longer say "private by default"; a reviewer can reach Report/Block on a public post link without a second account | §2 rewritten; owner pastes one public post link |
| Food Bible folded into Grub Rank (Dec 16); Recipe box while ranking, auto-accepted (Dec 17) | Privacy Policy said AI results always open as a draft and save only on Save; the Recipe box now saves the formatted Recipe to the new Dish automatically (shared under the Public setting by default) | Policy corrected (effective December 19; needs owner approval to publish, §8). Consent sheet copy updated ("review it anytime on the Dish's Recipe tab") |
| AI cuisine sorting (`cuisine-classify`, Dec 13) | Same Google Gemini processor and data category (Dish names = Other User Content, Other purpose) | Already in the Privacy Policy; labels unchanged |
| Description said Food Bible and "private by default" | Inaccurate listing | §6a updated |

**Which build to submit:** the in-app Privacy Policy is bundled, so 1.0 (11) carries the December 17 text and the old consent line. The website copy is what App Store Connect links. Recommended: archive **1.0 (12)** after the Tag a Sous Chef ordering lands, so the in-app policy, consent copy and that feature ship together. 1.0 (11) is acceptable if speed matters more (the in-app policy links the corrected website copy).

**Blockers left (all owner):**
1. Approve publishing the corrected Privacy Policy (merging to `main` redeploys the website).
2. Pick the build: 1.0 (12) after tag ordering (recommended) or 1.0 (11) now.
3. App Store Connect entries (steps below): privacy labels, 18+ age rating, availability, listing text from §6a, 6.9" screenshots with real food photos (`Marketing/stay-grubby/` has frame designs waiting on them), review notes §2 with a public post link, Report/Block recording.
4. Explicit "submit approved".

## Readiness audit — December 11, 2026 (owner: no more TestFlight; next build goes to App Store review)

Checked against the repository, the hosted project (`ayjflxstqmnuoiphbyek`, read-only queries) and the live website. Nothing here is submitted; submission still needs the owner's explicit approval.

| Apple requirement | State | Evidence |
| --- | --- | --- |
| In-app account deletion (5.1.1(v)) | **Built** | My Kitchen → Settings → Account & Sync → Delete account…; `delete-account` Edge Function (v5, active) revokes the Sign in with Apple token, clears Storage and erases the account |
| Sign in with Apple (4.8) | **Built, only provider** | All 15 hosted identities are `apple`; no Google or other third-party login in the app |
| UGC safeguards (1.2) | **Built** | Report on posts, comments, shared Recipes and profiles; Block from posts and Sous Chefs, Blocked Accounts in Settings; server-side text screening (`20261121161536_public_text_screening`); staff Moderation queue with audited hide/dismiss (`staff_moderation` on for staff only); contact on the Report sheet and support page |
| Privacy Policy, Support, Community Guidelines URLs | **Live** | `staygrubby.com/privacy`, `/support`, `/community-guidelines` load (checked December 11); Settings links Support, Privacy Policy and Community Guidelines |
| Privacy manifest | **Complete** | Required-reason APIs unchanged since November 22 (no new timestamp, disk-space, uptime or keyboard API). **Added December 11:** `NSPrivacyCollectedDataTypes` matching §3 (email, name, user ID, photos, other user content; linked, no tracking; Other on user content for unpaid Gemini), kept in step by `PrivacyManifestTests.collectedDataTypesMatchThePrivacyLabels` |
| Export compliance | **Ready** | `ITSAppUsesNonExemptEncryption = NO` in both configurations |
| Permissions | **Ready** | Only `NSPhotoLibraryAddUsageDescription` (Save Image); photo picking uses the system picker; no camera, location, contacts, tracking or notification prompts |
| Security advisor | **No action** | 36 INFO "RLS enabled, no policy" are the intended default-deny tables reached only through `api` functions; the leaked-password WARN does not apply (no password sign-in) |
| Demo account | **Owner** | Sign in with Apple cannot share a login; reviewer uses their own Apple ID plus the Report/Block recording (§5a) |
| Store listing, privacy labels, age rating | **Owner** | Drafts in §3, §4, §6a; owner enters in App Store Connect |
| Baseline test failures | See [V1_RELEASE_GATE.md](V1_RELEASE_GATE.md#app-store-readiness-audit--december-11-2026) | |

**Build number (updated December 18, 2026):** 1.0 (11) is the latest upload (TestFlight, from `main` `d2ab7c6`); archive the next build as 12 or higher. Earlier note: build 1.0 (9) was the last upload. The project file still carries `CURRENT_PROJECT_VERSION = 4`, so set the build to **10 or higher** (above every upload so far) in Xcode when archiving; version stays 1.0.

**Residual review risk (unchanged, §0):** App Review can ask that users *agree* to zero-tolerance terms. The no-new-build fix is ready: publish `/terms` and turn on `legal_terms`.

### Owner steps to submit (in order)

1. Check the TestFlight build on your iPhone and pick the submission build (1.0 (12) recommended, see December 19 update).
2. In Xcode (only for a new build): set Build to 12 or higher, Product → Archive, Distribute → App Store Connect → Upload.
3. App Store Connect → the app → **App Information**: subtitle, category Food & Drink, content rights "contains third-party content: Yes" (§6, §6a).
4. **Pricing and Availability**: Free, all territories.
5. **App Privacy**: enter §3's table, Tracking No, and add Other Purposes on Other User Content (unpaid Gemini).
6. **Age Rating**: answer §4; set 18+.
7. **Version 1.0 page**: paste promotional text, description and keywords (§6a); Support and Marketing URLs; upload 6.9" screenshots (1320×2868) with your own food photos; select the new build.
8. **App Review Information**: paste the §2 notes (the public post link is already in them), add your contact name, phone and email, "Sign in with Apple — use your own Apple ID", and attach the Report/Block recording (§5a; record it with two throwaway accounts, or use the fixture recording).
9. Version Release: Manually release. Then tell Claude "submit approved", or press Submit for Review yourself.

## 0. Legal scope for launch (owner decision, November 24, 2026)

Bare minimum for App Store approval. No iOS, Gemini or backend change.

**Required for submission**
- **Privacy Policy** (`https://staygrubby.com/privacy`, already live). Corrections for accuracy only: 18-and-older statement, shared-Recipe reports and staff review of reported content, Google Gemini in Service providers. **Published November 24** (`889d131`).
- **Apple's standard EULA.** Nothing to write; App Store Connect uses it by default.
- **Guideline 1.2 safeguards** (built): Report, Block, server-side text screening, staff Moderation queue, published contact (support page). The short **Community Guidelines** page (`Legal/CommunityGuidelines.md`, about 200 words: zero tolerance, report/block, 24-hour review aim, food-safety note, contact) is live at `https://staygrubby.com/community-guidelines` (November 24) and is linked in the App Review notes.
- **18+:** App Store age rating 18+, plus one sentence each in the Privacy Policy and the Community Guidelines. Gemini's terms need it; no Terms document is needed for it.
- Privacy labels, age-rating questionnaire, screenshots, metadata and App Review notes (§3–§6).

**Optional, removed from launch scope**
- Custom Terms of Use (draft deleted; it stays in git history), arbitration, liability cap, governing law and venue, legal-notice postal address, operator legal name, custom EULA.
- `legal_terms` activation. The flag stays **off**; its Settings links and kitchen-setup agreement line stay dormant in the app, unchanged. `/terms` is not published.
- Branch `claude/legal-pages-activation` (superseded by `claude/legal-minimum`).

**Residual review risk, not a blocker:** App Review sometimes asks under 1.2 that users *agree* to terms stating zero tolerance. If that happens, the fix needs no new build: publish a `/terms` page (Apple EULA link plus the Community Guidelines) and turn `legal_terms` on, which shows the existing agreement line.

## 1. App changes in build 1.0 (9) (on `main`)

- **Privacy manifest** (`StayGrubby/PrivacyInfo.xcprivacy`):
  - `NSPrivacyTracking = false`, with no tracking domains.
  - Required-reason APIs, checked against Apple's reason list on November 22, 2026:
    - UserDefaults `CA92.1`: app-only storage.
    - Disk space `E174.1`: `AccountContentCache` shrinks the photo cache when the device is low on space, which users can notice. The value is never sent off the device.
    - File timestamp `C617.1`: modification dates of the cache's own files inside the app container.
  - `PrivacyManifestTests` keeps this list in step with the code.
- **Legal links, dormant.** The server flag `legal_terms` (off, and not part of launch; §0) controls Settings links to `staygrubby.com/terms` and `/community-guidelines` and a kitchen-setup agreement line. Unchanged in the app; never enable it unless both pages are live.

## 2. Draft App Review notes (updated December 28, 2026 for the release build)

> StayGrubby is a personal cooking journal. You log each time you cook a Dish (a "cook"), rank it through quick this-or-that comparisons (Grub Rank), keep Recipes (Grub Rank → Recipes) and share cooks on The Pass with mutual friends ("Sous Chefs").
>
> **Sign-in:** Sign in with Apple only; please use your own Apple ID. A new account goes through a short kitchen setup (name and @username, then Public or Sous Chefs only for what you share, then an optional photo).
>
> **Try it:** Tap + → New Dish → enter a name → Continue → Liked it. Add a second Dish to see a comparison. Scores unlock after 10 ranked cooks; until then the order is shown. While ranking a Dish you can paste a Recipe into the Recipe box; it is formatted in the background and added to the Dish. + → New Recipe adds a Recipe on its own.
>
> **User-generated content safeguards (Guideline 1.2):** There is no public feed: The Pass shows only accepted Sous Chefs. Shared cooks and Recipes from Public accounts open for any signed-in user through a link. Every post, comment, shared Recipe and Kitchen (profile) page has ⋯ → Report; Block is in the ⋯ menu of a post and of a person's Kitchen page (Settings › Blocked Accounts to undo). Reports go to a staff review queue with audited hide/dismiss; text is screened server-side. Zero-tolerance Community Guidelines: https://staygrubby.com/community-guidelines. Contact: support@staygrubby.com.
>
> **To see Report and Block without a second account:** after signing in, open this public demo post on the device: https://staygrubby.com/p/c81aa594-16f9-4c35-975f-06cca99b0edc (owner-supplied December 28, 2026; a real public post, not test data). Use ⋯ → Report post, then ⋯ → Block → Block Person.
>
> **Moderation:** Reports go to StayGrubby staff, who review them in the app's staff-only Moderation screen and can hide content or dismiss the report; every decision is recorded. Reviewers don't need staff access.
>
> **Account deletion:** My Kitchen → Settings → Account & Sync → Delete account… (confirmed, with Apple re-authorization).

## 3. Proposed privacy-label answers (App Store Connect › App Privacy)

Tracking: **No.** No analytics, advertising or crash-reporting SDKs (Privacy Policy, "How information is used").

| Data type | Collected | Linked to user | Purpose | Source in the app |
| --- | --- | --- | --- | --- |
| Contact Info › Email Address | Yes | Yes | App Functionality | Sign in with Apple email (may be a private relay address), Supabase Auth |
| Contact Info › Name | Yes | Yes | App Functionality | Display name in kitchen setup and profile |
| Identifiers › User ID | Yes | Yes | App Functionality | Account and auth IDs |
| User Content › Photos or Videos | Yes | Yes | App Functionality | Cook, Recipe and profile photos |
| User Content › Other User Content | Yes | Yes | App Functionality | Cooks, notes, rankings, Recipes, comments, descriptions, reports |
| Usage Data, Diagnostics, Location, Contacts, Health, Financial, Browsing/Search History, Sensitive Info | No | — | — | Not collected by StayGrubby |

**Third parties:**
- **Supabase** (database, Auth, Storage, Edge Functions) and **Apple** (Sign in with Apple) process data only to run the app, so they're covered by App Functionality.
- **Google Gemini** receives Paste Recipe text (§3a). On the unpaid tier, Google may also use that text for its own product improvement. While that's true, add **Other Purposes** to *User Content › Other User Content*, or move to paid so App Functionality alone stays accurate. Owner decision.

### 3-videos. Next update with cooking videos (proposed January 1, 2027; not submitted)

Apple counts what an in-app web view collects as the app's own, so the next update that turns `recipe_videos` on needs these label changes, checked against each service's current terms on submission day:

| Data type | Linked | Purpose | Why |
| --- | --- | --- | --- |
| Search History | Yes | App Functionality | YouTube search words, kept about a day with the account reference |
| Usage Data › Product Interaction | No | App Functionality, Third-Party Advertising | What is played in a service's player |
| Identifiers › Device ID | No | App Functionality, Third-Party Advertising | The player's own identifiers and network address |

Tracking stays **No** on this basis: nothing loads before a tap, the player gets no StayGrubby data, YouTube uses its privacy-enhanced host, and each player has a fresh store with no cookies that is discarded on close. This is a judgment, not a confirmed Apple position, and is the main review risk. If App Review disagrees, the fallback for that service is opening the video in its own app.

Draft review note: "Recipes can show up to three YouTube, TikTok or Instagram videos the owner linked. Each plays only after a tap, in the service's official embedded player; videos are never downloaded, and no feed or browsing is available inside the app."

### 3a. Gemini (Paste Recipe): confirmed configuration, November 22, 2026

- **Path:** app → authenticated Supabase Edge Function `recipe-import` → `generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent`, called with the project key `STAYGRUBBY_GEMINI_API_KEY` from the server, never the app. The owner confirmed the project has no billing, so it's **unpaid**.
- **Sent to Google:**
  - Only the text the user pastes: up to 12,000 characters, or 32 KB.
  - StayGrubby's fixed formatting instructions and lists of cuisines and allergen codes.
  - No account ID, email, name, photos, other Recipes, Dishes or rankings. Google also sees ordinary network request data from Supabase's servers.
- **Consent:**
  - The app requires `cloudConsent: true`. Before the first submission per account, a notice names Google Gemini and the unpaid-service terms, with Continue, Cancel/Add Manually and the Privacy Policy.
  - Cancelling sends nothing, and typed Recipes never use AI.
  - The Privacy Policy, under "Paste Recipe and external AI processing", says the same.
- **Kept by StayGrubby:** short-burst usage counters only, deleted with the account. Logs carry request ID, stage, status and validation codes, never the Recipe text. A result is saved only when the user taps Save.
- **Google's terms** (Gemini API Additional Terms, effective March 23, 2026, read November 22, 2026):
  - **Unpaid services:** Google may use content and responses to improve its products, and human reviewers may read them. Google warns against sending sensitive or personal information.
  - **Paid services:** not used for product improvement, and logged for a limited period only for abuse prevention and legal requirements.
  - **Compliance blockers (legal review needed):**
    - The terms require API users to be 18 or older, and say the API must not be used for apps likely to be accessed by people under 18.
    - Developers may offer **only paid services** to users in the **EEA, Switzerland and the UK**.

### 3b. Gemini terms: verified reading and options (November 22, 2026; not legal advice)

**What the terms say:**
- **Gemini API** (Additional Terms, effective March 23, 2026, plus Google APIs ToS):
  - *Age Requirements*: "18 or older to use the APIs" binds the developer, who is an adult, so that part is met. A **separate, unconditional** obligation bars using the Services in an application "likely to be accessed by individuals under the age of 18." Paying doesn't change it. Whether a 13+ App Store app is "likely accessed" by minors is a judgment the terms leave open, but a 13+ rating effectively admits it.
  - *Use Restrictions*: only Paid Services may be used to make an app available to users in the EEA, Switzerland or the UK. The trigger is where the users are. All of those countries are listed as available regions.
  - The terms also say the API is for professional or business purposes, "not for consumer use." The phrase is undefined. A developer-operated server feature inside a consumer app is the developer's use, but that's a point for legal review.
- **Vertex AI** (Google Cloud Service Specific Terms §20, last modified April 2, 2026):
  - §20(d) has the same under-18 restriction.
  - No paid-only or regional end-user rule.
  - §18: no training on customer data without permission.

**Can the free tier comply?**
Only if all of the following hold:
1. The app is **not likely accessed by under-18s**, in practice an **18+ age rating**.
2. **No users in the EEA, UK or Switzerland** can use Paste Recipe. Either exclude those App Store territories, or switch Paste Recipe off there.
3. Google's product-improvement use and human review stay disclosed, which they already are, and labelled (§3).

The public TestFlight link has no age or region limit today. External testers who are under 18 or in those regions are an exposure now. Decide whether to limit the link or tell testers.

*Superseded the same day:* the owner first chose option 3 below (18+, unpaid tier, EEA/UK/Switzerland excluded), then decided on **global availability with all features, no 18+ rating solely for Gemini, and free AI for users** (§3c).

**Recommendation (keeps the feature):**
1. **Rate the app 18+.** That addresses the one restriction every Google option shares. It's a cooking app, so the reach cost is small. Confirm with legal advice.
2. **Move to the paid Gemini API** by enabling billing on the existing project. It needs no code change, has no regional limits, and stops Google using the text. It needs billing approval under AGENTS.md. At flash-lite pricing, for short bounded requests, the expected cost is low. Vertex AI is equivalent but needs a server change.
3. If billing waits, the free tier needs (1) plus excluding EEA/UK/Switzerland territories.
4. Option to check with legal: limit only Paste Recipe to adults with Apple's Declared Age Range, instead of rating the whole app 18+. The terms restrict the *application*, so this may not be enough.

**Smallest safe change if Paste Recipe must be disabled:**
- **Server, immediately, covers every installed build:** remove the `STAYGRUBBY_GEMINI_API_KEY` secret. `recipe-import` then returns `not_configured`, the app keeps the pasted text, and Add Manually works. Users who tap Paste Recipe see "Recipe formatting isn't configured yet," so it's safe but rough.
- **App, next build:**
  - Hide the single entry point, the **Paste Recipe** button in `AddRecipeFlow.sourceButtons`, behind a server flag such as `recipe_paste_ai`. Like other flags it's off until enabled, so it can be turned back on where compliant.
  - Add Manually, Recipe editing and ingredient parsing are unaffected, since that parsing happens on the device.
  - The Privacy Policy and labels can keep the Gemini text, or drop it when it's off for everyone.
- Neither change touches data or ranking.

### 3c. Global availability review (November 23, 2026; research only, not legal advice)

**Owner final decision for the current launch (November 23, 2026):** keep Gemini exactly as implemented (unpaid tier, existing consent notice), make the app available in **all** App Store regions including the EU, UK and Switzerland, and set the minimum age to **18** (age rating; since November 24 stated in the Privacy Policy and Community Guidelines, with no custom Terms; §0). Alternative providers are not to be revisited unless the owner asks. The research below is kept as the record. Recorded residual point: Google's Use Restrictions allow only Paid Services when an app is made available to EEA, Swiss or UK users; the unpaid tier in those regions is an owner-accepted risk.

**Owner requirements:** available worldwide including the EEA, UK and Switzerland; Paste Recipe everywhere; AI free for users; no 18+ rating only to satisfy the provider; avoid paid billing if a compliant free option exists.

**Gemini cannot meet them, on any Google option.** Gemini API Additional Terms (effective March 23, 2026, now at aistudio.google.com/docs/terms): *Age Requirements* bar any API Client "likely to be accessed by individuals under the age of 18", with no paid/unpaid exception; *Use Restrictions* allow only Paid Services for apps made available to EEA, Swiss or UK users, and say the API is for professional or business purposes, "not for consumer use". Vertex AI (Service Specific Terms §20(d), modified April 2, 2026) has the same under-18 bar. A 13+ app is likely accessed by minors, so billing alone does not fix it.

**No compliant free option was found.** Gemini's unpaid tier is the only free production API among those reviewed, and it fails both the age and the EEA/UK/CH rules. Mistral's and OpenAI's free plans are consumer chat, not production APIs.

| Provider (cheapest suitable model) | Under-18 users | EEA/UK/CH | Training on API data | Price per 1M tokens (in / out) | Est. per Paste Recipe* |
| --- | --- | --- | --- | --- | --- |
| Google Gemini 3.5 Flash-Lite, paid | **Prohibited** (all tiers, Vertex too) | Paid only | No (paid) | $0.30 / $2.50 | ~$0.007 |
| **Anthropic Claude Haiku 5.5** | Allowed with safeguards (Usage Policy + "organizations serving minors" guidance) | Supported (Supported Regions Policy, effective Nov 12, 2026) | No by default | $0.10 / $0.50 | **~$0.002** |
| OpenAI GPT-6 Luna | Requires parent/guardian consent (Services Agreement §3.3) | Not confirmed | No by default | $0.10 / $0.50 | ~$0.002 |
| Mistral (Small) | Requires "legally adequate consent" (Commercial Terms §2.2(c)) | GDPR processor; consumer EU terms not read | Opt-out | Not confirmed | — |

\*Assumes about 6,000 input tokens (instructions, schema, up to 12,000 pasted characters) and 2,000 output tokens. At 1,000 imports a month ≈ $2; at 10,000 ≈ $16–20. Reviewed provider prices are list prices on November 23, 2026; confirm before enabling billing.

**Recommendation:** replace Gemini with **Anthropic Claude Haiku 5.5** behind the existing `recipe-import` Edge Function, keep the app 13+ and global, and keep Paste Recipe free to users (StayGrubby pays roughly $0.002 per import; existing burst limits cap abuse). It is the cheapest option found that permits teen users without parental consent, serves the EEA/UK/CH, and does not train on the text. OpenAI is equal on price but requires parental consent for minors and its country list was not confirmed. *Disclosure: this assessment was written by Claude, an Anthropic model; the comparison rests on each provider's published terms and the owner may want independent legal review.*

**Anthropic compliance requirements (minors guidance):** tell users they are interacting with an AI system (the Paste Recipe consent notice already does, once it names the new provider); keep content safeguards (output is a structured, user-reviewed Recipe draft with server validation; nothing is published automatically); restrict access to intended users (App Store 13+ rating plus Terms minimum age); comply with child-safety and privacy law and state that compliance on the website; Anthropic may audit.

**What changes (each needs owner approval; none started):**
1. **Provider account and billing** (Anthropic API key as a Supabase secret). Paid, so it needs explicit billing approval under AGENTS.md.
2. **Edge Function adapter** in `supabase/functions/recipe-import/handler.ts`: swap the Gemini request/response for the Anthropic Messages API with the same instructions and JSON schema; keep validation, limits and graceful fallback. Deno tests updated. Function deployment needs approval.
3. **Quality re-acceptance:** run the existing Recipe Creator live regression on the new model and get owner acceptance (the Gemini path is the owner-accepted standard; AGENTS.md).
4. **App build 1.0 (10):** the consent notice currently names Google Gemini and its unpaid-data terms (`RecipeImportView`), and build 1.0 (9) contains that text. Change it to name the new provider (or a server-supplied provider name). Submission should use 1.0 (10).
5. **Privacy Policy** "Paste Recipe and external AI processing" section and App Store privacy labels (drop *Other Purposes*). Published text: owner approval.
6. Terms: minimum age 13 with parental-permission wording, provider named.

**Launch impact:** about 1–2 working days of implementation and tests plus owner quality acceptance; no data migration, ranking or schema change.

**If the owner prefers no provider change:** Gemini stays compliant only with an 18+ rating and either paid billing (global) or excluded EEA/UK/CH territories (§3b). Both conflict with the stated requirements.

## 4. Age-rating questionnaire recommendation

| Question area | Suggested answer | Why |
| --- | --- | --- |
| User-generated content | **Yes** | Posts, photos, comments, Recipes |
| Messaging / chat | **Yes** if comments count, otherwise No | Comments on posts between Sous Chefs; there are no direct messages. Owner confirms against the current wording. |
| Unrestricted web access | No | Links go only to staygrubby.com pages |
| Violence, sexual content, profanity, horror, gambling, contests | None | Not present in app-authored content |
| Alcohol / tobacco / drugs | None (or Infrequent/Mild if counting wine in example Recipes) | App-authored content has none; user Recipes fall under user-generated content |
| Medical / treatment information | None | Allergens are informational only, not medical advice (Community Guidelines say so) |

The questionnaire gave **13+** when entered on December 30. **Final: 18+** (owner, November 23; reconfirmed December 30), because Google's Gemini terms bar apps likely to be accessed by under-18s (§3a, §3c).

## 5. Reviewer sign-in with their own Apple ID: risks

1. **Report/Block can't be found (highest risk, Guideline 1.2).** A brand-new reviewer account has no Sous Chefs, so The Pass is empty, and posts, comments and Block can't be reached. Report on own content isn't offered. The reviewer may not find the safeguards. Options, owner's choice:
   - (a) **Screen recording in the review notes** showing Report and Block on a second account. No app change. Recommended.
   - (b) A dedicated reviewer test account set up as a Sous Chef with sample posts. Sign in with Apple can't share a login, so this means sending the reviewer a Sous Chef request from a staff account, which would need their username after sign-in. That's impractical.
   - (c) Seeded demo content for review accounts. That's a feature; not recommended now.
2. **Scores look "missing."** Scores unlock after 10 ranked cooks, so a reviewer ranking 2–3 Dishes sees order but no numbers. The unlock banner explains it; the notes mention it.
3. **Required kitchen setup (Guideline 5.1.1(v)).** New accounts must enter a name and @username before using the app. The username is needed for Sous Chefs. The name accepts a nickname, and nothing else personal is required. This is a low risk, and the notes explain it. If it's ever flagged, the fallback is making setup skippable until first sharing. That's a product change, owner decision.
4. **Paste Recipe quota.** On the unbilled Gemini project, a reviewer could hit a quota. The app already falls back to manual entry with a friendly cooldown (AGENTS.md). Typed Recipes always work.
5. **Feature flags.** Dish Variations and Recipe recovery are enabled for audience `everyone`, so reviewers get the same features as testers. `legal_terms` stays off for launch (§0).
6. **Account deletion and sign-out** are reachable without content; nothing blocks them.

## 5a. App Review demonstration plan (safe test data)

Goal: one short screen recording, under 2 minutes, attached in App Review notes. It shows Report Post, Report Comment, Report Recipe, Block account and account deletion. No real user's content appears.

**Recommended: TestFlight build with two disposable accounts.**
1. **Accounts.** Create two disposable Apple IDs, A and B, not used by real people. Sign in to TestFlight build 8 on two devices, or sign out and in on one. Set them up as `review_a` and `review_b`, private.
2. **Sous Chefs.** A sends B a Sous Chef request (Find Sous Chefs → @review_b), and B accepts under Requests.
3. **Content.** B ranks one throwaway cook, shares it to The Pass with a short neutral caption, and attaches a typed throwaway Recipe shared with Sous Chefs. B also comments on its own post.
4. **Record on A, with iOS screen recording:**
   - The Pass → B's post → ⋯ → **Report post** → choose a reason → Send.
   - Open the comment → ⋯ → **Report comment** → Send.
   - Open the attached Recipe → ⋯ → **Report Recipe** → Send.
   - B's post → ⋯ → **Block** → **Block Person**. B's content disappears. Also show My Kitchen › Sous Chefs → Blocked Accounts.
   - My Kitchen → Settings → Account & Sync → **Delete account…** → confirm → Apple re-authorization → back at the welcome screen.
5. **Cleanup:**
   - Delete account B in the app too.
   - Dismiss the three test reports in Settings → Moderation (after `staff_moderation` is on), which records them in the audit.
   - Production writes are limited to these two disposable accounts and their deletion. Nothing touches real users' data.

**Fallback, no production writes:** record the same steps in a Debug simulator review store (`--social-review-ready --social-review-feed`), which has fixture Sous Chefs and posts. Account deletion can't be shown there because it needs real Sign in with Apple, so pair it with a still of the Delete account flow. Debug builds show a Developer Tools section, so stay out of Settings while recording.

## 6. Final App Store Connect checklist — build 1.0 (9)

Status November 23, 2026: archive **StayGrubby 1.0 (9)** is in Xcode Organizer (`~/Library/Developer/Xcode/Archives/2026-11-23`), built from `main`-equivalent app code with the moderation interface and corrected privacy manifest. Release checks pass (no preview/developer tools/test fixtures; manifest CA92.1/E174.1/C617.1, no tracking; Sign in with Apple and `applinks:staygrubby.com` entitlements; `ITSAppUsesNonExemptEncryption` false; iOS 17.0; iPhone only). A local App Store Connect export signed by Apple Distribution succeeded. **Uploaded November 23** (owner-approved); not submitted for review or released. 1.0 (9) is the submission build (Gemini unchanged).

| Area | Entry | Status |
| --- | --- | --- |
| App Information | Name StayGrubby; subtitle (≤30 chars) e.g. "Rank what you cook"; category **Food & Drink** (secondary optional: Lifestyle); content rights: contains third-party content **Yes** (user-generated) | Owner enters |
| URLs | Privacy Policy `https://staygrubby.com/privacy` (live); Support `https://staygrubby.com/support` (live); Marketing `https://staygrubby.com` | Ready |
| License agreement | Apple standard EULA (App Store Connect default; no custom EULA or Terms) | Final (owner, November 24) |
| Age rating | **18+** (owner, November 23). Answer §4 truthfully; if the questionnaire computes a lower tier, use App Store Connect's option to choose a higher rating (confirm the control when entering). | Owner enters |
| App Privacy | §3 table **plus Other Purposes on User Content › Other User Content** (unpaid Gemini); Tracking No | Owner enters |
| Export compliance | Uses only exempt encryption (HTTPS); `ITSAppUsesNonExemptEncryption = false` is in the build | Ready |
| Pricing and availability | Free; all territories except **China mainland** (generative AI needs a government assessment there), including the EU, UK and Switzerland. Entered December 30 | Saved; EU trader status is the owner's |
| Screenshots | iPhone 6.9" portrait 1320×2868. **Draft set captured November 23** in `AppStoreDrafts/` (local, git-ignored): Grub Rank, The Pass, Food Bible, Recipe, from the isolated `--development-persona` kitchen (fictional cook and Sous Chefs; Debug build, no production data). The persona has no food photos, so images show the StayGrubby placeholder: final screenshots need owner-supplied food photos (no fabricated imagery) and a This-or-That frame. **Branded frames (December 18):** `Marketing/stay-grubby/` renders six 1320×2868 designs (feature headline, a #stayGRUBBY line, the app in a device): drop the real captures into `Marketing/stay-grubby/screens/` and re-render | Owner photos needed |
| Promotional text / description / keywords | §6a | Drafted; owner pastes |
| App Review information | Notes §2; attach the Report/Block recording (draft `AppStoreDrafts/report-block-demo.mp4`, about 40 s on the fixture kitchen: Report post → Send → Report sent; Block account → confirm → posts removed; the §5a two-account TestFlight recording remains the stronger option and also shows account deletion); contact name, phone, email; sign-in: "Sign in with Apple — use your own Apple ID" (no demo credentials) | Recording pending |
| Version release | Manual release after approval recommended | Owner choice |

## 6a. Metadata drafts (November 24, 2026; owner reviews and pastes)

Lengths checked against App Store Connect limits. No health, allergen or nutrition claims.

| Field | Draft | Limit |
| --- | --- | --- |
| Name | StayGrubby | 18 / 30 |
| Subtitle | Rank what you cook | 18 / 30 |
| Promotional text | Rank everything you cook with quick this-or-that picks. Keep the Recipes worth making again, and share your best cooks with your Sous Chefs. | 140 / 170 |
| Keywords | cooking journal,recipe,recipes,home cook,food diary,meal log,ranking,rank,cook,dish,kitchen,foodie | 98 / 100 bytes |
| Primary category | Food & Drink (secondary optional: Lifestyle) | — |
| Copyright | 2026 StayGrubby (owner may use the legal holder's name) | — |
| Support URL | https://staygrubby.com/support | live |
| Marketing URL | https://staygrubby.com | live |
| Privacy Policy URL | https://staygrubby.com/privacy | live, November 24; wording refresh effective December 11 |
| What's New | Not shown for a first version | — |

**Description** (1318 / 4000; updated December 28 for Tag a Sous Chef):

```text
StayGrubby is a cooking journal that ranks what you make.

RANK WHAT YOU COOK
Log a cook, say how it went, then pick between two things you made. No stars, no sliders: quick this-or-that picks build your Grub Rank, and your top three are your Signature Dishes. Scores unlock once you have ranked ten cooks.

EVERY COOK IN ONE PLACE
Each Dish keeps every time you made it, with photos, notes and the date. Cook Again to log the next one and see whether it beat the last.

RECIPES
Keep the Recipes worth making again, right in Grub Rank. Paste a Recipe while you rank a Dish and StayGrubby formats it into ingredients and steps you can edit anytime, or type it yourself. Adjust servings and keep its history.

THE PASS
Post a cook to The Pass for your Sous Chefs, the friends you choose. They can give Hands and comment, and anyone you cooked with can be tagged so they can rank the same Dish in a tap. Choose Public or Sous Chefs only for what you share; your Grub Rank, notes and unshared cooks always stay private.

SAFE BY DESIGN
Report and block from any post, comment, shared Recipe or profile. Reports are reviewed by the StayGrubby team.

StayGrubby is for people 18 and older. Sign in with Apple.
Privacy Policy: https://staygrubby.com/privacy
Community Guidelines: https://staygrubby.com/community-guidelines
```

**App Review information:** notes are §2 (paste the quoted block; it links the Community Guidelines). Sign-in: "Sign in with Apple — please use your own Apple ID"; no demo credentials. Attach the Report/Block recording (§5a; draft `AppStoreDrafts/report-block-demo.mp4`). Contact name, phone and email: owner enters.

## 7. Activation order (each step needs explicit owner approval)

1. ✅ **Done November 23** — **Enroll `@grubwithguy` as sole admin.** Account `79237ea0-…87e` verified read-only (active since October 13, one sign-in link, unique username, no staff yet). Run Codex's `enroll_initial_admin.sql` with the ID pinned (prepared privately; the only change is the pin line). Verify exactly one admin and one audit row; counts unchanged. Harmless before the build: no flag, no UI.
2. ✅ **Done November 23 (uploaded, not submitted)** — **Upload build 1.0 (9)** (internal TestFlight availability is automatic; no external release needed) and install it on the owner's iPhone.
3. ✅ **Done November 24** — **Enable `staff_moderation`** with Codex's `enable_staff_interface.sql` (aborts unless only the pinned owner is enrolled). Only staff receive the flag. Owner checks My Kitchen › Settings › Staff › Moderation (empty queue today). Rollback: set only that flag's `enabled` to false.
4. ✅ **Done November 24** — **Privacy correction and Community Guidelines published** (`889d131`); live-link gate passed, `/terms` stays unpublished.
5. **App Store submission** of 1.0 (9) once §6 entries and the review recording are complete. `legal_terms` stays off (§0).

## 8. Owner decisions

1. **AI and age — FINAL (owner, November 23):** keep Gemini as implemented (unpaid), all App Store regions, minimum age 18 in the Terms (§3c). Submit build 1.0 (9); no provider, billing, consent or app change.
2. **Legal scope — FINAL (owner, November 24):** bare minimum (§0). Privacy correction and Community Guidelines approved and published November 24.
3. **EULA — FINAL:** Apple's standard EULA.
4. Privacy labels as above. While on the unpaid tier, add Other Purposes for Other User Content because of Google's product-improvement use (§3).
5. Age-rating answers (§4), especially the messaging question.
6. Reviewer demonstration (§5a): two disposable TestFlight accounts recommended, with the fixture recording as fallback.
7. Who handles reports, and response times (open in V1_RELEASE_GATE).
8. **Privacy Policy correction, December 19 (pending owner approval):** the Recipe box section now says the formatted Recipe is saved to the new Dish automatically and starts shared under the Public setting; Create with AI still saves only on Save; Food Bible wording replaced. Publishing happens when the change merges to `main`.
