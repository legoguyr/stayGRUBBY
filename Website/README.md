# StayGrubby public website and sharing links

**Current website/Cloudflare specification — reconciled November 7, 2026.** System context: [architecture — sharing, links and the website](../STAYGRUBBY_ARCHITECTURE.md#sharing-links-and-the-website).

> **Rule: assets-only publishing is NOT a valid StayGrubby production deployment.** Every production publish must ship the link Worker together with the assets and pass the live link gate. An assets-only publish keeps Home, Privacy and the static AASA file working while `/beta` and every post, Recipe and profile fallback return empty 404s — it has happened three times (November 4, November 5, November 7).

The existing Cloudflare Worker `staygrubby` serves `staygrubby.com` in account `a53a5efe17232f5b9d3e5cd62cceba15`. Do not create another website, change DNS/email, or add a public Recipe/feed browser. The November 2 Next-Version cycle explicitly reopened the contained app-link dependency; the historical assets-only/profile-only restriction is superseded for this router.

## Single-page redesign direction

Owner direction, November 22, 2026: one visual, mobile-first landing page — Hero, Cook/Rank/Remember/Share, a short feature showcase, Download CTA and minimal Privacy/Terms/Support footer. Claude owns the frontend after Build 7. Preserve the existing `/beta` address and private app-link utilities; no CMS, email signup or extra marketing pages. Use real approved screenshots/photography and the official wordmark. Codex's [technical preflight and handoff](REDESIGN_HANDOFF.md) records the infrastructure audit, download configuration and launch gaps it found before implementation. The implemented page is described in [Website V2](#website-v2-single-page-homepage).

## Architecture

`link-worker.mjs` is a small stateless request handler over the existing static assets. Its only application data is the public link preview below; it holds no key, renders no private metadata, sets no cookies, runs no browser JavaScript and accepts only GET/HEAD. Ordinary pages/assets remain static. `association.json` is the shared AASA source for the build and handler. The app ID is `5DSB36G7LZ.com.guyrettig.StayGrubby`.

| Generated HTTPS pointer | Native destination after authentication and authorization |
| --- | --- |
| `/@username` (also ordinary `%40` escaping) | Current discoverable Kitchen; own Kitchen selects the actual My Kitchen tab |
| `/p/<post UUID>` | Current authorized cooking post |
| `/r/<Recipe UUID>` | Current authorized Recipe |
| `/p/<post UUID>/recipe` | The immutable Recipe revision deliberately attached to that post |

These links confer no access. Invalid/deleted/private/blocked destinations show an unavailable state; the web page body is the same generic fallback for every syntactically valid pointer. Only the [link preview](#link-previews-december-30-2026) differs, and only for Public items. No credentials, signatures, account identifiers, personal notes or content appear in URLs. Profile usernames retain the existing anti-recycling route rules; UUID pointers remain stable across content edits. No redirect parameters or arbitrary destinations are supported.

Dish/cook and Signature Dishes native exports remain approved branded images, with no private cook/ranking URL. Published cooking posts can separately share their authorized post pointer. Export colors/layouts and unlock rules are unchanged.

## Link previews (December 30, 2026)

Owner request (Guy): a shared link's preview should say what the food is and show its photo with #stayGRUBBY on it, instead of "Open in StayGrubby". He chose **name and photo, Public items only**, knowing that anyone holding the link sees them without an account.

| Link | Title | Picture |
| --- | --- | --- |
| Public post | Dish name ("Shakshuka") | Photo card |
| Public Recipe, or a post's Recipe | Name plus "Recipe", never doubled | Photo card from the Recipe's photo, else its public post's photo |
| Public item without a shared photo | As above | Brand card (`media/brand/link-preview.png`) |
| Kitchen | "@username on #stayGRUBBY" (no lookup) | Brand card |
| Sous Chefs only, private, hidden, deleted, unknown, or lookup failed | "Shared on #stayGRUBBY" | Brand card |

- The Worker asks the `link-preview` Edge Function for the title (4 s limit) and serves the card at `/preview/<p|r|c>/<uuid>.jpg` (9 s limit). `c` is a post's Recipe. `/preview/*` is outside the AASA paths, so it never opens the app. HEAD requests do no lookup.
- What is public is decided only in the database (`link_preview` migration); the Worker and function hold no rule of their own.
- Found answers are cached five minutes and misses never, so a link sent right after posting works. Messages, Instagram and others keep the copy they loaded; an old link in an old chat may keep its old preview.
- The card is drawn in `supabase/functions/link-preview/card.ts` with `jpeg-js` (no image service, no cost). Its wordmark is the official artwork's outline, stored compressed in `wordmark.ts`.
- Tests: `Website/test_links.mjs`, `Backend/tests/link-preview.test.mjs`, `deno test --allow-read` in the function folder. The live gate checks the brand preview on unknown items.
- No app change: the app shares plain URLs.

## Confirmed failure and correction

The old `/@* → /kitchen.html` rewrite interacted with default HTML canonicalization: the live profile URL redirected to `/kitchen`, which redirected to itself. Privacy/Support suffered the same loop. It also discarded the intended profile. Native parsing rejected `%40` and supported no post/Recipe routes. Entitlements and profile AASA identity already existed; missing entitlements were not the proven cause.

The handler now returns direct 200 fallbacks retaining the validated destination, and direct JSON AASA at both `/.well-known/apple-app-site-association` and `/apple-app-site-association`. `html_handling=none`, empty `_redirects` and explicit Worker-first paths prevent the loop. The fallback offers a user-initiated `staygrubby://open/...` button, registered by the native Info.plist. There is no automatic app-open loop.

Without the app, the website offers the App Store download, explains privacy, and keeps Support/Privacy available. `distribution.json` holds the verified Apple acquisition URL. iOS Universal Links depend on installation/provisioning, Apple association caching and the recipient's browser preference. Same-domain Safari navigation may stay in Safari; use the explicit Open button or long-press from Messages/Mail.

## Branded copy refresh (December 11, 2026)

**Owner-approved and deployed December 11, 2026:** merge `d0b5060` ([PR 1](https://github.com/legoguyr/stayGRUBBY/pull/1)); the Workers Build (`deploy-production.sh`, including the live gate) passed as Worker version `98de12c0-3429-4457-96e6-0482012219b8`. The owner tried an Apple-style V3 redesign and preferred V2, so the V2 layout and styles stay. Owner direction: more branded "___ it." taglines and #stayGRUBBY voice.

- Hero eyebrow "Cook it. Rank it. Grub it."; lede ends "Pass the best to your Sous Chefs."
- How It Works is "How to stay grubby": Cook it. / Rank it. / Save it. / Pass it. ("Want to share your Dish? Post it to The Pass for your Sous Chefs to see.")
- Features title "Your kitchen. Your rank. Your grub."; The Pass feature is "Post it. Pass it. Get Hands." and ends with #stayGRUBBY; the Download band carries a #stayGRUBBY eyebrow.
- The homepage header (with the Join/Download pill) is sticky, solid white. Footer links are unchanged: Privacy Policy, Community Guidelines, Support.
- **Real media and layout (owner direction, December 11: base it on the live V2 page, normal-size photos side by side with the app, half the row visuals and half text, no callouts, one illustration note).** The story is: rank your food, find out what you cook best, share it with your Sous Chefs (never "palate" or "specialty"). Features: Grub Rank, Recipes, One Recipe box and The Pass since December 18 ([current copy](#current-feature-copy-december-18-2026); Food Bible and Paste Recipe before that); no My Kitchen section, owner decision. Each feature row is half text, half a cream panel holding an owner Dish photo beside the app, mirrored on alternate rows; phones keep the pair side by side. Pairs: lamb chops + This-or-that (hero, on red), duck + Grub Rank, pasta alla Norma + Recipes, French onion soup + the Recipe box, chimichurri ribeye sandwich + The Pass. App cards use his real Dish names but invent no scores or dates. There are no per-card captions: one note under the features says the app screens are illustrative previews and the photos are real cooks, and it disappears once every screenshot slot (`hero-screen`, `rank-screen`, `recipe-screen`, `paste-screen`, `pass-screen`) is supplied. Motion (supported browsers, off under Reduce Motion): photo rises, then the app lifts in. `prepare_media.py slot` applies camera rotation, centre-crops photos to 4:5 and drops all EXIF/GPS. The photos live in private app Storage, so the owner supplies them; never pull them with a privileged key.

## Current homepage (January 1, 2027, friends first)

Owner request, January 1, 2027: refresh the page with the social campaign's friends-first message and feature set; keep the look, stay minimal, static, simple still pictures, no video and no ticker. Supersedes the December 30 story, rows and lines below. The launch switch, CSP, badge rules and the 1 MB budget are unchanged.

- **Headline.** "Cook what your friends cook." The hero shows two real screens, staggered: The Pass, then Which tastes better?
- **Three features only** (owner, same day: "just minimal for this to quickly showcase a few key features"): cook the same things as friends (The Pass, with the Tag a Sous Chef line) → share Recipes easily (Recipes) → compare rankings (Grub Rank). Those three ideas are the owner’s (January 1, 2027). Do not add a row; replace one.
- **Rows.** Half explanation, half picture (photo + app), mirrored on the middle row, side by side from 480 px wide (only phones stack); panels alternate logo red and cream. He tried and rejected full-width stacking panels.
- **Static.** No scroll or load animation. Only the rotating line moves, and `test_site.py` checks that.
- **Rotating line.** The Download box's lead-in before the fixed #stayGRUBBY stays (owner: "i liked the changing names on the bottom") and now has 12 lines. Changing the count means changing the delays and keyframes in `site.css`; a test checks it. Rolling ticker bands stay banned.
- **Honest limit.** A tagged friend ranks the Dish in their own Grub Rank. Their score shows only if they post it, so the page says "Post your score and compare".
- **Screens** are the App Store set in `Marketing/stay-grubby/screens/` (`store-*`). Still drawn, each replaceable with `prepare_media.py slot`: `remake-screen`.

## Homepage of December 30, 2026 (superseded January 1, 2027)

Owner request, December 30, 2026: bring the site up to the app as it is now, with feature showcases and pictures (no videos); modernize, not redesign. Same V2 layout (half text, half Dish photo + app, mirrored rows), launch switch, CSP and motion rules. Supersedes the December 18 feature list below.

- **Real screenshots.** `hero-screen` (Which tastes better? duck or ribeye), `rank-screen` (Grub Rank, Dishes view) and `recipe-screen` (Pasta alla Norma scaled to 8 servings) are the owner's own iPhone screens from `Marketing/stay-grubby/screens/` (`versus`, `rank5`, `crowd`), already vetted for the social kit (no other people, no private notes).
- **Story.** Leads with cooking with friends: make what your friend made, see how it ranks for each of you, share Recipes. The ranking question is "Which tastes better?". Lede: "Cook with your friends, rank what tastes better and share the Recipes. Find out what you make best."
- **Rows.** Grub Rank (duck, real screen) → **Cook together** (short rib; drawn tag Ticket "Chef Guy tagged you in Braised Short Rib · Rank It", from the Sous Chef's side so only the owner's name shows) → The Pass (tandoori; drawn post with Make My Version | View Recipe, credit and Sous Remakes) → Recipes "Your kitchen, not a test kitchen." (Norma, real screen) → One Recipe box (bolognese; drawn, the owner's simple tomato sauce typed then formatted). New slot `tag-screen`; photo slots `dish-short-rib`, `dish-tandoori`, `dish-bolognese` (from `Marketing/real-cooking/photos/`); `dish-ribeye` and `dish-onion-soup` retired.
- **Lines.** Steps, features and section lines use the shared `feature` lines (owner, December 29: feature lines over food suggestions); the hero keeps "Fridge empty? Time to #stayGRUBBY" and the Download box rotation is unchanged.
- **Illustration note** now names exactly which rows are still drawn and disappears when every slot is a screenshot (`test_site.py` checks it). Drop the missing screenshots in with `prepare_media.py slot tag-screen|pass-screen|paste-screen <file>`.
- Share-link previews (`social-card`, `link-worker.mjs`) are owned by the separate share-preview work and were not touched.

## Current feature copy (December 18, 2026, superseded December 30)

Owner request, December 18, 2026: the homepage tracks the app's current features. Layout, photos, motion and the launch switch are unchanged; only copy and the illustrative cards moved.

- **Steps.** Cook it mentions the cook date filling in from the photo; Save it is the one Recipe box ("Paste or type the Recipe any way you like. We'll format it and keep it in Grub Rank."); Pass it adds sharing a link with anyone on StayGrubby.
- **Features.** Grub Rank (the card shows the Dishes · All Cooks · Recipes selector; copy mentions cuisine filtering) → **Recipes** (replaces Food Bible, which folded into Grub Rank on December 16; a Dish can sit under more than one cuisine) → **One Recipe box** (replaces Paste Recipe: one box while ranking, formatted in the background with the steps in an efficient cooking order) → The Pass (shared posts and Recipes are public by default for anyone signed in to StayGrubby; The Pass itself stays Sous Chefs).
- `test_site.py` asserts the new terms and that "Food Bible" never appears on the homepage. The `recipe-screen` and `paste-screen` slot descriptions in `media/media.json` now ask for Recipes-in-Grub-Rank and Recipe-box screenshots.

## #stayGRUBBY lines (December 18, 2026)

Owner direction, December 18, 2026: use #stayGRUBBY all over, like the endless lines on the back of a delivery truck. **The brand tag never changes.** Each line is a short phrase that lands on exactly `#stayGRUBBY`. The owner rejected #stay___ word swaps (#staySAUCY) and then the rolling ticker bands the same day; never bring either back.

- **One shared source.** Every line lives in [`Marketing/stay-grubby-lines.json`](../Marketing/stay-grubby-lines.json): `short` ("Lick the spoon.", "Garlic.", "Wash up later."), `problem` ("Fridge empty? Time to", "Long day? Cook it off.") `feature` (December 29: lines that show what the app does, such as "Made it twice? Rank both cooks." and "Cooked with a friend? Tag a Sous Chef."; `home.known()` accepts them) and `dish` (lead + Dish, the tag mid-sentence: "Don’t know what’s for dinner? How about #stayGRUBBY with linguine puttanesca."). Social posts and App Store captions reuse the same file. Mix about 40% short and 60% problem, feature or Dish; the owner prefers feature lines over food suggestions (December 29).
- **Where they sit (static copy).** Under the hero CTA (fridge line), under How to stay grubby and under the features title (puttanesca), one per step and one per feature (the Recipes and Recipe box rows name the Dish in their photo: pasta alla Norma, French onion soup), the footer (Wash up later.), Support (Need a hand?) and the 404 (Lost? Still). `home.stay()` refuses any line that is not in the shared file.
- **The one moving piece.** The red Download box keeps its rotating lead-in before a fixed #stayGRUBBY ([current list](#current-homepage-january-1-2027-friends-first)). CSS only and opt-in; screen readers and Reduce Motion get the first line.
- No JavaScript and no inline `style` attributes (CSP `style-src 'self'`). `test_stay_grubby_lines_never_alter_the_brand_tag` checks the tag on every page, that every rendered line comes from the shared file and that no ticker remains.

## App Store launch switch

**Flipped January 1, 2027:** the app is live at https://apps.apple.com/us/app/staygrubby/id6822883725 and `Website/distribution.json` holds that listing. The file stays the single switch for every download link; merging a change to `main` deploys it (the Workers Build runs `deploy-production.sh` and its live gate). An App Store URL there:

- puts Apple's official **Download on the App Store** badge in the hero, changes the closing red button to "Download on the App Store" (note "Free for iPhone") and the sticky header pill to "Get the app";
- changes `/beta` and every shared-link fallback to "Your cooking. Your taste." with the same badge;
- adds Apple's trademark credit line to the footer of every page that shows the badge;
- adds Safari's Smart App Banner (`<meta name="apple-itunes-app" content="app-id=…">`) to the homepage and the fallbacks;
- removes every TestFlight and beta mention. `test_app_store_launch_flip_removes_every_beta_mention` and the matching Worker test prove it, and the live gate fails if beta wording returns.

`build.py` and `link-worker.mjs` accept the same URL patterns, so a URL the build accepts can never silently drop the Worker's button. The static `kitchen.html` copy is store-neutral ("Get the app" links home) and needs no change.

**Apple badge rules (owner request, December 11, 2026).** `Website/media/brand/app-store-badge.svg` is Apple's black US-UK badge, byte-for-byte as served from Apple's [marketing guidelines](https://developer.apple.com/app-store/marketing/guidelines/) (SHA-256 `a26fc5b3…fb99f`); the build copies it unchanged and a test compares the bytes. It is linked only in store mode. Apple requires: never modify, angle or animate the badge; at least 40 px tall on screen (we use 48 px); clear space of a quarter of its height (the `.cta` gap); one badge per layout; and the Apple/App Store trademark credit. That is why only the hero (which never animates) carries it, and the closing section, which rises in on scroll, keeps a text button. The store-mode tests and the live gate check one badge per page plus the credit.

## Website V2 single-page homepage

**Deployed November 22, 2026** (owner-approved, with illustrative feature previews): commit `5395686` via the Workers Builds trigger running `deploy-production.sh` (build `61b8b067`), Worker version `e60de22b-da8d-4909-b4cd-dc45d2569ab2` at 100% with the ASSETS binding; workers.dev and previews stay disabled. The live gate passed (30 GET/HEAD checks), and desktop and 375 px mobile were verified in a browser. The previous full version, `410e31bd-c112-4b62-8d5b-cb92fa19fd28`, is the recovery target; never recover with an assets-only deploy. Known: Cloudflare Web Analytics still injects its beacon on the homepage and the CSP blocks it (no analytics data, no functional impact). `home.py` renders one page: Hero ("Your food, ranked.") → How It Works (Cook / Rank / Remember / Share) → Grub Rank, My Kitchen · Food Bible and The Pass → Download → a minimal footer. The copy and examples come from the owner-approved first-run tutorial (`StayGrubby/Tutorial/`). The shared shell in `build.py` keeps Privacy, Support, `/kitchen` and the Worker fallbacks on the same stylesheet.

- **Brand and design.** The page uses logo red `#F10607` for identity blocks, the app's accessible accent `#CB1015` for text and buttons, and cream `#FAF3EC` and charcoal `#1F1F1F`. Fonts are system fonts only. The official tab glyphs are inlined from the asset catalog. The wordmark is always the official artwork: `prepare_media.py brand` (Pillow, run offline) writes palette-optimized derivatives into `media/brand/`, and `build.py` stays standard-library only. `/assets/wordmark.png` keeps its 1,254 px canvas for the Worker fallbacks but shrinks from 537 KB to about 30 KB.
- **Media slots.** Screenshots, food photos and the link-preview image are listed in `media/media.json`. `python3 Website/prepare_media.py slot <name> <file>` resizes an owner-supplied image into its slot, and the build publishes only slots whose file exists (the allowlist is extended exactly). A missing screenshot falls back to a tutorial example card captioned "Illustrative preview" (never a real user's ranking). A missing photo leaves a text-only step. Nothing on the page is an invented screenshot or a stock image. `python3 Website/build.py` lists the missing slots.
- **Motion and security.** Scroll reveals use CSS scroll-driven animations (`animation-timeline: view()`), only under `prefers-reduced-motion: no-preference` and where the browser supports them. Without support, everything is simply visible. The headline and CTAs never wait on an animation. The page ships no JavaScript, so the CSP and every no-script guarantee are unchanged.
- **Download.** Both homepage CTAs and the header pill render from `distribution.json`: a TestFlight URL gives "Join the Beta" (iPhone beta · via Apple TestFlight), an App Store URL gives "Download on the App Store", and no URL falls back to `/beta`. The live gate checks the homepage CTA against the same configured destination.
- **Local preview.** Run `python3 Website/build.py && node Website/preview.mjs`, then open `http://127.0.0.1:8788/`. The preview runs the real Worker over `public/` with the production `/*` headers. It is never a deployment path.
- **Open before launch.** The owner needs to supply current iPhone screenshots (hero, Grub Rank, My Kitchen/Food Bible, The Pass) from a safe demo account, four owned or licensed 4:5 food photos, a 1200×630 link-preview image and approved Terms of Use. The footer has no Terms link until a canonical Terms document exists; no Terms text was written. Also open: a sitemap and a deliberate decision on Cloudflare Web Analytics and the CSP (see the [handoff](REDESIGN_HANDOFF.md)).

## App acquisition and referral metadata

Since January 1, 2027 every download link goes to the App Store listing in `distribution.json` ([switch](#app-store-launch-switch)). `/beta` stays up for old links and shows the same App Store download page, as do the generic profile, post and Recipe fallbacks. AASA and canonical paths stay unchanged. No public content is fetched.

The optional `?ref=<opaque token>` is 16–64 ASCII letters, digits, underscores or hyphens. A single valid value travels in the explicit Open StayGrubby URL; invalid or duplicate values are ignored. Every other query parameter, such as the `fbclid`, `utm_*` or `igshid` that Facebook, Instagram and other apps append, is ignored and never forwarded, so a shared link keeps working (December 13, 2026; before this, any extra parameter turned the page into "Link unavailable"). The app parser (`AppRoute`) follows the same rule. Apple receives the listing URL alone. After installation, reopen the original shared link to recover the intended destination and any referral metadata. Attribution at signup requires future work.

Worker version `f5164ec8-90ca-44b9-b567-697963dc1f09` shipped beta acquisition with the ASSETS binding and the existing static bytes, including the current Privacy page.

## Source, verification and deployment

**Community Guidelines (published November 24, `889d131`; no custom Terms of Use, owner decision).** Source text is `Legal/CommunityGuidelines.md` (outside the app bundle and outside the build allowlist). Preview locally with `python3 Website/preview_legal.py <folder outside Website/public>`. Publishing is the separate branch `claude/legal-minimum`: it adds `/community-guidelines` to the Worker routes, `run_worker_first`, the allowlist, the footer and the live-link gate, refuses Legal text marked DRAFT or containing `[placeholders]`, and carries the Privacy Policy accuracy corrections. Merge only after owner approval; the merge push deploys. `/terms` is not published, so the `legal_terms` flag stays off.

The canonical policy is `StayGrubby/Legal/PrivacyPolicy.md`, effective December 29, 2026 (a Recipe added from a tag is shared like your other Recipes; earlier revisions December 11, 13, 17, 19, 23, 25 and 28). The December 11 revision (owner-approved) only brings the wording up to current product vocabulary (Sous Chefs, The Pass, Hands, Tickets as in-app notifications, Saved Recipes, Make My Version, Tag a Sous Chef, Sous Remakes, Grub Folders, the Public profile setting); it changes no data practice. `build.py` asserts the effective date, so the hosted page and the app's bundled copy move together; the app picks up the bundled copy in its next build. The policy is bundled offline and rendered completely by `build.py`. Official artwork comes from the app asset catalog.

Run the production entry point from the repository root with an authenticated Wrangler:

```sh
sh Website/deploy-production.sh
```

The script builds the public asset allowlist, runs the local tests and Wrangler dry run, deploys the Worker and assets using `Website/wrangler.jsonc`, then runs `python3 Website/verify_live_links.py`. A production publish is incomplete until the live gate passes. The script retries the gate twice (after 15 and 30 seconds), because Cloudflare can briefly serve the previous version after a deploy. The Cloudflare Git build trigger for `main` must call this same script. An assets-only deploy (including `wrangler deploy --assets` or an assets-only dashboard upload) is invalid even if Home, Privacy and the static AASA file respond. The Worker owns `/beta`, profile, post and Recipe browser fallbacks.

**Git publishes can deploy production.** As verified November 12, Cloudflare Workers Builds watches every path on `main` and successfully ran the canonical full deploy for `61d92ab`. If the current task does not authorize a website publish, hold the push until the owner has paused the trigger or narrowed and verified its watch paths. A narrowed trigger must cover the Worker and build scripts, static website sources, the canonical Privacy Policy and the official artwork used by `build.py`. Absence of a GitHub Actions workflow does not prove there is no deploy trigger.

Use existing authentication. If Wrangler is unavailable during an incident, the authenticated Cloudflare connector can restore a previously verified full version after confirming the active deployment and the target's `fetch` handler and `ASSETS` binding. Run the same live gate immediately and verify the active version afterward. Keep the existing domain, disabled workers.dev/previews and public asset allowlist.

The live gate requires direct, browser-renderable HTML for the beta and shared-link fallbacks, with one `text/html; charset=utf-8` type, `no-store, no-transform`, and no `Content-Disposition` header. It verifies the App Store link on the homepage, `/beta` and the shared-link fallbacks, and that no beta wording remains, along with Privacy, Support, branded 404s and both AASA endpoints. Its 30 GET/HEAD checks validate a deployed version at a point in time. Physical iPhone Safari remains a separate check.

## Deployment incident history

Dated evidence; the rule and procedure above are current.

### November 2 connector deployment

The authenticated connector deployed tested bundle version **e392a755-ffe1-4261-b0f3-f4f39d2bbba4** during this cycle. A first `keep_assets` deployment retained old routing configuration; verification caught it. The routing correction reattached the byte-identical existing asset manifest using a short-lived completion capability internally, and applied the tested routing settings. No capability was printed, persisted or added to the repository; no static asset bytes changed. Source AASA is served by the handler ahead of the retained older asset copy. A normal future Wrangler deployment rebuilds/replaces that asset too. Final configuration verification also caught default workers.dev/preview exposure from the API upload and restored both to false, confirmed by read-back.

### November 4 Stage 3 hosted regression closeout

An assets-only publish displaced the router in hosted version `26be2b2b-ae30-4503-a2d3-a5f117adcbb5`; valid Recipe/post/profile requests returned empty untyped 404s. Repository route tests alone could not detect the missing deployed handler. Stage 3 restored the tested Worker plus the byte-identical existing asset manifest, with ASSETS binding and exact `run_worker_first` settings. Active version is `1de0d408-5934-4614-8acc-71a37b62ba37`; workers.dev and preview URLs remain disabled. Link HTML explicitly uses `Content-Disposition: inline`; malformed app paths get branded HTML 404.

Always deploy with `--config Website/wrangler.jsonc`. Never publish this site as assets-only or substitute `wrangler deploy --assets`: the native URL fallback depends on the Worker. After a deployment run `python3 Website/verify_live_links.py` (22 read-only real GET/HEAD checks) and read back the active router/ASSETS configuration. If normal CLI authentication is unavailable, use only the existing authorized connector; do not change credentials. This guard checks actual hosted HTML/MIME/disposition/no redirects and exact AASA; physical association/Messages/Safari still require owner acceptance. [Stage 3 evidence](../NEXT_RELEASE_STAGE_3_REVIEW.md).

### November 5 Stage 5 hosted regression closeout

The whole-app audit found active assets-only version `a53e89dd-e0fc-4f7c-a8eb-3961e287886d` had again displaced the accepted handler/binding/Worker-first configuration, yielding empty 404s for valid shared pointers. Restored the unchanged router and byte-identical eight-file asset manifest as **`19b93d04-f64d-4aa1-988c-2877aa5d2ac9`**; no static asset bytes, private data, DNS or credentials changed. All 22 actual public GET/HEAD checks pass, with exact AASA, direct inline fallback HTML, Privacy/Support and disabled workers.dev/previews confirmed. Every future website publish must retain the router and pass the live guard; an assets-only publish is not a valid StayGrubby deployment. [Stage 5 evidence](../NEXT_RELEASE_STAGE_5_REVIEW.md).

### November 7 Build 4 production recovery

The active Wrangler deployment `b490cd5c-3d16-4ab8-9843-0d58e542ee53` contained neither a fetch handler nor an asset binding. Home, Privacy and static AASA still responded, while beta and valid shared pointers returned empty 404s. The canonical Wrangler dry run packaged the handler and binding, but the local CLI had no authenticated session. The authenticated Cloudflare connector redeployed the previously verified full version `f5164ec8-90ca-44b9-b567-697963dc1f09` to 100% in deployment `01aaf7a1-7034-4ee0-a64e-4399543644c8`. The Worker's `workers.dev` and preview access were returned to their canonical disabled settings.

All 27 local website tests and 30 hosted GET/HEAD checks passed. Verified direct browser fallbacks and the configured Apple beta invitation, malformed and unknown 404s, headers, both origin AASA endpoints and Apple's association CDN. Home, Privacy, Support, CSS and wordmark matched the canonical build before and after recovery. The production script now requires the live check and rejects deployment overrides.

### November 7 Safari beta follow-up

The Git build trigger subsequently published assets alone using `wrangler deploy --assets`. The active version had no fetch handler or ASSETS binding. Safari-style requests to `/beta` and representative shared links received an empty 404 without a media type or redirect. The earlier checks had passed against the full version before it was replaced. The original iPhone popup itself was not reproduced. The Git trigger now invokes the canonical script and its live gate, and Worker pages omit the optional disposition header.

Wrangler's local session could package the canonical build but could not publish. The authenticated Cloudflare connection deployed that full Worker and its assets as version `92c0dc95-b5dc-4347-a976-350cd920abbe`. The live gate caught a Cloudflare-injected analytics script on the first browser response. `no-transform` prevented injection on the Worker fallbacks without changing zone-wide analytics settings. All 28 local tests and 30 hosted checks passed, including the homepage CTA and the existing Apple invitation. Apple’s association CDN also matched the source.
