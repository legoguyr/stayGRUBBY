# Recipe Components and Build a Dish

**Status:** Planned (January 1, 2027, Claude; owner request). Design and mockups only. No code, flag, migration or prompt change is authorized yet. Owner answers of January 1, 2027 are recorded in §6.

Owner request (Guy, January 1, 2027): a Recipe section for fundamentals or components (a tomato sauce, a steak), using the existing AI, feeding a "create a Dish" flow where you select components to make the Dish's Recipe.

Mockups: [StayGrubby Components mockups](https://claude.ai/artifact/STAGBwDtaggGNZTSKW69Md) (private to Guy).

## 1. What a Component is

A **Component** is an ordinary Recipe with one extra mark. It is not a new kind of record.

- It keeps everything Recipes already have: photo, yield, scaling, Recipe History, sharing, saving, Recently Deleted, and anything added to Recipes later (videos).
- **It is a Recipe only** (owner): never a Dish, never ranked, no score, never in Grub Rank. To rank a plain steak, build a Dish from that one Component.
- It is created as a Component. A part of an existing Recipe becomes one through *Take it from a Recipe you have*, which makes a new Recipe.

**Where it lives (recommended, owner to confirm).** The **Recipe Box** page returns as its own tab: **Recipes · Components · Saved**. Grub Rank goes back to ranked food only: **Dishes · All Cooks**. Reason: Components can't be ranked, so Grub Rank is the wrong home. This reverses the December 16, 2026 merge of the Food Bible tab into Grub Rank. The bar then holds The Pass · Grub Rank · Recipe Box · My Kitchen plus the separate red +, which is the most that fits; a separate Discover tab would not also fit.

**Naming.** A Recipe already has internal parts, `RecipeComponent` in code, called **sections** in the app. Keep the code name and never call a section a Component in the interface. Use `isReusable` (or similar) in code for the new mark.

## 2. How a Component relates to a Dish's Recipe

The Dish's Recipe holds its **own full copy** of the ingredients and steps, plus a short **Made with** list: `{recipeID, revision, title, batch}`.

- **The list sits on the Recipe, not on its sections.** Since December 17, 2026 the AI organizes a Recipe by cooking stage ("While the sauce simmers"), not one section per element, so a section often mixes two Components. A link per section would be wrong or would forbid the better cooking order.
- **Old Dishes never change by themselves.** Editing the sauce leaves every Dish as it was, and cook snapshots stay frozen.
- **The owner chooses the version** (owner). When a Component has a newer revision, its Made with line offers **When you made it** and **Current version** with the changed lines highlighted. Nothing changes until one is picked. *When you made it* reads the pinned revision, so it can be picked again later.
- **Swap** (owner) replaces a Component with another one, or with a new one made on the spot.
- Picking another version or swapping rebuilds a draft and opens it for review, because the steps are interleaved and may have been edited. Saving makes a new Recipe revision; the old one stays in Recipe History. With *Keep Them as Separate Sections* the change needs no AI.
- **Past cooks keep what they were made with**: `recipe_cooks` snapshots are never rewritten.
- Deleting or unsharing a Component leaves the Dish's Recipe complete. The Made with line becomes plain text.

## 3. Flows

| Flow | Steps |
| --- | --- |
| New Component | New Recipe gains **For a Dish / Component**. Create with AI or Write It Myself, then the existing review and Save |
| Just a name | "cast iron steak, medium rare" gives an AI starting point to edit. New prompt mode: today's prompt only organizes text the user supplied and is told not to invent amounts |
| Take it from a Recipe you have | AI pulls the sauce out of an existing Recipe into a new Component draft. The original Recipe is unchanged |
| Build a Dish | + → **Build a Dish** (or from Recipe Box): pick Components → name, amounts, anything else → **Put It Together** → review → Save → existing *Rank it now?* |
| Keep Them as Separate Sections | Same flow without AI: one section per Component, in the chosen order |

**AI boundary.** The app scales amounts with `RecipeScaling` before sending, then checks that every scaled ingredient is present in the draft and flags any that are missing or changed. The AI only orders and merges the work. Same provider, key, consent notice, retry and fallback rules as Paste Recipe; if it is unavailable, separate sections still work.

## 4. Sous Chefs' Components (second step)

A saved Component stays its creator's (the existing saved reference). Using one puts "Chimichurri by Maria" on the Made with line. The Recipe's single **original creator** credit is unchanged: the person who built the Dish owns it, and each Component credits its own creator on its line. Access is rechecked when opening it.

## 5. What has to be built

| Piece | Work |
| --- | --- |
| Database | One additive migration: a boolean on `recipes` (default off), the mark in `library_index`, and a validated optional `madeWith` key in `recipe_content` |
| Older app versions | `recipe_content` drops unknown keys and older apps resend content without them. On save, the server must keep the stored `madeWith` when the key is absent; the new app sends an empty list to clear it. Older apps show Components as ordinary Recipes without a Dish, and could still rank one: completing a cook must not give a Component a Dish identity, so the server sends that cook to its own new Dish |
| `recipe-import` | Two added modes (write from a name, put together); existing mode, schema and validation untouched |
| App | Recipe Box tab and Components list, New Recipe selector, Build a Dish flow, Made with and Used in rows. All from shared pieces (`CookbookRow`, `SGFilterRail`, `SGSelectionRow`, `RecipePage`, `RecipeEditor`) |
| Gate | A new `FeatureFlag`, off until the migration is live |

Limits that already apply: 20 sections, 100 ingredients, 100 steps, 40 KB per AI request. Ranking, score unlocking and The Pass are untouched.

**Order:** (1) mark, list and New Component; (2) Build a Dish with separate sections; (3) Put It Together, just a name, take from a Recipe; (4) version choice and Swap; (5) Sous Chefs' Components.

## 6. Decisions (owner, January 1, 2027)

- **Decided:** Components are Recipes only and are not ranked.
- **Decided:** everything is based on the existing Recipe, in a different section.
- **Decided:** when a Component changes, show the version when made and the current version, and let the person choose. A new Component can be swapped in.
- **Open:** the section's home. Recommended: the Recipe Box tab (§1).
- **Not yet given:** approval to build.
