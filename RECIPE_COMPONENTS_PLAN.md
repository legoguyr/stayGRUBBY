# Recipe Components and Build a Dish

**Status:** Owner-approved January 1, 2027 ("Yeah I like that"). Server **deployed** (migration `20270101231800_recipe_components`, `recipe-import` version 10); app **implemented** on `claude/project-thread-8djm7w`, not released. Owner iPhone acceptance pending.

Owner request (Guy, January 1, 2027): a Recipe section for fundamentals or components (a tomato sauce, a steak), using the existing AI, feeding a "create a Dish" flow where you select components to make the Dish's Recipe.

Mockups: [StayGrubby Components mockups](https://claude.ai/artifact/STAGBwDtaggGNZTSKW69Md) (private to Guy).

## 1. What a Component is

A **Component** is an ordinary Recipe with one extra mark. It is not a new kind of record.

- It keeps everything Recipes already have: photo, yield, scaling, Recipe History, sharing, saving, Recently Deleted, and anything added to Recipes later (videos).
- **It is a Recipe only** (owner): never a Dish, never ranked, no score, never in Grub Rank. To rank a plain steak, build a Dish from that one Component.
- It is created as a Component. A part of an existing Recipe becomes one through *Take it from a Recipe you have*, which makes a new Recipe.

**Where it lives (owner-approved).** The **Recipe Box** page returns as its own tab: **Recipes · Components · Saved**. Grub Rank goes back to ranked food only: **Dishes · All Cooks**. Reason: Components can't be ranked, so Grub Rank is the wrong home. This reverses the December 16, 2026 merge of the Food Bible tab into Grub Rank. The bar then holds The Pass · Grub Rank · Recipe Box · My Kitchen plus the separate red +, which is the most that fits; a separate Discover tab would not also fit.

**Naming.** A Recipe already has internal parts, `RecipeComponent` in code, called **sections** in the app. Keep the code name and never call a section a Component in the interface. The mark is the content key `kind: "component"` (`RecipeContent.isComponent`).

## 2. How a Component relates to a Dish's Recipe

The Dish's Recipe holds its **own full copy** of the ingredients and steps, plus a short **Made with** list: `{title, recipeID, revision, batch, creatorName}` (the server writes the credit name; 20 lines at most).

- **The list sits on the Recipe, not on its sections.** Since December 17, 2026 the AI organizes a Recipe by cooking stage ("While the sauce simmers"), not one section per element, so a section often mixes two Components. A link per section would be wrong or would forbid the better cooking order.
- **Old Dishes never change by themselves.** Editing the sauce leaves every Dish as it was, and cook snapshots stay frozen.
- **The owner chooses the version** (owner). When a Component has a newer revision, its Made with line offers **When you made it** and **Current version** with the changed lines highlighted. Nothing changes until one is picked. *When you made it* reads the pinned revision, so it can be picked again later.
- **Swap** (owner) replaces a Component with another one, or with a new one made on the spot.
- Picking another version or swapping rebuilds a draft and opens it for review, because the steps are interleaved and may have been edited. The Recipe is written again from its Components, so wording typed in by hand is not carried over; the page says so first. Saving makes a new Recipe revision; the old one stays in Recipe History. With *Keep Them as Separate Sections* the change needs no AI.
- **Past cooks keep what they were made with**: `recipe_cooks` snapshots are never rewritten.
- Deleting or unsharing a Component leaves the Dish's Recipe complete. The Made with line becomes plain text.

## 3. Flows

| Flow | Steps |
| --- | --- |
| New Component | Recipe Box → Components → **New Component**, or *Just one part, like a sauce…* under New Recipe, or the first row of the Component picker. Create with AI or Write It Myself, then the existing review and Save |
| Just a name | One line of 80 characters or fewer is a name; anything longer is the person's own text and is only organized. "cast iron steak, medium rare" gives an AI starting point to edit. New prompt mode: today's prompt only organizes text the user supplied and is told not to invent amounts |
| Take it from a Recipe you have | Choose sections of an existing Recipe; they are copied into a new Component draft without AI, keeping the source and original creator. The original Recipe is unchanged |
| Build a Dish | + → **Build a Dish** (or from Recipe Box): pick Components → name, amounts, anything else → **Put It Together** → review → Save → existing *Rank it now?* |
| Describe It | Build a Dish → **Describe It** ("steak dinner with something bright"): the database finds Components the person can open (theirs first, never only theirs), the AI returns a few directions, and each part offers options, best first. A suggested part nobody has made opens New Component with its name |
| Keep Them as Separate Sections | Same flow without AI: one section per Component, in the chosen order |

**AI boundary.** The app scales amounts with `RecipeScaling` before sending, then checks that every scaled ingredient is present in the draft and flags any that are missing or changed. The AI only orders and merges the work. Same provider, key, consent notice, retry and fallback rules as Paste Recipe; if it is unavailable, separate sections still work. Describe It sends the description plus the names and main ingredients of up to 60 Components the person can open; never an ID or a person's name. The app says this on the page. The database ranks the candidates and the AI can only point at positions in that list, so it cannot invent a Component.

## 4. Other cooks' Components

The picker and Describe It include public Components from other cooks (blocks respected). A saved Component stays its creator's (the existing saved reference). Using one puts "Chimichurri by Maria" on the Made with line. The Recipe's single **original creator** credit is unchanged: the person who built the Dish owns it, and each Component credits its own creator on its line. Access is rechecked when opening it.

## 5. What was built

| Piece | State |
| --- | --- |
| Database | `20270101231800_recipe_components`, additive and deployed: content keys `kind` and `madeWith` (validated), both in `library_index` and `profile_index`, and the read actions `components` (find) and `component_version` (a pinned revision) |
| Older app versions | They resend content without the new keys, so a save without them keeps the stored values; the new app sends an empty list to clear. Completing a cook never gives a Component a Dish identity |
| Newest version | A newly added line for someone else's Component must name its current revision (`PT409` otherwise) |
| `recipe-import` | Version 10, deployed: added modes `name`, `combine`, `ideas`; the existing mode, schema and validation are untouched |
| App | Recipe Box tab, Components, New Component, Build a Dish, Made with and Used in. Files: `RecipeMadeWith`, `NewComponentView`, `ComponentPicker`, `BuildDishFlow`, `MadeWithViews`, `RecipeBoxView` |
| Gate | None, by decision: the server was live before any build contained the app part, and a flag would only delay a new tab |

Limits that already apply: 20 sections, 100 ingredients, 100 steps, 40 KB per AI request. Ranking, score unlocking and The Pass are untouched.

**Per-cycle check.** No new table, column or index: a Component is a Recipe row, so growth and retention are those of Recipes. The Made with lists record which building blocks people really combine, which is useful to later recommendations without collecting anything more. Before release, confirm the Privacy Policy's AI paragraph covers sending Component names and main ingredients, including other cooks' public ones.

## 6. Decisions (owner, January 1, 2027)

- Components are Recipes only and are not ranked.
- Everything is based on the existing Recipe, in a different section: the **Recipe Box** tab, with Grub Rank back to Dishes and All Cooks.
- When a Component changes, show the version when made and the current version, and let the person choose. A new Component can be swapped in.
- Build a Dish has two ways in: pick by hand, with New Component in the same menu, or describe it and choose between a few directions. The person's own Components come first but better ones from others are offered.
