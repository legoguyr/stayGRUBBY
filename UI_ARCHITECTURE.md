# StayGrubby UI architecture — current design-system specification

**Canonical current UI truth — reconciled November 7, 2026 at Build 4 (`c09c18e`); UI overhaul Stage A foundation and Stage B browsing/selection added November 7, 2026.** This file states how StayGrubby screens look and behave *now*, the rules every UI change follows, and the queued work for the system-wide UI overhaul. It replaces the former newest-first stack of dated sections, which is preserved verbatim in [UI_ARCHITECTURE_HISTORY.md](UI_ARCHITECTURE_HISTORY.md) as evidence. Product/technical architecture lives in [STAYGRUBBY_ARCHITECTURE.md](STAYGRUBBY_ARCHITECTURE.md); sequencing in the [Master Roadmap](STAYGRUBBY_MASTER_ROADMAP.md); workflow rules in [AGENTS.md](AGENTS.md).

Status words: **Implemented** (in Build 4 source), **Decided** (owner decision not yet implemented), **Planned** (overhaul work), **Known defect** (observed, not yet fixed).

## 1. Principles

**Simple on the surface, powerful underneath** (owner, November 28, 2026; the governing UX principle). StayGrubby should feel effortless to a new user without instructions while keeping every capability:

- **Obvious primary action** on every screen; one clear path for the common case.
- **Fewer taps and screens.** Remove redundant steps and duplicate controls (one Share per object, not an icon plus a button).
- **One vocabulary.** The same idea uses the same words everywhere (e.g. "Cooked 2 times" on Grub Rank and the Cook page; singular/plural counts read naturally).
- **Progressive disclosure.** Essential actions visible; advanced ones in ⋯ menus, Details sheets or secondary sections.
- **Connected features.** Grub Rank, My Kitchen, Food Bible and The Pass are one experience: a Cook links to its Dish's other Cooks, its Recipe and its post; nothing important is reachable only by a detour.
- **Never hide user content.** Every ranked Cook is visible in Grub Rank in its own row (the November 18 one-row-per-Dish view hid repeat Cooks and was reversed November 28).
- **Simplify discovery, not capability.** Do not remove functionality to simplify; larger UX changes with launch risk are proposed with tradeoffs before implementation.

**Content first. Actions second. Explanation only when necessary.**

- Editorial food photography, contemporary restaurant identity, strong type, intentional whitespace, restrained motion and polished native interaction.
- Avoid generic gradients, excessive glass, glowing buttons, generic component-kit appearance, kitschy chef/fork decoration, unnecessary emoji and explanatory copy that restates what a control does.
- Keep text that carries safety, privacy, permission, uncertainty, recovery, provenance or destructive meaning. Remove redundant slogans per screen, never by global string deletion.
- Prefer compact native controls over full-width UI when full-width emphasis is not needed. One primary action per screen region.
- **Reuse Before Reinvention** (AGENTS.md): before creating a picker, selector, sheet, menu, search/filter/sort control, card, editor, photo treatment, score treatment, content state or toolbar, inspect accepted equivalents. Prefer direct reuse → generalize → shared component → unique implementation only for genuinely different behavior. Location alone never justifies a different control.

## 2. Platform requirements (Implemented, mandatory)

- iPhone, **upright portrait only** (single `UIInterfaceOrientationPortrait` value in Debug and Release; no per-screen orientation code). No iPad work.
- iOS 17.0 minimum. `sgIndependentToolbarBackground` applies the glass toolbar treatment only on iOS 26+; iOS 17–18 use native toolbar appearance.
- Light and dark appearance; Dynamic Type without size clamps (accessibility sizes stack rather than shrink text); VoiceOver labels/values including score and lock state; Reduce Motion removes spatial animation; touch targets normally ≥ 44 points; native keyboard Done for multiline entry.
- Scores, selection and state never rely on color alone.

## 3. Brand and tokens (Implemented)

Source of truth: `StayGrubby/DesignSystem/StayGrubbyTheme.swift` (`SGTheme`). Change tokens there, not per screen.

| Token | Value / rule |
| --- | --- |
| Brand identity | `#stayGRUBBY`, always with the hashtag. Use the asset-catalog wordmark/icons; never reconstruct the wordmark in type. |
| `SGTheme.Brand.red` | **`#F10607`** — sampled from the canonical logo asset; takes precedence over the conceptual `#FF2D1F`. Used for identity and exported/rendered share-card scores. |
| `Brand.cream` / `Brand.charcoal` | `#FAF3EC` / `#1F1F1F` |
| `ColorToken.accent` | Adaptive control red (light `#CB1015`, dark `#FF6B63`); `buttonAccent` `#CB1015` for white-text contrast. Use for interactive controls instead of literal brand red. |
| Surfaces | Adaptive `background`, `surface`, `elevatedSurface`, `focusBackground`; opaque content surfaces. Glass only for interactive chrome (system tab bar, iOS 26 toolbar). |
| `ScoreColor` | Native in-app scores only: muted coral 1.0–4.9, orange 5.0–7.5, gold 7.6–10.0, adaptive shades. Exports and embedded rendered previews always use `Brand.red`. |
| Neutral tokens | `separator`, `border`, `placeholderMark` (quiet wordmark ink), `unavailable` (locked/disabled affordance, always paired with a symbol or text) |
| Spacing | Scale `hairline 3 · xSmall 6 · small 10 · medium 16 · large 24 · xLarge 32`, plus semantic names: `compact 8` (label/value stacks), `stack 12` (rows inside a section), `margin 16` (app page margin), `readingMargin 20` (Recipe reader/editor/import pages), `group 20` (groups within an editorial section), `section 28` (between major sections). New layout code uses the names; share-card exports keep their fixed layout values. |
| Type/radius/size/motion | `SGTheme.TypeRole`, `Radius` (`chip 10 · field 12 · card 16 · hero 18`), `Size` (incl. `minimumTap 44`, `toolbarSymbol 17`), motion timing. Rounded identity/title/score roles. |

**Accent rule.** Red means brand identity, the one primary action in a region (e.g. Rank My Version, Add, New Dish +), selection/active state, unread dots, and destructive Delete via native destructive roles. Toolbar utilities (share, overflow, settings, Tickets bell, Sous Chefs), metadata, secondary labels, row text and reorder/utility controls stay neutral. The app shell sets `.tint(accent)` globally, so neutral surfaces must opt out explicitly with `sgUtilityTint()` or `SGRowButtonStyle` — an inherited tint was the cause of the Tickets red-text bleed (`.secondary` resolves against the tint).

## 4. App shell and navigation

**Implemented:** `ContentView` owns four native tabs — **The Pass (initial) / Grub Rank / Recipe Box / My Kitchen** (owner decision, January 1, 2027: Recipes left Grub Rank for their own tab) — each with its own `NavigationStack`. Primary tabs show the compact official wordmark through `SGPrimaryBrandTitle`. Cooking forms are modal sheets. Onboarding/Sign in with Apple and account readiness sit above the shell. With the red + that is the most the bar holds; no fifth page.

**Tickets page (owner request, December 28, 2026: match The Pass).** Two parts, *N New Tickets* and *Earlier*; without new ones, just the list. The New part lasts the whole visit even though opening the page marks everything read. An opened Ticket stays in place and loses its dot. No empty photo frame when there is no photo. Refreshing never dims or blanks the list; loading, empty and error states are the shared ones.

**Tickets** (in-app notifications, 🎟️): *Decided* — Tickets belongs to the The Pass experience. *Current Build 4 implementation* still also exposes Tickets in the My Kitchen header and puts the unread badge on the **My Kitchen** tab (`ContentView.swift`). Moving the entry point and badge to The Pass is Stage E work; do not add further My Kitchen Tickets surfaces. A tag Ticket (December 23, 2026) opens the post and carries one prominent compact **Rank It** button under its text until the tag is ranked or declined; the post shows Rank It and a quiet Decline Tag in place of Make My Version, then View My Cook.

**Run It Back** entry points stay hidden pending redesign. **Want to Cook** has no V1 surface (approved post-V1 feature; see roadmap).

## 5. Shared components — current inventory

| Need | Use (Implemented) |
| --- | --- |
| Photo framing | `sgPhotoFrame(_ role: SGPhotoRole)` — see 5.1 |
| Missing photo | `SGPhotoPlaceholder` — the only placeholder (replaced `SGFoodPlaceholder` and the SF `photo` glyph) |
| Scores | `SGScore(text:role:identifier:)` for already-gated text; `ScoreBadge(score:)` gates a local ranked item then uses `SGScore`; `LockedScoreIndicator` — see 5.2 |
| Toolbar utility | `SGToolbarIcon(symbol:)` + `sgUtilityTint()` — see 5.3 |
| List row buttons | `SGRowButtonStyle` (neutral text hierarchy under the app tint) |
| Buttons | `SGButtonStyle` (prominent = primary, default = secondary, `compact`), native destructive roles, `SGIconButton` |
| Section titles | `SGSectionHeader(title:) { optional trailing action }` — headline weight, header trait, no container |
| Content states | `SGContentState(title:symbol:message:) { optional action }` on native `ContentUnavailableView`; `SGLoadingState(label:)` |
| Header/titles | `SGPrimaryBrandTitle(page:)` in the native principal toolbar; `StayGrubbyHeader` for the Grub Rank search/creation inset |
| Creation | `SGCreationChoices` (New Dish / New Version reveal) |
| Lists/rows/cards | `SGEditorialList`, `SGDestinationLabel`, `sgCard`, `RankedDishRow`, `SignatureRankHero`, `SGSelectionRow`, `SGFormSection` |
| Option lists / sheets | `SGOptionList` (non-lazy scrolling rows), `SGOptionSheet` (standalone editing sheet with Done), `SGSelectionRow`, `SGOptionNote`, `SGOptionGroupLabel`; `DietaryChoices` / `DietarySelector`, `SGAllergenSelector` (Contains), `CuisinePicker` / `CuisineOptions`; `CookVersionSelectionView` (rows are `SGCookRow`); `SocialPersonLabel` + `SocialPersonSelectionRow` for people — see 5.4 |
| Browse controls | `SGSearchField`, `SGFilterChip` + `SGFilterGroupSheet` (direct groups), `SGFilterButton` + `SGFilterSheet` + `SGFilterGroupLink` (larger sets), `SGFilterGroupPage`, `SGBrowseSortMenu`, `SGBrowseToggle`, `SGBrowseControlLabel` — see 5.4 |
| Photos (loading) | `DishPhoto`, `RecipePhoto`, `SocialPhoto` load bytes; `SGHeroMedia` (Dish/Signature hero fade); `CookingPhotoEditor` |
| Tags/allergens | `TagChip`, `SourceSummary`, `SGAllergenChoices` / Contains selector |
| Recipe facts and servings | `RecipeFactsPanel` (in every `RecipeReadingBody`, December 9, 2026): `RecipeTimeStrip` (Prep · Cook · Total on one row) and `RecipeServingSelector` (Yield once, native Stepper `recipe-servings` beside it, Reset `recipe-servings-reset` only after an adjustment, unstated-yield starting count `recipe-servings-base`; no card), `RecipeFact` label/value; over `RecipeYield` (pan sizes count batches) + `RecipeScaling`; list cleanup `RecipeTextNormalizer` ([FOOD_ARCHITECTURE §5.1](FOOD_ARCHITECTURE.md#51-serving-adjustment-and-pasted-list-formatting)) |
| Food page parts (Dec 9, 2026) | `SGFoodIdentity.swift`: `FoodIdentityBlock` (title, cook line, score on the right — Dish page and Pass post), `FoodScoreMark` (medallion + rank), `FoodMetaLine` (Course · Cuisine · Date on one line), `SGStatLine`/`SGStatItem` (unboxed "4 Your Cooks · 12 Sous Remakes · 8.7 Avg. Score", stacks at accessibility sizes), `ContainsLine` ("Contains: Milk, Egg", no safety text), `FoodNote` (private notes) |
| Statistics (Dec 10, 2026) | `FoodStatsLine` (local stats + server Sous Remakes, cached 1 min) over `SGStatLine`, which never clips: one row with full labels → one row with short labels ("Avg. Score") → two columns → one per line. `DishStatsRow` (`dish-stat-*`, scope "of this Dish"), `RecipeStatsRow` (`recipe-stat-*`, "From this Recipe", `RecipeCookIndex`), post page (Sous Remakes only). `DishStats.items` builds both |
| Sharing | `SocialLinkShareAction` (compact = toolbar utility and the Share button on posts), native activity controller for rendered exports |

Retired in Stage B: `SGSelectionSheet` (→ `SGOptionSheet` / `SGFilterGroupPage`), the old uneven horizontally scrolling filter chips, the Grub Rank Top Version / All Versions segmented control, the combined Sort & View menu and Grub Rank's single Filters sheet (both removed in the owner revision), and Food Bible's Photo filter. Retired in Stage A: `SGFoodPlaceholder` (→ `SGPhotoPlaceholder`), unused `SGEmptyState` (→ `SGContentState`), per-screen score text/medallion code (→ `SGScore`).

**The same thing is one piece everywhere (owner request, December 26, 2026: "Lego system").** Change the piece, never one screen's copy. The comparison screen, ranking results and share cards are deliberate exceptions.

| Piece | Where it is | Used by |
| --- | --- | --- |
| Food page: `FoodPage`, `FoodHero`, `FoodSummary`, `FoodSource` | `DesignSystem/SGFoodPage.swift` | Dish page, Dish Details (post) and tag pages, every Recipe page |
| Recipe page: `RecipePage`, `RecipeCopyPage` | `Social/RecipePage.swift` | Recipe, Dish page's Recipe tab, Recipe as posted, Recipe used for a cook, Recipe History revisions, attached and tagged Recipes. A copy adds one note saying which revision it is |
| Videos on a Recipe: `RecipeVideosSection`, `RecipeVideoRow`, `AddRecipeVideoView`, `RecipeVideoPlayer` (January 1, 2027; behind `recipe_videos`) | `Social/RecipeVideosSection.swift`, `RecipeVideoPlayer.swift` | In every `RecipeReadingBody`, after the actions and before Ingredients; hidden when a reader's Recipe has none. The owner gets Add Video and ⋯ → Remove Video. Rows load nothing from a service. The player shows one video, and Watch Again covers it when it ends |
| Cook row: `SGCookRow` | `DesignSystem/SGFoodPage.swift` | All Cooks, Recent Cooks, Previous Cooks, Separate Cooks, cook pickers |
| `SousChefPicker` | `Social/SousChefPicker.swift` | Tag a Sous Chef (cook and Recipe), Send to Sous Chefs (Recipes only). Most tagged first in both |
| `SousChefButton`, `SousChefRow` | `Social/SocialSharedControls.swift` | Profiles, locked links, both Sous Chefs lists. Wording: **Request**, **Accept**, *Requested*, *Sous Chef*, *You*; Decline, Cancel Request and Unblock on a profile |
| `CookedWithLine` | same file | Your Dish page, posts, Recipes: tapping a name opens their Kitchen; several people slide up in a *Cooked with* sheet of `SousChefRow`s (December 28, 2026) |
| Post parts: `SocialPostByline`, `SocialPostCredit`, `SocialPostCookActions` | `Social/SocialFeedView.swift` | The Pass card and the post page (Dish Details), same order (December 28, 2026) |
| `TicketRow` | `Social/SocialNotifications.swift` | Every Ticket: avatar with a small mark of what happened (opens their Kitchen), one sentence naming the Dish with its age, the food on the right, then Rank It or Accept |
| `HandsButton`; `.blockPerson`; `.personSheet` | `Social/SocialSharedControls.swift` | Posts, comments, profiles |
| `.deletePostConfirmation`; `DishDeletion`; `DeletionCopy` (connected deletes) | `Cooking/DishDeletion.swift` | Dish page, The Pass, post page |
| `SGPhotoControls` | `DesignSystem/SGSharedControls.swift` | Cook, Recipe and profile photos: Choose Photo / Replace Photo / Remove, stacked when large text needs it |
| `SGDetailRow` / `SGDetailLabel` + `DishSourceEditor` | same file; `Views/Cooking/DishSourceFields.swift`; `RecipeSource` stores the choice | Details of a cook and of a Recipe. The Source window: Cancel / Done, wrapping icon chips (`SGFlow`), Books you've used, the kind's fields, "I changed the Recipe" (Recipe only), Remove Source |
| `SourceSummary` (one line: "From **Zahav**", author and page under it) | `StayGrubbyComponents.swift`, value `FoodSource` | Under a Recipe's name; on the Dish page, Dish Details and tag pages. Opens the book's page (`SourceBookView`), the web page or the Sous Chef's Kitchen |
| `SGWrapStack`, `sgLineLimit(_:)` | same file | Large text (owner request, December 28, 2026): side-by-side parts stack and text wraps whole words instead of breaking or being cut off; anything taller than its box scrolls. Use these, not a fixed `HStack` or `lineLimit(1)`, wherever words share a row |
| `SGActionMenuItems` | same file | Every ⋯ menu: edit → share → organize → remove, report or block |
| `SGLoadFailure`, `SGLoadMore` | same file | A part of a page that couldn't load, and the next page of any list. A whole page still uses `SGContentState` |

### 5.1 Photo roles

| Role | Shape | Corner | Used by |
| --- | --- | --- | --- |
| `.thumbnail` | 86 pt square | 12 | Grub Rank rows, Recipe rows (Grub Rank → Recipes, Saved, Kitchen Recipes) |
| `.compactThumbnail` | 44 pt square | 10 | Dish/version selection, Dish Detail version rows |
| `.ticket` | 56 pt square | 10 | The food a Ticket is about |
| `.tile` | square, flexible width | 12 | Signature Dishes, Kitchen post grid |
| `.card` | 4:3, flexible width | 18 | The Pass posts |
| `.hero` | full width × 260 pt | 18 | Recipe reader, shared Recipe reader, Recipe history (Dish hero uses `SGHeroMedia` with the same corner) |

Flexible roles size a clear aspect box first, so loading never shifts layout. **Placeholder language:** warm `elevatedSurface` plus a monochrome `#stayGRUBBY` mark in `placeholderMark` (mark width = 55% of the frame's short side, capped at 104 pt, so wide/short frames stay quiet; frames under 64 pt show the surface only). It stays recognizable without turning a screen of missing photos into a wall of red logos. The full-color wordmark is for identity (headers, share cards). No synthetic food imagery. Placeholders are decorative (`accessibilityHidden`); the photo view owns the label ("No photo for …").

### 5.2 Score roles

`.standard` (open semantic-colored rounded numerals: rows, Signature tiles, detail, versions), `.outOfTen` (same numerals + "/ 10": ranking result, composer summary), `.medallion` (Dynamic-Type-scaled ring: The Pass card). All use `ScoreColor` bands, announce "Score N", and fall back to `LockedScoreIndicator` (lock + "Score locked" + hint) when text is nil. Presentation only — no calibration, order or unlock logic lives here. Rendered exports keep brand red.

### 5.3 Toolbar and action rules

- Toolbar utilities: `SGToolbarIcon` (17 pt medium SF Symbol, 44 pt target) + `sgUtilityTint()` — neutral in light and dark. Unavailable utilities use `ColorToken.unavailable` with an accessibility label stating why.
- One accent toolbar action at most per screen, and only for the screen's primary action (Add Recipe +).
- Tickets bell: neutral `bell`; with unread, `bell.badge` in palette mode with only the dot in accent.
- Overflow menus are `SGActionMenuItems` (edit → share → organize → destructive, report and block) and keep native destructive roles.
- Action roles: primary `SGButtonStyle(prominent: true)` (one per region) · secondary `SGButtonStyle()` · compact utility `SGButtonStyle(compact: true)` or a native text button · toolbar as above · destructive native role · list rows `SGRowButtonStyle`. Native controls stay native where appropriate; targets stay ≥ 44 pt.

### 5.4 Search, filter, sort and selection (Stage B, owner-revised)

**Library screens keep browse chrome compact and even; common filters are one tap away.**

- **Grub Rank** (three short rows): (1) wordmark · search · + (search swaps the row for `SGSearchField` + Done); (2) one even row of `SGFilterChip`s — **Course · Cuisine** (Nov 9: Dietary and Avoid moved to Food Bible); (3) Sort · All Cooks · one clear X (shown while search or a filter is active; clears both). *(Nov 18, 2026: the All Cooks toggle is removed. December 11, 2026 (owner): a segmented control under search picks **Dishes** (default; one row per Dish at its best cook, Dish numbering) · **All Cooks** (every ranked cook, global rank) · **Grub Folders**. My Kitchen *Dishes Ranked* opens Dishes; *Cooks Ranked* opens All Cooks. Row 3 is Sort · clear X.)*
- **Recipe Box** (its own tab since January 1, 2027; Grub Rank's third view from December 16, 2026 and the Food Bible tab before that): Grub Rank's header and search field, a **Recipes · Components · Saved** selector (`recipe-box-sections`), then one `SGFilterRail` with the Recipe chips and the circular Sort (none on Saved; no Course or Cooked on Components). Components starts with **New Component** and **Build a Dish** side by side, and its rows say *In N Dishes* instead of a cook status. **List (owner, December 17, 2026):** compact Grub Rank-style rows, not photo cards: 86 pt thumbnail (`.thumbnail`), Dish name in Dish type, the Recipe title when it differs, cuisine · time, the accent *Cooked N times* / *Not cooked yet* line, and the Dish's best-ranked cook's `ScoreBadge` on the right (locked until scores unlock; display only). No rank number, because Recipes sort by date or name. Rows are divided like Grub Rank; accessibility sizes stack the text under the photo. Saved Recipes and My Kitchen's Recipes list use the same `CookbookRowLayout`. *Earlier Food Bible header, kept for history:* always-visible `SGSearchField`, then the same direct `SGFilterChip`s as Grub Rank in two even rows — Course · Cuisine · Diet · Cooked / Contains · Avoid · Source — each opening its group in `SGFilterGroupSheet`; then Sort and the same clear X.
- **Rule (Nov 9):** every library lens uses direct chips → one group sheet (`SGFilterGroupSheet` + `SGFilterGroupPage`: options, group Clear, Done), `SGBrowseSortMenu`, and one `SGIconButton` X for search + filters. Lenses differ only in which groups they offer. The old Filters root sheet (`SGFilterSheet` / `SGFilterButton`) is no longer used by library screens.

An empty library shows no browse controls (and Grub Rank no search button). The "n of N · Global ranks" result line is the first line of content, not pinned chrome.

- **Search:** `SGSearchField` is the one field for library screens and in-sheet lists (New Version Dish choice, Recipe filter values, Find Sous Chefs): magnifier, plain field, clear button, search return key, autocorrection off. Lists inside navigation that already use native `.searchable` (Cuisine, Send to Sous Chefs, Kitchen Recipes) keep it. Do not add search where a list is short.
- **Filters:** Grub Rank Course/Cuisine; Food Bible Course/Cuisine/Diet/Cooked/Contains/Avoid/Source. Grub Rank no longer offers Dietary or Avoid (owner decision, November 9, 2026: the Recipe lens owns that depth). There is no photo browse filter anywhere.
- **Sort:** a native `Menu` with a "Sort by" section, checkmark on the current choice, score orders disabled while locked.
- **Selection rows:** `SGSelectionRow` (title + check circle, selected surface, `isSelected` trait). Editing a cook's attributes (Dietary, Contains) uses `SGOptionSheet` without filter wording; filters keep their short semantics note ("Shows cooks with any selected label"). Dietary is shown by `DietaryChoices` in two alphabetical groups under quiet `SGOptionGroupLabel`s — **Diet** (Dairy-Free, Gluten-Free, Vegan, Vegetarian) and **Certification** (Halal, Kosher) — with no explanatory note in the editor. Presentation only: stored `DietaryTag` codes are unchanged.
- **Picker entry rows** in editors (Details: Cuisine, Source, Dietary, Contains) use neutral title, secondary value and quiet chevron, matching native `navigationLink` pickers — not accent-red labels.

## 6. Screen contracts (Implemented unless marked)

**Grub Rank.** Single global ranking; rows show rank, square photo/placeholder, Dish, meaningful version label, Course and gated score. Header: identity/search row, then direct Course · Cuisine chips, then Sort · All Versions toggle · clear (5.4). Search plus Course / Cuisine / Dietary / Avoid filters compose with AND across groups; within a group Course, Cuisine and Dietary match any selected value and Avoid excludes any selected allergen; filters never renumber (rows keep true global rank, gaps allowed). Top Version (default) / All Versions via the All Versions toggle. Read-only Sort: Grub Rank (default), Highest/Lowest Score (unavailable while locked; relock resets), Newest/Oldest Cooked, A–Z/Z–A. Cream unlock-progress banner inside scroll content until 10 eligible entries. #1 uses the hero treatment.

**Comparison and ranking flow (protected).** Initial Reaction (Liked / It was fine / Didn't like) → two equal square choices with centered OR, Dish/version only, never scores → Undo / Too Tough / Skip. Single haptic, immediate answer, accessibility stacking. Re-rank reuses the same flow. Result screen shows the persisted cook, private rank/movement and the rendered share-card preview; first unlock offers the Top 3 card.

**New Dish / New Cook / Cook Again / Rank My Version / Edit Cook (Stage F; order revised December 13, 2026, owner steer; photo stays first, December 14).** The photo editor first (no heading), then one top-to-bottom entry order in `SGFormSection`s: **Name** — Dish name (typed, or shown locked for another cook of an existing Dish), Cook Name (fallback hint); **Notes** — public Description (this cook, The Pass caption), Private Notes (lock, "Never shared", every cook of the Dish); **Cooked with** — Tag a Sous Chef 🧑‍🍳 (avatar row + searchable sheet, eight-person limit; only with a configured profile); **Details** — Date Cooked (defaults to today), Details sheet (*Dish:* Cuisine, Source · *cook:* Course, Dietary, Contains), Grub Folders when enabled; then Post to The Pass beside Continue. Scope lives in each caption rather than This Dish / This cook headings. Required: Dish name, date, valid Course. Dietary offers Diet and Certification (incl. Halal); a Recipe-origin cook shows a prefill note. Cook Again on a Dish with a Recipe first asks Cook from the Recipe / Without the Recipe. Edit Cook reuses tagging.

**Dish page (Connected UI Phase 1, November 15, 2026; unified design December 9, 2026; final consolidation December 10, 2026 — supersedes the tab names and section order below).** A **Dish | Recipe** slider sits directly under the hero photo and pins under the navigation bar when the page scrolls up (a sticky `LazyVStack` section header with an opaque background; owner steer, December 10, 2026); the header is `FoodIdentityBlock` (name, cook line, score medallion with the shown cook's own #N in Grub Rank, matching its Grub Rank row — December 10, 2026). Dish tab: the shown cook (meta line, tags, description, stats, Cook Again + Share, Recipe used / provenance / Source / private notes / Contains), then All Cooks (each with its own rank and score, "Recipe rev. N" where recorded), Separate Cooks and Dish Variations. Recipe tab: *From this Recipe* statistics, then the reader; Recipe History marks "You cooked this revision". No *View Recipe* or *Dish details* buttons — the slider is the route. **Edit on both tabs (owner steer, December 10, 2026):** the ⋯ menu starts with **Edit Dish** (`detail-edit-cook` on Dish, `recipe-edit-dish` on Recipe; opens the cook form titled *Edit Dish* — *This Dish*, then the shown cook) and **Edit Recipe** (`dish-edit-recipe` on Dish, `recipe-edit` on Recipe; only for the owner's Recipe), whichever tab is showing; the rest of each menu still follows its tab. **One edit group everywhere (owner steer, December 13, 2026: "it's all the same Lego connector"):** `DishEditMenuItems` renders Edit Dish, then Edit Recipe, or **Add Recipe** (`dish-add-recipe`, opens `AddRecipeFlow` for the Dish) when the Dish has no Recipe. The Dish page ⋯ (both tabs) and the ⋯ on the owner's own post on The Pass use it; on the post, Edit Dish opens the same *Edit Dish* cook form (`post-edit-<id>`; fallback: the caption editor when the cook is not on this iPhone), Edit Recipe (`post-recipe-edit`) opens the same Recipe editor, and Add Recipe adds one through the same flow and then opens Recipe Sharing so attaching it to the post stays an explicit choice (a Dish that already has a Recipe skips straight to that step). *Recipe Sharing* stays only on posts that already carry a Recipe, for removal. A post on The Pass uses the same identity block, its Dish's Sous Remakes (above zero), and two compact side-by-side actions **Make My Version | View Recipe** (the feed chips; View Recipe only when the post carries a Recipe), with "Recipe as posted · revision N" as a quiet link; feed cards never request counts. Earlier description, kept for history: One page per Dish (`DishView`) for every route. Shared header: one hero photo fixed for the page (never changes with the tab), *Signature Dish* only for the #1 cook (the old "From your Grub Rank" eyebrow is gone), Dish name, the shown cook's name, that cook's score and the Dish's #N in Grub Rank, then one stats row (*Your Cooks · Sous Remakes · Average Score*, `DishStatsRow`) that replaces *Cooked N times* and the separate Sous Remakes line. Dish Variations moved from above the tabs to their own section after the Dish's cooks (`DishVariationsSection`, layers symbol `square.3.layers.3d`, one line distinguishing Cook Again / Variation / Recipe History). A native segmented control switches **Dish & Ranking** and **Recipe** with no reload. The toolbar follows the tab: native back plus compact Share and the `DishActions` overflow (Edit Cook, Re-rank, Post to The Pass, Dish text, Delete) on Dish & Ranking; Recipe sharing and owner management on Recipe. Dish & Ranking holds metadata, Dish text, a one-row Recipe summary, provenance, Source, notes and cooks. Recipe holds the shared reader without repeating the header, Rank My Version, Save (another creator's Recipe), or *Link a Recipe*. Food Bible and The Pass keep their content across tab switches and refresh in the background ([read caching](STAYGRUBBY_ARCHITECTURE.md#read-caching-mvp-stabilization-november-16-2026)). Contract: [FOOD_ARCHITECTURE §8.1](FOOD_ARCHITECTURE.md#81-the-dish-page--dish--ranking-and-recipe-tabs-current-connected-ui-phase-1-november-15-2026).

**Recipe Box (formerly Food Bible).** *January 1, 2027:* its own tab; see 5.4 and [RECIPE_COMPONENTS_PLAN.md](RECIPE_COMPONENTS_PLAN.md) for Components, Build a Dish and Made with. *December 16, 2026:* the + is Grub Rank's (New Recipe), and Saved Recipes is a **Saved** switch at the start of the filter rail; Rank a Dish carries the one-box Recipe section with the post-result review card (`RecipeIntakeCard`, also the Dish page **Review Recipe** nudge; FOOD_ARCHITECTURE §7.1.1). *Earlier:* a segmented **My Recipes / Saved Recipes** switch tops the header. Saved Recipes is a credited list ("by Creator") of references with search; unavailable saves show only Remove. Rows (two-column cards until December 17, 2026) are Dishes with Recipe content (Dish name, Recipe title when different, and the Dish's local *Cooked N times* / *Not cooked yet*); search field, then Filters · Sort (5.4); Filters sheet groups Course, Cuisine, Contains, Avoid, Source, Cooked (no Photo filter); directional sort. **+ (Stage F):** one compact screen — *New Dish + Recipe* (Paste Recipe / Add Manually, then Rank Now / Not Now) and *Add to a Ranked Dish* (Dish picker, then Paste / Add Manually). Recipe Detail: creator near title, then one compact facts block (Prep · Cook · Total row; Yield once with − / + beside it), Rank My Version primary (Save beside it for another creator's Recipe), Ingredients/Method typography, Contains/Possible after method, compact safety disclosure, provenance last; Share/Send/overflow toolbar. Unit-conversion controls hidden.

**Search.** In-content search uses `SGSearchField`; its X is the same `SGIconButton` control as the filter-row clear (appears while text exists, clears on tap, disappears when empty; `<identifier>-clear`). Library screens also show the filter-row X while search alone is active. System `.searchable` remains only in the Sous Chef pickers (system clear button). The Cuisine picker uses `SGSearchField` (Nov 9): a system search presentation inside a sheet could linger after dismissal and swallow taps.

**Discover (January 1, 2027; hidden behind `FeatureFlag.discover`).** The Pass gets a segmented **Following | Discover** switch under its header (same control as Dish | Recipe and Grub Rank's views); Following is The Pass unchanged. Discover (`DiscoverSection`, Social/Discover.swift) is rows in the same list: one `SGSearchField` ("Dishes, Recipes, cuisines, Sous Chefs"), a scrolling row of cuisine and course chips (`SGFilterChip` with `showsChevron: false, fillsWidth: false`), then *Top this week* (The Pass's own `SocialFeedCard`), *Recipes people are cooking* (`DiscoverRecipeRow` = `CookbookRow` + "By @name · N cooks", See All → `DiscoverRecipesList`) and *Sous Chefs to meet* (`SousChefRow`). Search groups results as Your Dishes (on device, `DishPickerRow`), Cooks on Discover, Recipes, Cuisines (tap = filter) and Sous Chefs. No new card, row or button family.

**The Pass — feed, comments and Dish Details (redesign November 17; master UI milestone November 18, 2026).** Chronological, current Sous Chefs only; Dish/cook activity only (Recipe-only activity is never shown; a cook post may offer its Recipe). Stable post ages (calendar date after seven days).
- **Card** (`SocialFeedCard`; layout picked by the owner, December 28, 2026), in this order, and a part with nothing to say takes no room: creator line (`SocialPostByline`: avatar, name or *You*, the time and ••• always on the right; the tagged Sous Chefs underneath with small photos, *with Alex, Sam and Jo*, past three *with Alex and 4 other Sous Chefs*, tapping opens the person, or with several a half-height *Cooked with* sheet that slides up from the bottom; `SocialPostPresentation.taggedLine`) → photo (`.card`; none when the post has none) → **Dish name** (`TypeRole.dish`) beside the compact score pill with rank at sharing (`SocialCompactScore`; a quiet lock when locked) → one secondary line, Cook Name · course • cuisine (a Cook Name that only repeats the Dish name is omitted) → a remake's credit (`SocialPostCredit`: accent *Inspired by @last · Original by @first*, each opening that person's post, or their Kitchen when no post is named (owner decision, December 29, 2026), one name when they are the same person, stacked when they don't fit) → **Make My Version** on the left and **View Recipe** on the right (`SocialPostCookActions`, shared `SGButtonStyle`; one alone fills the whole bar; Make My Version only on others' posts, and it opens the ranking form at once, December 29, 2026) → **description**: the creator's name then the Public Description, two lines with a tight in-place **more** → milestone → Hands 🙌 and 💬 count (opens the comments sheet), with **Share** (the post's link in the iPhone share sheet) at the right end of the same line, here and in Dish Details. The ••• menu has neither Share nor Send to Sous Chefs, which only made a Ticket (owner, December 28, 2026). At accessibility text sizes the time moves under the name. No separate "View all N comments" line, no unlabelled icon, no statistics. Tapping the photo or Dish name opens Dish Details.
- **Comments** stay in a detented sheet over the feed (never a pushed duplicate post): a header naming the Dish with Hands 🙌, Instagram-style rows (avatar, name and comment in one paragraph, time, quiet *Delete* / *Report*), loading/empty/error states and a keyboard-aware *Add a comment…* composer. Same comment APIs, permissions, reporting and deletion. No keyboard-accessory *Done* (on iOS 26 its floating pill covered Send): scrolling the comments or sending dismisses the keyboard. A failed Hands tap shows a one-line notice and keeps the comments.
- **Dish Details** (`SocialPostDetailView`, title *Dish Details*; post redesign, November 29, 2026) uses the card's language at page scale, in `DishDetailsSection` order and on the Dish page's own parts (`FoodHero`, `FoodIdentityBlock`, `FoodSummary`, `FoodSource`; December 26, 2026): hero photo (opens the viewer) → the same creator line with its tags → Dish name, Cook Name and score with rank at sharing → course and cuisine → the same credit → on your own post, its Dish's **N Sous Remakes** (only above zero), then the milestone → the card's own Make My Version / View Recipe pair (after **Rank It** when opened from a tag) and *Recipe as posted · revision N* → the full description → Hands/Comments → Source → **Previous Cooks**. A later *Shop This Dish* section is one more case — no affiliate, product or shopping feature exists now. Loading and failure use the shared `SGLoadingState` / `SGContentState`; deleting your own post returns to where it was opened. Returning to the app refreshes the post only when it is older than the read-cache window.
- **Previous Cooks** (renamed from More Cooks of This Dish): newest first; the sort menu appears only with several cooks and at least one unlocked score. The creator's authorized shared cooks of the exact source Dish, using opaque `dishKey` equality and paginated `social_feed dish` reads. `SharedCookLookup.swift` owns the API seam. Recent / Highest Rated keeps the accepted `SGBrowseSortMenu`; Load More requests one bounded page. Locked scores stay locked and follow unlocked scores. Renames and matching titles never replace identity. Legacy cards without a key omit this section. The account cache stores bounded first pages only; a failed access refresh clears the list and offers Retry. The nine backend migrations remain pending production approval.

**Public Description (owner decision, November 18, 2026).** A Dish's Public Description *is* its caption on The Pass. The Dish row is canonical; editing it in Dish details, Edit Cook, the composer or a post's *Edit Description* saves one text and `PublicDescriptionSync` brings the owner's other shared posts of that Dish in line (explicit saves only, posts updated only when different, at most 20 cooks checked). A post is matched to its local Dish by the server's cook → post lookup, never by title alone. The Recipe Description is separate; Private Notes are never shared. Server-side derivation is a Codex contract ([development roadmap §4](STAYGRUBBY_DEVELOPMENT_ROADMAP.md#4-backend-contracts-for-codex)).

**Tab and people icons (November 18, 2026).** Filled template vectors in the asset catalog via `SGTabLabel`, matching how the iOS 26 tab bar draws SF Symbols; selection shows through tint and the tab bar highlight in light and dark mode. The Pass: a kitchen ticket rail with three well-spaced hanging order tickets, outer tickets fanned like a ticket wheel (`TabPassFill`). Grub Rank: a three-tier podium, tallest centre, small star (`TabRankFill`). Food Bible (retired December 16, 2026 with its tab): system `book.closed.fill`. My Kitchen: a person with a small chef hat (`TabKitchenFill`); the Sous Chefs toolbar uses the same language (`SousChefs`, outline like the other toolbar icons, via `SGToolbarIcon(asset:)`). Readability at tab size wins over detail.

**Dish page cooks (November 18, 2026).** Every cook row keeps its thumbnail column (placeholder without a photo). With two or more cooks, quiet *Latest* and *Top cook* tags mark the most recent and best-ranked cook (presentation of existing order; no ranking change); the current cook keeps its check. Source rows don't repeat the value already in the source headline.

**Kitchens of non–Sous Chefs (November 18, 2026).** A visitor who isn't a Sous Chef sees `SGLockedKitchenNotice` (lock, what becoming Sous Chefs unlocks, pending/incoming wording) instead of an empty posts block; the request that could only return nothing is skipped. Server authorization is unchanged.

**Report-based image moderation.** Photos publish immediately after the normal upload/share operation. Settings has no Image Review or prepublication approval entry. Existing Report and Block controls remain; staff handle actual cases through the existing restricted moderation contract. Authenticated remote-image caches recheck access before reuse. [Policy and limitations](IMAGE_MODERATION.md)

**Onboarding (Public MVP, November 16, 2026).** `SocialOnboarding.swift` is three full-screen steps on the existing `social_identity` contract:
1. **Name and @username.** Saved at once, so uniqueness is checked immediately (`23505` → "That username is taken"). Every profile is findable by username; only blocks hide someone (owner decision, December 13, 2026; there is no hide-from-search option).
2. **StayGrubby is public.** Two cards: *Public* (Recommended, preselected) or *Sous Chefs only*. Public means the cooks and Recipes you share open for anyone signed in (mainly through links); Sous Chefs only limits them to accepted Sous Chefs. The Pass always shows only Sous Chefs. Same choice in Settings → Profile (Public toggle); existing accounts see a one-time "StayGrubby is public" notice on The Pass. Unavailable post/Recipe screens offer **Request as Sous Chef** (`LinkAuthorRequest`).
3. **Profile photo** (optional).

Rules:
- **New accounts** (no cooks) must finish setup.
- **Existing accounts** without a username are offered it once (*Not Now* is remembered per account).
- **Configured accounts** never see it, and after completion no identity request is made at launch.
- **Resume:** progress and entered values are kept per account on the device, so a closed app resumes.
- **Offline:** setup never blocks the library; it is evaluated again next launch.
- **Profile editor:** uses the same Private/Public wording (`Privacy` › *Public profile*).
- **Bio:** waits for a backend field.

**First run (Build 7, November 22, 2026; automated acceptance passed, owner physical acceptance pending).** One journey, opening your own kitchen. No new backend, requests or sample data:
1. **Welcome + Sign in with Apple** (`AuthenticationGateView`): wordmark, headline, the comparison idea and one line; the longer explanations moved into the tour so nothing is said twice.
2. **Your kitchen · 1–3 of 3** (the setup above): the username's purpose ("Sous Chefs find and tag you by your @username"), private by default, optional photo.
3. **Kitchen tour** (`Tutorial/`): in the same full-screen cover, four pages with Skip, Next, Back and **Get Started**, one per main thing in tab order (owner steer, December 18, 2026; replaces the Build 7 pages *One Dish. Every cook.*, *Your food, ranked.* and *Save it. Show it off.*):
   - *The Pass · Fresh off The Pass.*: a Sous Chef's cook on The Pass with Give Hands 🙌 and comments.
   - *Grub Rank · This or that?*: an interactive pick (tapping a card records nothing); the copy covers Grub Rank and Signature Dishes.
   - *Recipes · One box. Any Recipe.*: the one Recipe box with a plain-paragraph example (a simple tomato sauce) turning into a formatted Recipe (`TutorialPage.exampleRecipeText`).
   - *Sous Chefs · Bring your Sous Chefs.*: find by @username, Request, become Sous Chefs, Tag a Sous Chef 🧑‍🍳.
   The tour state key stays `v1`, so accounts that already finished it are not shown the new pages; Settings replay shows them.
   Illustrations use the app's tokens, `SGScore` and tab icons, and Reduce Motion shows the finished state. Content is data (`TutorialPage`); `TutorialIllustration(page:animated: false)` renders stills for the website, Instagram and App Store.
4. **Grub Rank**: the empty state reads *Your kitchen is open* with one action, **Rank a Dish**.

Rules (`FirstRunTutorial`, per account, on device):
- **Becomes pending:** when required setup begins.
- **Interrupted:** a closed app resumes the tour, never setup.
- **Existing accounts:** cooks, a username, or setup completed earlier means the tour is marked done and bypassed.
- **Done:** is never reset.
- **Replay:** Settings › *How #stayGRUBBY Works* replays the tour and records nothing.
- **Launch:** restoring a saved session shows only the branded launch at every step, including `.provisioning`, which caused the Build 6 flash.
- **Debug-only preview:** Settings › Developer Tools — Debug Only › *Preview First-Time Experience*, in Xcode-installed Debug builds only. It runs the real Welcome, with sign-in simulated, then setup, tour and empty Grub Rank against an in-memory profile stand-in. Every other request is refused. Exit discards everything, and the account is unchanged.

**Post to The Pass — Recipe attachment.** When the cook or its Dish has the poster's own Recipe, the composer shows one compact *Recipe* section:
- the title and a one-line preview (time, yield, ingredients), which opens a read-only preview
- one control: *Include Recipe* (already shared, on by default) or *Share Recipe with Sous Chefs* (private, off, with a footer explaining it)

Rules:
- No Recipe means no section.
- Publish waits until the attachment is resolved.
- An already-posted cook offers *Add Recipe to This Post*.
- On posts, *View Recipe* opens the latest version; the post page adds *Recipe as posted · revision N*.

**Reporting and blocking.**
- **Reporting:** posts and comments (in-place menus) and profiles (person sheet) use one `SocialReportEditor`. Report Recipe is wired on `agent/codex` and ships with its moderation migration.
- **Blocking:** **Block** in the ⋯ of a post or a profile, then *Block [name]?* with **Block Person**: one wording, one component (`.blockPerson`). Blocking from a post then shows *[Name] is blocked* and that Settings › Blocked Accounts unblocks; closing it refreshes The Pass so their posts disappear.
- **Moderation staff:** no moderator tools exist in the consumer app.

**My Kitchen / Sous Chef Kitchen.** Centered identity, Sous Chefs control, Signature Dishes trio (three square photos, aligned scores), Recipes entry, authorized posts. Visitor Kitchens show only authorized content, never private rankings/notes. **One page (owner decision, December 25, 2026: "We have one profile page only"; implemented):** every Kitchen is `KitchenPage` with the shared `KitchenSousChefsLabel`, `KitchenSignatureRow`, `KitchenStatistic` and `KitchenRecentCooks` (`Accounts/KitchenPage.swift`); `ProfileCookingContent` fills them from your library and `SharedKitchenContent` from `api.kitchen`. Change the layout there, never in one Kitchen only. Someone else's page uses only cooks they posted that you can open: Signature Dishes is the best posted score per Dish (captioned *From the cooks Jack posted*), statistics read **Dishes Posted · Cooks Posted**, and Recent Cooks open the post. A Public Kitchen opens for anyone signed in; a Sous Chefs only Kitchen shows `SGLockedKitchenNotice`. Their **Sous Chefs** count opens `KitchenSousChefsView`: each person opens the same page, with **Request**, **Accept**, *Requested*, *Sous Chef* or *You* beside them. Request/Accept/Cancel Request sit under the name; Remove and Block stay in •••. *Decided (Stage E):* stats row **Dishes Ranked → Grub Rank · Recipes → Food Bible · Sous Chefs → Sous Chefs**, no redundant mini-previews; visitor Kitchen uses the same structure with only authorized values. The current compact Recipes sheet will be replaced by navigation to Food Bible for the owner. Own statistics: Dishes Ranked · **Total Makes** (this device's verified cooks). *Dishes Ranked* opens Grub Rank with All Cooks off (one row per Dish) and *Total Makes* with All Cooks on (every ranked cook); search, filters and sort reset so the list matches the count (`\.openGrubRank`, `GrubRankRequest`). A *Last cooked* date and **Recent Cooks** (the three newest ranked cooks, each opening its Dish page) follow (Connected UI, November 16, 2026). **Sous Remakes total (owner request, January 1, 2027):** `KitchenCounts` puts *11 Sous Chefs ›* and *28 Sous Remakes* side by side under the name on every Kitchen (stacked from xxLarge text); it replaces the third statistics tile, so the number appears once. Your own page shows zero too; a visitor sees a total above zero. It is plain text, not a link. Public Saves totals wait for the aggregate backend.

**Settings.** Grouped native rows; Profile editor, Sharing Preferences, Account & Sync (sign-out, Delete Account), safety, offline Privacy Policy reader, Support.

## 7. Vocabulary in UI

Grub Rank · Signature Dish / Signature Dishes · The Pass · My Kitchen · Sous Chefs · Requests · Tag a Sous Chef 🧑‍🍳 · Hands 🙌 / Give Hands 🙌 · Tickets 🎟️ / New Ticket · Rank My Version · Post to The Pass (internal) vs **Share** (external). Standard **Delete** (owner decision, November 18, 2026; replaces "86"): `Delete Cook / Recipe / Comment / Post`, `Delete this Cook?`. `Delete Account` stays conventional. Utility words stay plain: Comments, Search, Settings, Edit, Share, New Dish, Cook Again, View Recipe, Re-rank, Block, Report. Never "Profile" for My Kitchen, nor "friends", "likes" or "notifications", in user-facing copy. (Open owner decision: the Settings identity editor — name, username, photo, discovery — is still titled "Profile"; renaming it is deferred to Stage E.) Keep "Your taste decides". Do not rename My Kitchen. Future achievements: Stars ⭐ (not implemented). *Implemented in D1 (November 8):* cooks replace "versions" in copy — Cook Name (fallback "Version N"), Cook Again, All Cooks (spoken "Show All Cooks of Each Dish"), "N cooks"; Recipe revisions are Recipe History; Rank My Version stays ([FOOD_ARCHITECTURE §4](FOOD_ARCHITECTURE.md#4-cooking-attempts-final-terminology-and-naming)). Accessibility identifiers keep their historical `version` names; only visible and spoken copy changed.

## 8. Score presentation

Scores unlock at ten eligible saved ranked entries; locked states never render a number (UI, accessibility, previews, exports). Displayed score comes from reaction-conditioned `ScoreCalibration`; order comes from Bradley–Terry strength. These can disagree across reaction groups (see the pre-V1 investigation in [STAYGRUBBY_ARCHITECTURE.md](STAYGRUBBY_ARCHITECTURE.md#ranking--protected)). UI work must not hide, reorder or recolor around that disagreement until the investigation decides the presentation.

## 9. System-wide UI overhaul — plan

A true consolidation across screens, not per-screen polish. Candidate shared systems: `SGPhotoFrame(role:)`, `ScoreBadge(size:)`, one Share menu/action model, `SGOptionSheet`, generalized `SGSelectionRow`, `SGFilterBar`, `SGEditorScaffold`, `SGContentState`, `SGSectionHeader` rule, shared toolbar/tint rules, and Recipe/Food Bible values routed through `SGTheme`.

**Unified Dish parts (Decided November 8, 2026 — [FOOD_ARCHITECTURE.md §8](FOOD_ARCHITECTURE.md#8-reusable-dish-ui-parts)).** Dish is the one user-facing food identity; screens are assembled from parts that each own one record: `DishIdentityHeader`, `DishCooksSection`, `DishRecipesSection`, `CookName`, `DishRow`/`RecipeCard`, `DishPicker`, `AddRecipeFlow(context:)`, `CookEditor` ("About this Dish" / "This cook") and `DishActions`. Each is built by generalizing the existing components named there; an empty side renders as one quiet action, never an empty section.

| Stage | Scope |
| --- | --- |
| A — Foundations | **Implemented November 7, 2026 — owner accepted.** Tokens/accent rule, photo roles + placeholder, score roles, section/content states, toolbar/row action styles, foundational defects |
| B — Pickers / Search / Filtering | **Implemented November 7, 2026 — automated + Simulator checks passed, owner physical acceptance pending.** Owner review revision (same day): direct Grub Rank filter chips, separate Sort, All Versions toggle, Photo filter removed, Dietary note removed with Halal restored and alphabetized groups. Final owner correction (November 8): multi-select Course/Cuisine, sheets stay open until Done, active chips use color only (no count) with no layout movement; shared search field, option sheets, Dietary editor |
| D1 — Unified Dish Foundation (run 1st; **implemented and deployed Nov 8**) | Dish Recipe links + Main Recipe, `Food` read model, association policy, `CookName` + Rename invariance, **terminology rebrand of existing screens** (Cook Name, Cook Again, All Cooks, Recipe History, "N cooks") |
| D2 — Dish Detail (2nd; **implemented Nov 8**) | One Dish Detail from both lenses (replaces separate Dish/Recipe Detail consolidation); Cooks section with Rename; Main Recipe; Recipe-only state; Food Bible Cooked toggle |
| C — Sharing (4th, after F) | Separate Post to The Pass from external Share; one Share action (image + short `#stayGRUBBY` message + exact link) inside `DishActions`; composer simplification |
| E — Social / Kitchens | The Pass, Tickets relocation, My Kitchen stats, Sous Chef Kitchen, Sous Chefs, Requests |
| F — Flows / Editors (3rd; **implemented Nov 8–9**) | `AddRecipeFlow` (New Dish + Recipe / Add to a Ranked Dish / Use a Food Bible Recipe), Rank Now and "Add a Recipe?" prompts, Cook Again start (Cook from the Recipe / Without), cook editor grouped This Dish / This cook, Recipe Diet (editor, reader, Food Bible filter, cook prefill), search clear button |
| G — Copy / Celebrations / Final consolidation | Copy purge, ranking result/celebration states (after the score/order investigation), accessibility/consistency pass |

**Run order (final, November 8, 2026):** A ✓ → B ✓ → D1 → D2 → F → C → E → G; see the [roadmap](STAYGRUBBY_MASTER_ROADMAP.md#next--unified-dish-foundation-then-ui-overhaul). Each stage updates this file as decisions become durable (AGENTS.md living documentation). Filters per lens are fixed in [FOOD_ARCHITECTURE §6.1](FOOD_ARCHITECTURE.md#61-filters-per-lens): Grub Rank keeps its four chips (as made); Food Bible gains Dietary (Diet only) when the Recipe Diet field ships. Cook-name terminology and the All Cooks placement are specified in [§4](FOOD_ARCHITECTURE.md#4-cooking-attempts-final-terminology-and-naming).

## 10. Known defects queued for the overhaul

- **Final UX audit, November 29, 2026:** fixed items and the remaining deferred list are recorded in [V1_RELEASE_GATE.md](V1_RELEASE_GATE.md) (“Final UX audit”). Shared rule from it: a compact icon-only action never sits next to an identical icon that does something else; label one of them.

Observed during the November 7 Simulator immersion and source audit (Build 4). Not yet fixed; do not fix outside the overhaul unless a release blocker.

| Defect | Likely stage |
| --- | --- |
| ~~Reaction screen labels a lone first cook "Version 1"~~ | Fixed in A |
| ~~`1 versions`~~ (also fixed `1 Sous Chefs`, `1 recipes`) | Fixed in A |
| ~~Unlock milestone says "from Profile"~~ | Fixed in A |
| ~~Tickets row tint bleeds red into handle/message/time~~ (fixed in A via `SGRowButtonStyle`); rows still run four lines | E |
| ~~Sous Chef Kitchen Recipes row shows two chevrons~~ | Fixed in A |
| Add Recipe → Add Manually shows both Back and Cancel (nested navigation: `RecipeEditor` owns a `NavigationStack` and is pushed by `AddRecipeFlow`); fix needs an embedded editor mode, coordinate with the Recipe editor owner | F |
| ~~Keyboard Done pill overlaps the Comment Send button~~ (comments sheet has no keyboard accessory, Nov 17 MVP UI milestone); New Dish Continue bar verified reachable by `Stage2OwnerCorrectionUITests` | Fixed |
| ~~Grub Rank Avoid chip clipped~~ (even equal-width chips that wrap at large text) | Fixed in B |
| ~~Empty Grub Rank still shows segmented control and filters~~ | Fixed in B |
| ~~Dietary editor reuses filter view and shows filter helper text~~ (`DietarySelector`) | Fixed in B |
| ~~Raw Account ID shown in Account & Sync~~ (now Debug-only diagnostics) | Fixed in A |
| Unnecessary "0 New Tickets" state | E |
| ~~Dark-mode unlock-banner treatment~~ (adaptive surface/text/track) | Fixed in A |
| ~~Doubled spacing on Dish Detail~~ (stacked section padding and empty provenance gap) | Fixed in A |
| ~~Share icon tint differs between Dish Detail and Recipe Detail~~ (toolbar rule) | Fixed in A |
| Own Recipe activity shows name + handle while own post shows "You" | E |
| Internal share composer ~~says "friends"~~ (Sous Chefs, shorter privacy note, Nov 17); Publish is still a plain row near the end | C |
| Result screen: three–four stacked buttons hide much of the share-card preview | G |
| "Your dish is ranked!" used for ~~re-rank~~ (re-ranks now say *Re-ranked*, Nov 17) and low-score results (wording is an open owner decision) | G |
| ~~Unlock milestone replaces the new Dish's own result, so its rank/score is never shown~~ — the result (with the newly unlocked score and rank) comes first; *Continue* opens the milestone; claiming unchanged (Nov 17) | Fixed |
| Too Tough on a repeated pair gives no feedback (behavior protected; presentation only) | G |
| ~~Tagged Sous Chef leaves no visible trace on Dish Detail / The Pass card~~ | Dish Detail fixed in D2; The Pass card shows "Cooked with …" since the Nov 17 Pass redesign |
| ~~Pre-existing test failures (`RecipeImportUITests` relaunch, `SharedSocialUITests` Sous Chef toggle, `DishSourceUITests`)~~ — **resolved in Stage F:** all were obsolete tests (Edit moved into the Recipe actions menu; the avatar was tapped while under the pinned Continue bar; "Version 1" no longer labels a lone cook; Source and Edit Cook moved into Details and the "…" menu). Tests updated; no app defect | Done |
| Rank My Version does not explain Recipe provenance or that it creates a new Dish rather than a version of an existing one (destinations decided in [FOOD_ARCHITECTURE §7.2](FOOD_ARCHITECTURE.md#72-cook-again-and-rank-my-version)) | F |
| Recipe editor uses red for nearly everything | F |
| ~~No-photo cards form a wall of giant wordmarks; SF-symbol placeholders elsewhere~~ (`SGPhotoPlaceholder`) | Fixed in A |
| ~~Edit Cook Save is compact while Continue is full-width~~ (and the result screen's Done): `SGButtonStyle` draws around its label, so full width belongs inside the label (Nov 17) | Fixed |

Test debt (December 10, 2026 triage, [V1 gate](V1_RELEASE_GATE.md#baseline-ui-test-triage--december-10-2026)): the Phase2CReview large-type, two Polish, two ConnectedDish tests and the ConnectedRecipeSharing switch flake are updated to the current Dish page (Edit Cook in the ⋯ menu, Contains in the Details sheet, every cook in Grub Rank, representative Dish photo, Course · Cuisine filters) and pass. Still open: `Stage2ProductUITests.testCookEntryDishTextMetadataTaggingAndPersistence` (`dish-cuisine` in the Details sheet), `SocialUXUITests.testDefaultOnOverrideOffAndNewVersionUsesCurrentDefault` (Post to The Pass switch tap) `ReviewEnvironmentUITests` (removed Grub Rank Avoid chip) and two `Stage5PolishUITests` cases (Share no longer in the toolbar; Food Bible add sheet "Done").

Separately tracked (not UI, protected system, needs evidence first): the ingredient parser split "toasted and crushed" into reversed lines and singularized "1½ cups".

### 10.1 App-wide consistency audit (P2, November 18, 2026)

Owner steering: unify equivalent elements through shared components without making the tabs identical. Recorded now; implemented after the current milestone is stable (P0 photos and P1 Dish integrity first). Observed inconsistencies:

| Area | Today | Proposed shared component |
| --- | --- | --- |
| Search | Grub Rank hides search behind a header icon and swaps the header for `SGSearchField` + *Done*; Food Bible shows `SGSearchField` permanently under its segments; Sous Chef pickers (Send, Cooked With) use system `.searchable`; in-sheet lists use `SGSearchField` with a different inset | `SGSearchBar`: one height, inset, icon and clear/cancel behaviour; screen decides only always-visible vs revealed |
| Filters | Grub Rank: one fixed row of `SGFilterChip`s; Food Bible: two fixed wrapping rows. The owner preferred the earlier horizontally scrolling chips | `SGFilterRail`: horizontally scrolling chips (count badges, one clear X at the end) |
| Sort | Full-width text `SGBrowseSortMenu` sitting among filters (Grub Rank, Food Bible, Previous Cooks) | `SGSortButton`: compact icon menu beside the rail, the screen's own options, kept out of the rail |
| ~~All Cooks / view toggles~~ | Removed Nov 18 (owner): Grub Rank always lists every cook | — |
| Dish cards and rows | Signature trio tiles, Recent Cooks rows, Food Bible cards, collection cards/rows, picker rows each lay out photo, name and score separately | `SGDishCard` (tile) and `SGDishRow` (list) with photo, name, secondary line, rank and `SGScore` roles |
| Photo placeholders | Logo placeholder on cards, blank tile on cook rows, `SGHeroMedia` empty state | One placeholder per `SGPhotoRole` |
| Empty / loading / error | Mostly `SGContentState` / `SGLoadingState`; My Kitchen empty uses a plain card; some lists show bare text | Always the shared states, with a compact variant for inline sections |
| ~~Action menus~~ | Done December 26, 2026: `SGActionMenuItems` | One ordering rule: edit → share → organize → destructive |
| Creation flows and sheets | Rank a Dish form, Add Recipe and Separate Dish use different section headers and bottom actions | Shared form section + bottom action bar |

Keep: The Pass stays a feed, Grub Rank a ranking, Food Bible a Recipe library, My Kitchen a profile. Bright, modern, fluid; no backend change needed.

### 10.2 Dish organization UI (November 18, 2026)

- **App-wide + (owner decision, December 28, 2026; supersedes Grub Rank's own + menu):** the tab bar is The Pass · Grub Rank · Recipe Box (January 1, 2027) · My Kitchen, then **+** set apart on the right as a solid red circle with a white plus and no label (owner pick, December 29, 2026; the plain gray + between the pages is rejected). `SGPlusButton` draws the circle over the bar's own Create item: on iOS 26 and later that item is the bar's separate trailing place (`Tab(role: .prominent)` from iOS 27, `.search` on iOS 26: iOS 27 keeps a plain search tab among the pages), on iOS 17 to 18 the last of five equal places. The native item keeps the space and gives VoiceOver its name; the circle is hidden from accessibility and takes the touch. It disappears while the keyboard is open, so red never glows through the keys. + (`tabBars.buttons["Create"]`) opens `SGCreateSheet`, a sheet as tall as its choices that scrolls at large text: **New Dish** (`new-dish`) opens Rank a Dish; **New Cook** (`new-cook`, one ranked Dish or more) opens the shared Dish picker titled *New Cook*, then Cook Again; **New Recipe** (`new-recipe`); **Build a Dish** (`build-dish`); **Combine Dishes** (`combine-dishes`, two ranked Dishes or more). `CreateHost` owns every one of these flows at the root, so no page adds its own +; the open tab and pushed page stay as they were. + is never selected; only the open page is. In Rank a Dish, *Made one of your Dishes again? Choose it* opens the Dish picker; a typed name equal to a ranked Dish shows *Add Another Cook of …* (`cook-existing-match`). Never an automatic merge.
- **Dish page ⋯:** *Make This Cook a Separate Dish* (`cook-separate`, only with 2+ cooks) opens `MoveCookSheet` (name suggested from Cook Name + Dish name; the old Dish name suggested as a collection) and *Collections* when the gate is on.
- **One Dish picker (November 20, 2026):** `DishPickerList` + `DishPickerRow` (Views/Cooking/DishSelectionView.swift) are the only Dish chooser: same photo, name, cook count, 44-pt rows, search field (`parent-dish-search`), empty state and Cancel/Save placement. Single selection (chevron) serves Choose a Dish, Link a Recipe to a Dish and Add a Recipe's ranked-Dish step; multiple selection (check circles) serves Create/Edit Variation. Cook-level linking (`CookVersionSelectionView`) stays a cook list by design.
- **Cook description (Nov 21, 2026; Codex model):** the cook form's *Description* (`cook-dish-description`) sits in *This cook*, under Cook Name; the Dish keeps only Private Notes (*Edit Private Notes*, `dish-text-edit`). The Dish page shows the shown cook's text (legacy cooks fall back to the old Dish text). The composer edits this cook's description, saves it on the cook, waits for that cook to sync, then posts; The Pass *Edit Dish* (formerly *Edit Description*, December 13, 2026) opens that cook's form titled Edit Dish (fallback: exact-cook caption editor when the cook is not on this device).
- **Recipe menu:** *Unlink from Dish* (`recipe-unlink`, gated `recipe_recovery`) sits apart from *Delete Recipe*; Delete's confirmation names the Recipe; Food Bible ends My Recipes with *Recently Deleted* (`bible-recently-deleted`).
- **Grub Folders (Smart Collections, gated; hidden in the app since December 16, 2026 via `FeatureFlag.hiddenInApp`, owner request; name from `DishVariationCopy`; "Dish Variations" until December 10, 2026):** Grub Rank *Grub Folders* tab of photo cards (Dish count, average best-cook score) led by *New Folder*; a card opens the Grub Rank page scoped to that variation (same rows, search, filters, sort) (`variation-create`) → `VariationEditorSheet` (name + Dish checklist; also *Edit Variation* `collection-edit` in a variation's ⋯); *Remove from Variation* on each Dish row's context menu (`collection-dish-remove`). `DishCollectionsField` (search existing, create inline, several, remove) in Rank a Dish, Edit Cook, Add a Recipe's saved step and the Dish page row (`dish-collections`); My Kitchen *Collections* cards between statistics and Recent Cooks; `DishCollectionView` lists Dishes by best cook with rank, score pill (locked stays locked) and the cook that produced it; Rename/Delete in its ⋯ menu.
- **Combine Dishes (December 10, 2026, `CombineDishes.swift`):** entry points the app-wide + (`combine-dishes`, two or more Dishes), Dish page ⋯ *Combine with Other Dishes* (`dish-combine`, keeps this Dish) and a folder's ⋯ *Combine Dishes* (`collection-combine`, its Dishes preselected). Reuses `DishPickerList` (multiple) then a name step of `DishPickerRow` checks plus *New name*; a prominent, non-destructive *Combine N Dishes*. Afterwards the shared `SGToast` (one line + *Undo*, 10 seconds, Reduce Motion fades) via `.combineDishes($request)`.

## 13. Design system v2 and screen inventory (UI overhaul, November 18, 2026)

Owner direction: one recognizable visual language and interaction convention across the whole app, bright and food-led, without making every screen identical. Implemented in `agent/claude`; physical iPhone acceptance pending.

### 13.1 Foundation (tokens)

| Token | Rule |
| --- | --- |
| Color | Light pages are white (`background` `#FFFFFF`); warm cream lives in `surface` `#FBF7F2` (cards, chips) and `elevatedSurface` `#F4EDE5` (fields, circular controls). Red (`accent`/`buttonAccent`) only for the one primary action, selection, brand and destructive. Dark mode keeps the warm charcoal set. One soft `shadow` for cards |
| Type | Only `SGTheme.TypeRole` roles: `hero`, `title`, `section` (new, page section titles), `dish`, `headline`, `body`, `reading`, `secondary`, `footnote` (new), `eyebrow`, `score`, `rank`. Raw `.headline/.subheadline/.footnote/.caption/.body` were mapped to roles (131 sites); 53 remaining raw sizes are deliberate special cases (emoji, icons, comparison) |
| Space, radius, size | Unchanged scales (`Space`, `Radius`, `Size.minimumTap` 44) |

### 13.2 Shared components (LEGO)

| Component | Replaces | Used by |
| --- | --- | --- |
| `SGLibraryHeader` + `sgTabHeader` + `sgHeaderAction` | Four different tab headers (custom Grub Rank row, nav-bar principal brand on The Pass / Food Bible / My Kitchen) | All four tabs: wordmark + page name left, circular actions right |
| `CreateHost` + `SGCreateSheet` (December 28, 2026) | `SGCreateButton`, `SGCreateMenu`, Grub Rank's + menu, Food Bible toolbar + | The tab bar's + (`SGPlusButton`), on every tab and pushed page |
| `SGSearchField` (always visible, below the header) | Grub Rank search behind a header button with *Done* | Grub Rank, Food Bible (and in-sheet lists) |
| `SGFilterRail` + `SGBrowseSortMenu(circular:)` | Fixed chip rows, full-width text Sort, All Cooks switch | Grub Rank, Food Bible |
| Segmented views under search | — | Grub Rank *Dishes / All Cooks / Grub Folders* (December 11, 2026; Folders while `dish_collections` is on), Recipe Box *Recipes / Components / Saved* (January 1, 2027) |
| `ComponentPicker` + `ComponentRow`, `RecipeAIDisclosure` (January 1, 2027) | — | Build a Dish and Swap share one picker with New Component at the top; the one AI notice is shared by Paste Recipe, New Component and Build a Dish |
| `SGContentState` / `SGLoadingState` | 7 bespoke empty views and 15 page spinners | Social screens, The Pass, Food Bible, folders |
| `SGPhotoViewer` (`sgOpensPhotoViewer`) | — | Dish page hero, post Dish Details hero |
| `FolderGrid` / `FolderCard` / `DishVariationsSection` | — | Grub Rank Dish Variations, Dish page *Variations* section (*Explore Risotto*) |
| `SGLaunchView` (Nov 21: wordmark + breathing red dots) | Sign-up story flashing before restore; spinner + "Loading" labels; a separate "Opening Rankings" state | System launch screen → session restore → library open → The Pass, as one continuous screen |
| `ScoreUnlockProgressBanner` (compact) | Tall unlock card | Grub Rank, My Kitchen |
| `SGToast` (StayGrubbyComponents; December 13, 2026) | `SGUndoToast`; the result-screen "Posting to The Pass is pending" card | Combine Dishes *Undo* (10 s); app-wide The Pass posting feedback "Dish posted" (2.5 s) / "Not posted · Retry" (6 s). Bottom, one line, optional 44 pt action, VoiceOver announcement, Reduce Motion fades; never a card or modal |

### 13.3 Interaction conventions

- **Tabs** open the same way: header → search → views (segmented) → filters → content.
- **+** is always at the right of the tab bar, a red circle apart from the pages (December 29, 2026), and opens the same Create sheet everywhere (December 28, 2026). No page has its own +.
- **Filters** scroll horizontally; one clear X at the end of the chips; **Sort** is the circular button pinned beside them with that screen's options.
- **Rows and cards** open their exact destination (Dish by ID, folder, post); photos inside a row never steal the row's tap. Photo viewing happens on detail pages.
- **Utilities** (notifications, people, settings, share, ⋯) are neutral circles; only the create action is red.
- **Empty / loading / error** always use `SGContentState` / `SGLoadingState`, with at most one prominent action.

### 13.4 Screen inventory and status

| Area | Screen | Status |
| --- | --- | --- |
| Shell | Tab bar, tab headers | Unified (§13.2) |
| Launch | System launch screen, restore, opening story, sign-in | **Nov 21:** the system launch screen (`UILaunchScreen`: `LaunchBackground` white / #171615, `LaunchWordmark` 160 pt) and `SGLaunchView` draw the same centred wordmark, so launch, session restore and library opening read as one screen with a quiet three-dot pulse (fades in after ~0.35 s; still with Reduce Motion; label is VoiceOver-only). Until this launch's restore finishes the gate shows that screen, so signed-in owners never see the sign-up story; signed-out, failed and offline launches then show the gate once. No artificial delay, no network request of its own. Opening story and Sign in with Apple unchanged |
| Grub Rank | Dishes / All Cooks / Grub Folders, filters, folder page | Unified; Dishes (default) shows one row per Dish at its best cook, numbered 1, 2, 3… among Dishes; All Cooks lists every ranked cook at its global rank |
| Grub Rank | Rank a Dish form, comparison, result | Form gained existing-Dish prompt and folders; comparison/result preserved (frozen) |
| Dish | Dish page, Cooks, Separate Cooks, Folders | Unified header position (#N in Grub Rank), Explore folder, Separate Cooks, photo viewer |
| Food Bible | Library, Saved, filters, + | Unified; Recipe tab links to Dish details by ID |
| Food Bible | Recipe reader/editor/import | Reviewed: already on shared sections/buttons; type roles centralized. No layout change (Recipe editor is protected) |
| The Pass | Feed, cards, comments, Dish Details | Header and states unified; card layout from the master milestone kept; Dish Details hero opens the viewer |
| My Kitchen | Profile, statistics, Signature Dishes, folders | Header unified; statistics as tiles; compact unlock banner |
| Social | Sous Chefs, profiles, Tickets, settings, privacy | Loading/empty states unified; navigation-bar screens (pushed) keep system back buttons |
| Sheets | Editors, pickers, confirmations | Cancel left / primary right; destructive confirmations use `Delete …` wording (§7) |

### 13.5 Remaining inconsistencies and intentional exceptions

- **Signature Dishes lists cooks** (two Harissa Chicken cooks can both be #1 and #2) while All Dishes lists Dishes. The trio feeds the protected share card renderer; changing it to Dishes is an owner decision (recommended).
- Recipe photos, avatars and The Pass card photos don't open the viewer yet: the card's tap opens Dish Details by design, and Recipe/avatar photos load inside components that own their cache. Next pass.
- Pushed detail screens keep the system navigation bar (back, title, ⋯); tab roots use the inline header. Intentional.
- Comparison, ranking result and share cards are frozen designs (Preserve §11).
- Thumbnail placeholders at 44 pt show no wordmark (too small to read); larger placeholders do.
- 53 raw font sizes remain for emoji/icon/score special cases.

## 11. Preserve

Comparison screen; Initial Reaction; re-rank reuse of the ranking flow; #1 hero; editorial rank presentation; Signature Dishes trio; `ScoreColor` semantics; score lock; exported share cards (1080 × 1350 photo, 1080 × 1080 no-photo, Top 3 1080 × 1350); Send to Sous Chefs; Tag avatar interaction and eight-person limit; Comments mechanics; Recipe reader typography; serving scaling; Rank My Version; ingredient editing, paste/import, parser/reorder architecture; creator/source disclosure; canonical wordmark; cream/charcoal/red identity; accessibility targets; four-tab structure; chronological The Pass; Hands 🙌; standard Delete wording; Delete Account; Privacy Policy reader; "Your taste decides".

## 12. Verification for UI changes

Follow AGENTS.md: build, directly affected UI tests and focused Simulator inspection in light/dark and at an accessibility text size for small UI; targeted Simulator flow verification for navigation/flow changes. Debug review fixtures require `--ui-test-store <UUID>` (isolated store and media root) and are compile-time excluded from Release; see [fixture rules](STAYGRUBBY_ARCHITECTURE.md#debug-fixtures-and-test-safety).

**Stage A verification (November 7, 2026).** Debug build; 20 focused UI tests passed (score unlock, Kitchen/Account, Signature alignment, Tickets read-all, Food Bible empty state, Recipe share/Send, Dish Detail actions, re-rank result); full unit suite 390/396 with 6 failures that are pre-existing or order-dependent (see [architecture — Verification](STAYGRUBBY_ARCHITECTURE.md#verification)). Simulator review of Grub Rank, Dish Detail, Food Bible, Recipe Detail, The Pass, Tickets and My Kitchen in light and dark, locked and unlocked scores, missing photos, and accessibility text size.

**Stage B verification (November 7, 2026).** Debug build; unit suite unchanged from the documented baseline (390/396). UI: 29 affected tests run after updating them to the new Filters sheet / Sort & View structure (no assertion removed; group-count checks now read the sheet rows); 24 pass, including: discovery search/filter/creation, Polish result + Avoid flows, score calibration, review-environment sheet scaling, Signature and browse controls, Food Bible filters/sorting, display-mode persistence, large-type branding. Five failures are pre-existing (see [architecture — Verification](STAYGRUBBY_ARCHITECTURE.md#verification)); the Cuisine filter path they cannot reach was verified by hand. Simulator: Grub Rank populated/locked/empty, Filters sheet and group pages, active filters, Sort & View, search, All Versions, Food Bible + Filters, Details → Dietary editor, light/dark, accessibility text size.

**Stage B owner-revision verification (November 7, 2026).** Debug build; unit suite 391/396 (the documented baseline minus the DishSource failure, resolved by restoring Halal). UI: 31 affected tests run; 24 pass after updating helpers to the direct chips and the All Versions switch, moving `CookingUITests`' All Versions step after its first cook (empty libraries show no controls), expecting Halal, and adding a guarded single-select retry while a group sheet settles. Seven failures are pre-existing and fail identically on `941a949` (see [architecture — Verification](STAYGRUBBY_ARCHITECTURE.md#verification)). Simulator: populated Grub Rank light/dark, active Avoid chip with ✕, All Versions on/off, accessibility text size (chips wrap 2×2, toggle below Sort), Food Bible Filters without Photo, New Dish → Details → Dietary (Diet / Certification groups, no note).

**Stage B final owner correction (November 8, 2026).** Course and Cuisine browse filters became sets (browse-only `CookingFilters` state, never stored; no Dish/Cook metadata change). `CuisineOptions` gained a filter mode (multi-select toggles, group Clear, Done) while editors keep single choice that dismisses. Chips dropped the visible count; the Clear All slot is reserved. Verified by unit tests (multi-course OR keeps global ranks; suite 391/396, the documented baseline) and `CookingDiscoveryUITests` asserting the sheet stays open across selections and that chip, Sort and All Versions frames are identical before and after activation (13 affected UI tests: 12 pass, 1 pre-existing Edit Cook failure). Simulator: light Course (Main + Side) and Cuisine (two choices) stay open until Done, red chip without count, ✕ in its reserved slot, ✕ clears all with no movement; dark accessibility size with Avoid active keeps the 2×2 grid unchanged.
