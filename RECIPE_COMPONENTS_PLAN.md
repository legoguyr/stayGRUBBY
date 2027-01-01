# Recipe Components and Build a Dish

**Status:** Planned (January 1, 2027, Claude; owner request). Design and mockups only. No code, flag, migration or prompt change is authorized yet. Owner answers still open are marked **Open**.

Owner request (Guy, January 1, 2027): a Recipe section for fundamentals or components (a tomato sauce, a steak), using the existing AI, feeding a "create a Dish" flow where you select components to make the Dish's Recipe.

Mockups: [StayGrubby Components mockups](https://claude.ai/artifact/STAGBwDtaggGNZTSKW69Md) (private to Guy).

## 1. What a Component is

A **Component** is an ordinary Recipe with one extra mark. It is not a new kind of record.

- It keeps everything Recipes already have: photo, yield, scaling, Recipe History, sharing, saving, Recently Deleted, and anything added to Recipes later (videos).
- It has no Dish and no score. It appears under Grub Rank → Recipes → **Components**, not in the normal Recipes list, unless it also has a Dish.
- **Rank It** creates a Dish from it through the existing Rank My Version path. The Recipe then shows in both places.
- Any Recipe you own can be marked as a Component from its ⋯ menu, without copying it.

**Naming.** A Recipe already has internal parts, `RecipeComponent` in code, called **sections** in the app. Keep the code name and never call a section a Component in the interface. Use `isReusable` (or similar) in code for the new mark.

## 2. How a Component relates to a Dish's Recipe

The Dish's Recipe holds its **own full copy** of the ingredients and steps, plus a short **Made with** list: `{recipeID, revision, title, batch}`.

- **The list sits on the Recipe, not on its sections.** Since December 17, 2026 the AI organizes a Recipe by cooking stage ("While the sauce simmers"), not one section per element, so a section often mixes two Components. A link per section would be wrong or would forbid the better cooking order.
- **Old Dishes never change by themselves.** Editing the sauce leaves every Dish as it was, and cook snapshots stay frozen.
- **Use the New Version** appears on Made with when the Component has a newer revision. It rebuilds a draft from the new revision and opens it for review; it can't be a silent swap because the steps are interleaved and may have been edited.
- Deleting or unsharing a Component leaves the Dish's Recipe complete. The Made with line becomes plain text.

## 3. Flows

| Flow | Steps |
| --- | --- |
| New Component | New Recipe gains **For a Dish / Component**. Create with AI or Write It Myself, then the existing review and Save |
| Just a name | "cast iron steak, medium rare" gives an AI starting point to edit. New prompt mode: today's prompt only organizes text the user supplied and is told not to invent amounts |
| Take it from a Recipe you have | AI pulls the sauce out of an existing Recipe into a new Component draft. The original Recipe is unchanged |
| Build a Dish | + → **Build a Dish** (or from Components): pick Components → name, amounts, anything else → **Put It Together** → review → Save → existing *Rank it now?* |
| Keep Them as Separate Sections | Same flow without AI: one section per Component, in the chosen order |

**AI boundary.** The app scales amounts with `RecipeScaling` before sending, then checks that every scaled ingredient is present in the draft and flags any that are missing or changed. The AI only orders and merges the work. Same provider, key, consent notice, retry and fallback rules as Paste Recipe; if it is unavailable, separate sections still work.

## 4. Sous Chefs' Components (second step)

A saved Component stays its creator's (the existing saved reference). Using one puts "Chimichurri by Maria" on the Made with line. The Recipe's single **original creator** credit is unchanged: the person who built the Dish owns it, and each Component credits its own creator on its line. Access is rechecked when opening it.

## 5. What has to be built

| Piece | Work |
| --- | --- |
| Database | One additive migration: a boolean on `recipes` (default off), the mark in `library_index`, and a validated optional `madeWith` key in `recipe_content` |
| Older app versions | `recipe_content` drops unknown keys and older apps resend content without them. On save, the server must keep the stored `madeWith` when the key is absent; the new app sends an empty list to clear it. Older apps show Components as ordinary Recipes without a Dish |
| `recipe-import` | Two added modes (write from a name, put together); existing mode, schema and validation untouched |
| App | Components chip and list, New Recipe selector, Build a Dish flow, Made with and Used in rows. All from shared pieces (`CookbookRow`, `SGFilterRail`, `SGSelectionRow`, `RecipePage`, `RecipeEditor`) |
| Gate | A new `FeatureFlag`, off until the migration is live |

Limits that already apply: 20 sections, 100 ingredients, 100 steps, 40 KB per AI request. Ranking, score unlocking and The Pass are untouched.

**Order:** (1) mark, list and New Component; (2) Build a Dish with separate sections; (3) Put It Together, just a name, take from a Recipe; (4) Use the New Version; (5) Sous Chefs' Components.

## 6. Decisions

- **Recommended, Open:** Components are not ranked; you rank the finished Dish (a steak can still be ranked as a Dish).
- **Recommended, Open:** improving a Component leaves existing Dishes alone and offers the new version.
- **Recommended, Open:** user-facing name **Components**.
