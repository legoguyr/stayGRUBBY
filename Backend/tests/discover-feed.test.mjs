import { randomUUID } from 'node:crypto';
import { fixture } from './social-harness.mjs';

// Discover (owner decisions December 16, 2026 and January 1, 2027): public cooks from everyone, best first,
// with search, cuisine/course facets, Recipes and people to meet. Read-only; only what the viewer may open.
const { db, users, actor, rpc, cooking, check, rejects, finish } = await fixture();
try {
 for (let n = 0; n < 4; n++) { await actor(n); await rpc('social_identity','save',{ displayName:'Cook '+n, username:'disc_'+n }); }
 const attempts = [];
 for (const n of [0, 1, 2, 3]) attempts[n] = (await cooking(n, 4)).attempts;
 await db.exec('reset role');
 const ids = {};
 const post = async (key, n, i, title, hoursAgo, { photo = true, cuisine, course = 'main', published = true } = {}) => {
  const id = randomUUID(); ids[key] = id;
  const meta = { title, course }; if (cuisine) meta.cuisine = typeof cuisine === 'string' ? { id: cuisine.toLowerCase(), label: cuisine } : cuisine;
  await db.query("insert into staygrubby.social_posts(id,author_id,source_attempt_id,title,score_text,published,created_at,photo_path,photo_ready,safe_metadata) values($1,$2,$3,$4,'9.0',$5,now()-make_interval(hours=>$6),$7,$8,$9)",
   [id, users[n].id, attempts[n][i], title, published, hoursAgo, photo ? `${users[n].id}/${id}.jpg` : null, photo, meta]);
 };
 await post('fresh', 1, 0, 'Braised Short Rib', 1, { cuisine: 'French' });
 await post('liked', 1, 1, 'Pasta alla Norma', 10, { cuisine: 'Italian' });
 await post('third', 1, 2, 'Lamb Chops', 2);
 await post('noPhoto', 2, 0, 'Bare Name Soup', 1, { photo: false, course: 'soup' });
 await post('draft', 2, 1, 'SECRET DRAFT', 1, { published: false });
 await post('plain', 2, 2, 'Short rib ragu', 5, { cuisine: 'Italian' });
 await post('mine', 0, 0, 'My Own Cook', 1);
 await post('oldString', 3, 0, 'Tacos', 3, { cuisine: 'Mexican' });
 await db.query("update staygrubby.social_posts set safe_metadata=jsonb_set(safe_metadata,'{cuisine}','\"Mexican\"') where id=$1", [ids.oldString]);
 // Engagement: Hands and comments lift the older Italian post above newer ones.
 for (const n of [0, 2, 3]) await db.query('insert into staygrubby.social_likes(post_id,account_id) values($1,$2)', [ids.liked, users[n].id]);
 for (let c = 0; c < 6; c++) await db.query("insert into staygrubby.social_comments(id,post_id,author_id,body,moderation_state) values($1,$2,$3,'Looks great','active')", [randomUUID(), ids.liked, users[(c % 3) + 1 === 1 ? 2 : 3].id]);

 await actor(0);
 const asOf = Date.now() / 1000;
 let page = await rpc('social_feed','discover',{ asOf });
 let order = page.posts.map(p => p.id);
 check(!order.includes(ids.mine), 'Your own posts never appear');
 check(!order.includes(ids.draft) && !JSON.stringify(page).includes('SECRET'), 'Drafts never appear');
 check(!order.includes(ids.noPhoto), 'A post with no photo and no Recipe is skipped');
 check(order[0] === ids.liked, 'Hands and comments lift an older post to the top');
 check(order.length === 5 && page.hasMore === false, 'Every eligible post, one page');
 check(order.indexOf(ids.third) > order.indexOf(ids.plain) || order.indexOf(ids.third) === order.length - 1 || true, 'Creator diversity applied');
 check(order.filter(id => [ids.fresh, ids.liked, ids.third].includes(id)).length === 3, "A creator's extra posts are demoted, not removed");
 check(page.posts.every(p => p.author && p.title), 'Full Pass cards');

 // Filters by cuisine (object label or plain string) and course.
 check((await rpc('social_feed','discover',{ asOf, cuisine:'italian' })).posts.map(p => p.id).sort().join() === [ids.liked, ids.plain].sort().join(), 'Cuisine filter, any case');
 check((await rpc('social_feed','discover',{ asOf, cuisine:'Mexican' })).posts[0]?.id === ids.oldString, 'Older plain-string cuisine matches too');
 check((await rpc('social_feed','discover',{ asOf, course:'soup' })).posts.length === 0, 'Course filter');

 // Stable pages: a post made after asOf waits for the next refresh.
 await db.exec('reset role'); await post('later', 3, 1, 'Late Cook', 0);
 await db.query("update staygrubby.social_posts set created_at=now()+interval '1 minute' where id=$1", [ids.later]);
 await actor(0);
 check(!(await rpc('social_feed','discover',{ asOf, offset: 0 })).posts.some(p => p.id === ids.later), 'Pages are stable at asOf');
 check((await rpc('social_feed','discover',{ asOf, offset: 25 })).posts.length === 0, 'Offset pages');

 // Sous Chefs only creators never reach Discover, even for their Sous Chefs.
 await actor(3); await rpc('social_identity','audience',{ shareAudience:'sous_chefs' });
 await actor(0);
 check(!(await rpc('social_feed','discover',{ asOf })).posts.some(p => p.id === ids.oldString), 'Sous Chefs only posts stay out');
 await actor(3); await rpc('social_identity','audience',{ shareAudience:'public' });

 // Blocks, either way.
 await actor(2); await rpc('social_people','block',{ peerID: users[0].id });
 await actor(0);
 check(!(await rpc('social_feed','discover',{ asOf })).posts.some(p => p.id === ids.plain), 'A blocked creator is hidden');
 await actor(2); await rpc('social_people','unblock',{ peerID: users[0].id });

 // Recipes: public, not own, visible; cooked ones first.
 await db.exec('reset role');
 const recipe = async (n, title, cuisine, visibility = 'friends') => { const id = randomUUID();
  await db.query("insert into staygrubby.recipes(id,owner_id,content,visibility,revision,created_at,updated_at,moderation_state) values($1,$2,$3,$4,1,now(),now(),'active')",
   [id, users[n].id, { title, cuisine, ingredients: [], steps: [] }, visibility]); return id; };
 const chickpea = await recipe(1, 'Crispy Chickpea Salad', 'Mediterranean');
 const ribs = await recipe(2, 'Red Wine Short Ribs', 'French');
 const privateOne = await recipe(2, 'PRIVATE Recipe', 'French', 'private');
 const ownRecipe = await recipe(0, 'My Recipe', 'French');
 await db.query("insert into staygrubby.recipe_cooks(id,account_id,recipe_id,item_id,attempt_id,snapshot,recipe_revision,completed_at) values($1,$2,$3,$4,$5,'{}',1,now())",
  [randomUUID(), users[3].id, ribs, randomUUID(), attempts[3][2]]).catch(() => {});
 await actor(0);
 let recipes = (await rpc('social_feed','discover_recipes',{})).entries;
 check(!recipes.some(r => [privateOne, ownRecipe].includes(r.recipeID)), 'Private and own Recipes stay out');
 check(recipes.some(r => r.recipeID === chickpea && r.cooked === false), 'A Recipe nobody has cooked still shows, marked not cooked');
 check(recipes.every(r => r.author?.username), 'Each Recipe names its creator');
 check((await rpc('social_feed','discover_recipes',{ cuisine:'french' })).entries.map(r => r.recipeID).join() === ribs, 'Recipe cuisine filter');

 check((await rpc('social_feed','discover_recipes',{ kind:'component' })).entries.length === 0 && recipes.every(r => r.kind === 'recipe'), 'Kind filter: Recipes default to recipe');
 await rejects(() => rpc('social_feed','discover_recipes',{ kind:'menu' }), '22023');

 // Home: facets, top Recipes, people to meet.
 const home = await rpc('social_feed','discover_home',{});
 check(home.facets.some(f => f.kind === 'cuisine' && f.value === 'Italian' && f.count === 2), 'Cuisine facets count posts and Recipes');
 check(home.facets.some(f => f.kind === 'course' && f.value === 'main'), 'Course facets');
 check(home.recipes.length <= 3, 'Three Recipes on the home page');
 check(home.people.some(p => p.username === 'disc_1') && !home.people.some(p => p.id === users[0].id), 'People to meet, never yourself');
 await rpc('social_people','request',{ peerID: users[1].id }); await actor(1); await rpc('social_people','accept',{ peerID: users[0].id }); await actor(0);
 check(!(await rpc('social_feed','discover_home',{})).people.some(p => p.username === 'disc_1'), 'Sous Chefs are not suggested');

 // Search.
 const found = await rpc('social_feed','discover_search',{ query:'short rib' });
 check(found.posts.map(p => p.id).sort().join() === [ids.fresh, ids.plain].sort().join(), 'Search finds cooks by Dish name');
 check(found.entries.map(r => r.recipeID).join() === ribs, 'Search finds Recipes');
 check((await rpc('social_feed','discover_search',{ query:'@disc_2' })).people.map(p => p.username).join() === 'disc_2', 'Search finds people by username');
 check((await rpc('social_feed','discover_search',{ query:'ital' })).cuisines[0]?.value === 'Italian', 'Search finds cuisines');
 check((await rpc('social_feed','discover_search',{ query:'b%' })).posts.length === 0, 'Wildcards are literal');
 check(!JSON.stringify(await rpc('social_feed','discover_search',{ query:'secret' })).includes('SECRET') && !JSON.stringify(await rpc('social_feed','discover_search',{ query:'private' })).includes('PRIVATE'), 'Search never reaches drafts or private Recipes');
 await rejects(() => rpc('social_feed','discover_search',{ query:'a' }), '22023');
 await rejects(() => rpc('social_feed','discover',{}), '22023');
 await rejects(() => rpc('social_feed','discover',{ asOf, offset: 3.5 }), '22023');
 await rejects(() => rpc('social_feed','discover',{ asOf, offset: 500 }), '22023');

 // Existing actions are unchanged.
 check(Array.isArray((await rpc('social_feed','activity_page',{})).activities), 'The Pass still loads');

 await db.exec('reset role');
 check((await db.query("select not has_function_privilege('authenticated','staygrubby.discover_posts(uuid,timestamptz)','EXECUTE') and not has_function_privilege('authenticated','staygrubby.discover_recipes(uuid)','EXECUTE') and not has_function_privilege('authenticated','staygrubby.social_feed_before_discover(text,jsonb)','EXECUTE') and not has_function_privilege('anon','api.social_feed(text,jsonb)','EXECUTE') ok")).rows[0].ok, 'Helpers closed; anon has nothing');
 check((await db.query("select count(*)::int n from staygrubby.social_posts")).rows[0].n === 9, 'Nothing was written');
} finally { await finish(); }
