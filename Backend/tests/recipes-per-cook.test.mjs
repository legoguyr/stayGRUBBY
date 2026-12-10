// Recipes tied to cooks (DISH_ORGANIZATION_PLAN §4a; owner-approved December 10, 2026). Rebuilds the
// hosted head (every earlier migration, whose patched function bodies equal production by md5), applies
// ONLY this migration and checks: no existing row changes; a cook's Recipe pointer syncs, survives older
// clients and exports; one Dish can hold several Recipes; `recipes dish` lists them with the first kept
// for shipped builds; share options prefer the cook's own Recipe; Restore reattaches to a live Dish.
// Never touches a hosted project.
import { fixture } from './social-harness.mjs';
import { readFile, readdir } from 'node:fs/promises';
import { randomUUID, createHash } from 'node:crypto';

const dir = new URL('../../supabase/migrations/', import.meta.url);
const migration = (await readdir(dir)).find(f => f.endsWith('_recipes_per_cook.sql'));
const { db, users, actor, rpc, cooking, check, rejects, finish } = await fixture({ before: migration });
const owner = users[0].id;
const content = title => ({ title, ingredients: ['rice'], steps: ['Stir'] });

const fingerprint = async () => {
 await db.exec('reset role');
 const parts = [];
 for (const [table, order] of [['dishes', 'id'], ['cooking_attempts', 'id'], ['ranked_items', 'id'], ['comparisons', 'id'], ['recipes', 'id'], ['recipe_revisions', 'recipe_id,revision'], ['recipe_cooks', 'id']])
  parts.push(createHash('sha256').update(JSON.stringify((await db.query(`select to_jsonb(t) - 'recipe_id' j from staygrubby.${table} t order by ${order}`)).rows)).digest('hex'));
 return parts.join('/');
};
const apply = async (account, upserts) => {
 const revision = (await db.query('select sync_revision n from staygrubby.accounts where id=$1', [account])).rows[0].n;
 const payload = Buffer.from(JSON.stringify({ upserts, deletions: [], photoCollectionVersion: 1 }));
 return (await db.query('select api.apply_cooking_operation($1::jsonb) result', [JSON.stringify({ operationID: randomUUID(), storeID: randomUUID(), accountID: account, kind: 'editCook', payload: payload.toString('base64'), payloadHash: createHash('sha256').update(payload).digest('hex'), expectedRevision: Number(revision) })])).rows[0].result;
};
const record = data => ({ reference: { entity: 'attempt', key: data.id }, data: Buffer.from(JSON.stringify(data)).toString('base64') });
const graph = async () => (await db.query('select api.open_account_library() result')).rows[0].result.graph;
const cookData = async id => (await graph()).attempts.find(a => a.id === id);

try {
 const md5 = async f => (await db.query(`select md5(pg_get_functiondef('${f}'::regprocedure)) m`)).rows[0].m;
 await db.exec('reset role');
 // Read-only md5s from the hosted project (ayjflxstqmnuoiphbyek), December 10, 2026.
 check(await md5('staygrubby.apply_cooking_operation_model_legacy(jsonb)') === 'e1895dec89c589e8275badca17ce10ab'
  && await md5('staygrubby.open_account_library()') === '565ba679eb354e17655d02a11de3e85b'
  && await md5('staygrubby.recipe_api_before_diet_index(text,jsonb)') === '8f7ce108addcbe1d9f77767aabeff286'
  && await md5('staygrubby.recipe_library_api(text,jsonb)') === 'f9952037f3a1685f9e4c7cf46dd1662d'
  && await md5('staygrubby.owned_recipe_share_option(jsonb)') === '0c57f79b5508bb31a01c6b55a6af9ecf',
  'Rehearsal predecessor equals the hosted functions');

 const { attempts } = await cooking(0, 3);
 await cooking(1, 1);
 await db.exec('reset role');
 const dishOf = async a => (await db.query('select dish_id from staygrubby.cooking_attempts where id=$1', [a])).rows[0].dish_id;
 const [mushroom, butternut, pea] = [await dishOf(attempts[0]), await dishOf(attempts[1]), await dishOf(attempts[2])];
 const [mushroomRecipe, butternutRecipe] = [randomUUID(), randomUUID()];
 await actor(0);
 await rpc('recipes', 'save', { recipeID: mushroomRecipe, recipeDishID: mushroom, recipe: content('Mushroom Risotto'), visibility: 'private' });
 await rpc('recipes', 'save', { recipeID: butternutRecipe, recipeDishID: butternut, recipe: content('Butternut Squash Risotto'), visibility: 'private' });
 await rejects(() => rpc('recipes', 'set_dish', { recipeID: butternutRecipe, recipeDishID: mushroom }), 'PT409');

 const before = await fingerprint();
 await db.exec(await readFile(new URL(migration, dir), 'utf8'));
 check(await fingerprint() === before, 'The migration rewrites no Dish, cook, ranking, comparison or Recipe row');

 // Sync: the pointer round-trips, older clients keep it, null clears it, bad values are refused.
 await actor(0);
 const base = await cookData(attempts[1]);
 check(base.recipeID === null, 'Existing cooks export no Recipe');
 await apply(owner, [record({ ...base, recipeID: butternutRecipe })]);
 check((await cookData(attempts[1])).recipeID === butternutRecipe, 'A cook stores and exports its Recipe');
 const { recipeID: _omit, ...legacy } = await cookData(attempts[1]);
 await apply(owner, [record({ ...legacy, versionTitle: 'Brown butter' })]);
 const kept = await cookData(attempts[1]);
 check(kept.recipeID === butternutRecipe && kept.versionTitle === 'Brown butter', 'An older client that omits the key keeps the Recipe');
 await rejects(() => apply(owner, [record({ ...kept, recipeID: 'not-a-uuid' })]), '22023');
 await rejects(() => apply(owner, [record({ ...kept, recipeID: 7 })]), '22023');
 await apply(owner, [record({ ...kept, recipeID: null })]);
 check((await cookData(attempts[1])).recipeID === null, 'Null clears it');
 await apply(owner, [record({ ...kept, recipeID: butternutRecipe })]);

 // Another account can't see or use the pointer.
 await actor(1);
 check(!(await graph()).attempts.some(a => a.id === attempts[1]), 'Another account never receives the cook');
 await actor(0);

 // Combine: both Recipes now live under one Dish; the Dish lists both, the first is kept for shipped builds.
 await rpc('recipes', 'set_dish', { recipeID: butternutRecipe, recipeDishID: mushroom });
 const dish = await rpc('recipes', 'dish', { dishID: mushroom });
 check(dish.recipes.length === 2 && new Set(dish.recipes.map(r => r.id)).size === 2
  && [mushroomRecipe, butternutRecipe].includes(dish.recipe.id) && dish.recipes[0].id === dish.recipe.id, 'A Dish lists every Recipe; the first stays in `recipe`');
 check((await rpc('recipes', 'dish', { dishID: pea })).recipe === null && (await rpc('recipes', 'dish', { dishID: pea })).recipes.length === 0, 'A Dish without Recipes lists none');
 check((await rpc('recipes', 'get', { recipeID: butternutRecipe })).dishID === mushroom, 'The Recipe card carries its new Dish');

 // Share options: the cook's own Recipe beats the Dish's; ambiguous Dish Recipes offer none.
 await db.exec('reset role');
 await db.query('update staygrubby.cooking_attempts set dish_id=$2, sequence_number=2 where id=$1', [attempts[1], mushroom]);
 await db.query('update staygrubby.cooking_attempts set dish_id=$2, sequence_number=3 where id=$1', [attempts[2], mushroom]);
 await actor(0);
 check((await rpc('recipes', 'share_options', { attemptID: attempts[1] })).recipe?.id === butternutRecipe, 'Sharing the Butternut cook offers its own Recipe');
 check((await rpc('recipes', 'share_options', { attemptID: attempts[2] })).recipe === null, 'A cook on a Dish with several Recipes and no tie offers none');
 await rpc('recipe_library', 'unlink_dish', { recipeID: butternutRecipe });
 check((await rpc('recipes', 'share_options', { attemptID: attempts[2] })).recipe?.id === mushroomRecipe, 'With one Dish Recipe, untied cooks still offer it');

 // Restore reattaches whenever the Dish exists, even if it has another Recipe.
 await rpc('recipes', 'set_dish', { recipeID: butternutRecipe, recipeDishID: mushroom });
 await rpc('recipes', 'delete', { recipeID: butternutRecipe });
 const restored = await rpc('recipe_library', 'restore', { recipeID: butternutRecipe });
 check(restored.dishReattached === true && restored.recipe.dishID === mushroom, 'Restore reattaches to a Dish that has another Recipe');
 check((await cookData(attempts[1])).recipeID === butternutRecipe, 'The cook keeps pointing at the restored Recipe');
 // A removed Dish is still refused.
 await db.exec('reset role');
 await db.query('update staygrubby.dishes set deleted_at=now() where id=$1', [pea]);
 await actor(0);
 await rejects(() => rpc('recipes', 'set_dish', { recipeID: butternutRecipe, recipeDishID: pea }), 'PT409');
 await finish();
} catch (error) { console.error(error); process.exit(1); }
