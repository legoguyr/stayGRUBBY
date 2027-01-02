// Recipe Components and Made with (RECIPE_COMPONENTS_PLAN.md). Rebuilds every earlier migration, applies
// only this one, and checks: no existing row changes; a Component never gets a Dish (even when a shipped
// build cooks it); shipped builds can't erase the marks; credit and version pins are the server's;
// candidates respect visibility and blocks and put the owner's own first. Never touches a hosted project.
import { fixture } from './social-harness.mjs';
import { readFile, readdir } from 'node:fs/promises';
import { randomUUID, createHash } from 'node:crypto';

const dir = new URL('../../supabase/migrations/', import.meta.url);
const migration = (await readdir(dir)).find(f => f.endsWith('_recipe_components.sql') && f > '2027');
const { db, users, actor, rpc, cooking, check, rejects, finish } = await fixture({ before: migration });
const body = (title, extra = {}) => ({ title, ingredients: ['2 cups salt'], steps: ['Stir'], ...extra });
const save = (id, recipe, extra = {}) => rpc('recipes', 'save', { recipeID: id, recipe, visibility: 'private', ...extra });
const component = (title, extra = {}) => body(title, { kind: 'component', ...extra });
const list = async (query, match) => (await rpc('recipes', 'components', { query, match })).entries;
const fingerprint = async () => {
 await db.exec('reset role');
 const parts = [];
 for (const table of ['recipes', 'recipe_revisions', 'recipe_cooks', 'dishes', 'cooking_attempts', 'ranked_items', 'comparisons', 'dish_recipe_links'])
  parts.push(createHash('sha256').update(JSON.stringify((await db.query(`select to_jsonb(t) j from staygrubby.${table} t order by to_jsonb(t)::text`)).rows)).digest('hex'));
 return parts.join('/');
};

try {
 for (let n = 0; n < 4; n++) { await actor(n); await rpc('social_identity', 'save', { displayName: 'Cook ' + n, username: 'cook_' + n, discoverable: true }); }
 const { ranking } = await cooking(0, 2);
 await actor(0);
 const old = randomUUID(); await save(old, body('Old stew'));
 const before = await fingerprint();
 await db.exec(await readFile(new URL(migration, dir), 'utf8'));
 check(await fingerprint() === before, 'The migration rewrites no row');

 // The mark.
 await actor(0);
 const sauce = randomUUID();
 let card = await save(sauce, component('Tomato Sauce'), { recipeDishID: randomUUID() });
 check(card.content.kind === 'component' && card.dishID === null, 'A Component is a Recipe without a Dish, even when a Dish is asked for');
 card = await save(sauce, body('Tomato Sauce', { steps: ['Simmer'] }), { expectedRevision: 1 });
 check(card.content.kind === 'component' && card.revision === 2, 'A shipped build that omits the mark keeps it');
 await rejects(() => save(randomUUID(), body('Bad', { kind: 'dish' })), '22023');
 check((await rpc('recipes', 'set_dish', { recipeID: sauce, recipeDishID: randomUUID() })).dishID === null, 'Set Dish leaves a Component alone');
 let index = Object.fromEntries((await rpc('recipes', 'library_index', {})).entries.map(e => [e.recipeID, e]));
 check(index[sauce].kind === 'component' && !('kind' in index[old]), 'The library lists the mark only on Components');
 const dish = randomUUID(); await save(old, body('Old stew'), { expectedRevision: 1, recipeDishID: dish });
 await rejects(() => save(old, component('Old stew'), { expectedRevision: 2 }), 'PT409');

 // A shipped build cooks a Component: the cook keeps its own Dish and snapshot.
 const origin = randomUUID();
 const claim = await rpc('recipes', 'begin', { recipeID: sauce, originID: origin });
 await db.exec('reset role');
 const owner = users[0].id, newDish = randomUUID(), attempt = randomUUID();
 await db.query("insert into staygrubby.dishes(account_id,id,name,default_course_code,created_at_ref) values($1,$2,'Sauce night','main',1000)", [owner, newDish]);
 await db.query("insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values($1,$2,$3,'Sauce night',1000,0,1)", [owner, claim.itemID, ranking]);
 await db.query("insert into staygrubby.cooking_attempts(account_id,id,dish_id,ranked_item_id,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import) values($1,$2,$3,$4,'main',1,1000,1000,false)", [owner, attempt, newDish, claim.itemID]);
 await actor(0);
 await rpc('recipes', 'complete', { originID: origin });
 check((await rpc('recipes', 'get', { recipeID: sauce })).dishID === null, 'Cooking a Component never gives it a Dish');
 check((await rpc('recipes', 'cook', { attemptID: attempt })).usedRecipe.recipeID === sauce, 'The cook keeps its exact Recipe');

 // Others' Components: public by default, credit pinned by the server.
 await actor(1);
 const chimichurri = randomUUID(), secret = randomUUID();
 await save(chimichurri, component('Chimichurri', { ingredients: ['parsley', 'garlic'] }), { visibility: 'friends' });
 await save(secret, component('Secret Sauce'));
 await actor(0);
 let found = await list('steak with tomato and parsley');
 check(found[0].recipeID === sauce && found[0].mine && found.some(e => e.recipeID === chimichurri && e.creator.displayName === 'Cook 1' && !e.mine), 'Own match first, public ones included with their maker');
 check(!found.some(e => e.recipeID === secret), 'A private Component of someone else never appears');
 check((await list('parsley', true)).map(e => e.recipeID).join() === chimichurri, 'Typed search returns matches only');
 check((await list('', true)).length === 2, 'An empty search lists everything available');

 // Made with.
 const made = [{ recipeID: sauce, revision: 2, title: 'Tomato Sauce', batch: '1/2' }, { recipeID: chimichurri, revision: 1, title: 'Chimichurri', creatorName: 'Forged' }, { recipeID: secret, revision: 1, title: 'Secret Sauce' }];
 const dinner = randomUUID();
 card = await save(dinner, body('Dinner', { madeWith: made }));
 const [a, b, c] = card.content.madeWith;
 check(a.batch === '1/2' && a.revision === 2 && !a.creatorName, 'Own Component keeps its batch and version');
 check(b.creatorName === 'Cook 1', 'The server writes the maker, not the client');
 check(!('recipeID' in c) && c.title === 'Secret Sauce', 'A Component the person cannot open is a plain line');
 card = await save(dinner, body('Dinner, edited'), { expectedRevision: 1 });
 check(card.content.madeWith.length === 3 && card.content.madeWith[1].creatorName === 'Cook 1', 'A shipped build keeps Made with');
 index = Object.fromEntries((await rpc('recipes', 'library_index', {})).entries.map(e => [e.recipeID, e]));
 check(index[dinner].madeWith[0].recipeID === sauce, 'The library carries Made with for Used in');
 check((await list('tomato'))[0].uses === 1, 'Uses are counted');
 await rejects(() => save(randomUUID(), body('Bad', { madeWith: [made[0], made[0]] })), '22023');
 await rejects(() => save(randomUUID(), body('Bad', { madeWith: [{ title: '' }] })), '22023');
 await rejects(() => save(randomUUID(), body('Bad', { madeWith: [{ ...made[0], revision: 99 }] })), '22023');

 // Versions.
 await actor(1);
 await save(chimichurri, component('Chimichurri', { ingredients: ['cilantro'] }), { visibility: 'friends', expectedRevision: 1 });
 await actor(0);
 check((await rpc('recipes', 'component_version', { recipeID: chimichurri, expectedRevision: 1 })).content.ingredients[0] === 'parsley', 'The version a Dish was made with can be read');
 check((await rpc('recipes', 'component_version', { recipeID: chimichurri, expectedRevision: 2 })).content.ingredients[0] === 'cilantro', 'So can the current one');
 await rejects(() => save(randomUUID(), body('Stale', { madeWith: [made[1]] })), 'PT409');
 await actor(2);
 await rejects(() => rpc('recipes', 'component_version', { recipeID: chimichurri, expectedRevision: 1 }));
 await actor(0);
 card = await save(dinner, body('Dinner', { madeWith: [{ ...made[1], revision: 2 }] }), { expectedRevision: 2 });
 check(card.content.madeWith.length === 1 && card.content.madeWith[0].revision === 2, 'Choosing the current version or swapping replaces the list');
 card = await save(dinner, body('Dinner', { madeWith: [] }), { expectedRevision: 3 });
 check(!('madeWith' in card.content), 'An empty list clears it');
 await rpc('recipes', 'restore', { recipeID: dinner, sourceRevision: 2, expectedRevision: 4 });
 check((await rpc('recipes', 'get', { recipeID: dinner })).content.madeWith.length === 3, 'Recipe History brings it back');

 // Blocks and going private.
 await db.exec('reset role');
 const visible = (await db.query('select staygrubby.recipe_visible($1,$2) v', [users[2].id, chimichurri])).rows[0].v;
 check(visible, 'Public before the block');
 await actor(2); await rpc('social_people', 'block', { peerID: users[1].id });
 check(!(await list('chimichurri')).some(e => e.recipeID === chimichurri), 'A blocked pair never sees each other\'s Components');
 await actor(1); await save(chimichurri, component('Chimichurri'), { visibility: 'private', expectedRevision: 2 });
 await actor(0);
 await rejects(() => rpc('recipes', 'component_version', { recipeID: chimichurri, expectedRevision: 1 }));

 // Delete and restore keep the mark.
 await rpc('recipes', 'delete', { recipeID: sauce });
 check((await rpc('recipes', 'get', { recipeID: dinner })).content.ingredients.length === 1, 'A Dish outlives its Component');
 card = (await rpc('recipe_library', 'restore', { recipeID: sauce })).recipe;
 check(card.content.kind === 'component' && card.dishID === null, 'Recently Deleted restores a Component');
 await db.exec('reset role;set role anon');
 await rejects(() => rpc('recipes', 'components', {}));
} finally { await finish(); }
