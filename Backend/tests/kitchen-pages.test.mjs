import { randomUUID } from 'node:crypto';
import { fixture } from './social-harness.mjs';

// One Kitchen page for everyone, with that person's Sous Chefs (owner request, December 25, 2026).
const { db, users, actor, rpc, cooking, check, rejects, finish } = await fixture();
try {
 for (let n = 0; n < 4; n++) { await actor(n); await rpc('social_identity','save',{ displayName:'Cook '+n, username:'kitchen_'+n }); }
 const befriend = async (a, b) => { await actor(a); await rpc('social_people','request',{ peerID: users[b].id }); await actor(b); await rpc('social_people','accept',{ peerID: users[a].id }); };
 await befriend(0, 1); await befriend(0, 2);
 const peer = { peerID: users[0].id };
 const { attempts } = await cooking(0, 7);
 await db.exec('reset role');
 // attempts[1] becomes a second cook of attempts[0]'s Dish.
 await db.query('update staygrubby.cooking_attempts set sequence_number=2,dish_id=(select dish_id from staygrubby.cooking_attempts where id=$1) where id=$2',[attempts[0],attempts[1]]);
 const ids = [];
 const post = async (i, title, score, age, published = true) => { const id = randomUUID(); ids[i] = id;
  await db.query("insert into staygrubby.social_posts(id,author_id,source_attempt_id,title,score_text,published,created_at) values($1,$2,$3,$4,$5,$6,now()-make_interval(days=>$7))",[id,users[0].id,attempts[i],title,score,published,age]); };
 await post(0,'Soup','9.1',6); await post(1,'Soup','9.4',5); await post(2,'Tart','10.0',4); await post(3,'Bread','8.0',3);
 await post(4,'Unscored',null,2); await post(5,'SECRET DRAFT','9.9',1,false); // attempts[6] is never shared.

 // A Sous Chef.
 await actor(1);
 let page = await rpc('kitchen','summary',peer);
 check(page.dishCount === 4 && page.cookCount === 5, 'Counts only Dishes and cooks this viewer can open');
 check(page.signature.map(p => p.id).join() === [ids[2],ids[1],ids[3]].join(), 'Signature Dishes: best shared cook per Dish, 10.0 before 9.4');
 check(page.recent.map(p => p.id).join() === [ids[4],ids[3],ids[2]].join(), 'Three newest shared cooks');
 check(page.recent[0].scoreText == null && !page.signature.some(p => p.id === ids[4]), 'A cook shared without a score is never a Signature Dish');
 check(!JSON.stringify(page).includes('SECRET'), 'Drafts never appear');
 check(page.sousChefCount === 2, 'Sous Chef count');
 let list = await rpc('kitchen','sous_chefs',peer);
 check(list.people.map(p => p.username).join() === 'kitchen_1,kitchen_2' && list.selfID === users[1].id && list.nextCursor == null, 'Lists their Sous Chefs, including the viewer');
 check(list.people[1].relationship === 'none', "Each row has the viewer's own relationship");
 await rpc('social_people','request',{ peerID: users[2].id });
 check((await rpc('kitchen','sous_chefs',peer)).people[1].relationship === 'outgoing', 'A request from the list shows as sent');
 check((await rpc('kitchen','sous_chefs',{ ...peer, afterUsername:'kitchen_1' })).people.map(p => p.username).join() === 'kitchen_2', 'Pages by username');

 // Not a Sous Chef: allowed while Public, closed on Sous Chefs only.
 await actor(3);
 page = await rpc('kitchen','summary',peer);
 check(page.cookCount === 5 && page.sousChefCount === 2, 'A Public Kitchen opens for anyone signed in');
 await actor(0); await rpc('social_identity','audience',{ shareAudience:'sous_chefs' });
 await actor(3);
 await rejects(() => rpc('kitchen','summary',peer)); await rejects(() => rpc('kitchen','sous_chefs',peer));
 await actor(1);
 check((await rpc('kitchen','summary',peer)).cookCount === 5, 'Sous Chefs only still opens for Sous Chefs');
 await actor(0); await rpc('social_identity','audience',{ shareAudience:'public' });
 check((await rpc('kitchen','summary',peer)).sousChefCount === 2, 'Your own Kitchen');

 // Blocks: a blocked person leaves the list and count for that viewer only; a blocked owner is closed.
 await actor(1); await rpc('social_people','block',{ peerID: users[2].id });
 list = await rpc('kitchen','sous_chefs',peer);
 check(list.people.map(p => p.username).join() === 'kitchen_1' && (await rpc('kitchen','summary',peer)).sousChefCount === 1, 'A blocked person is hidden from the list and count');
 await actor(2);
 check((await rpc('kitchen','sous_chefs',peer)).people.map(p => p.username).join() === 'kitchen_2', 'And the other way round');
 await actor(3); check((await rpc('kitchen','sous_chefs',peer)).people.length === 2, 'Nobody else is affected');
 await actor(0); await rpc('social_people','block',{ peerID: users[3].id });
 await actor(3); await rejects(() => rpc('kitchen','summary',peer)); await rejects(() => rpc('kitchen','sous_chefs',peer));

 // Moderated posts leave the page; a pending request is not a Sous Chef.
 await db.exec('reset role'); await db.query("update staygrubby.social_posts set moderation_state='hidden' where id=$1",[ids[2]]);
 await actor(1); page = await rpc('kitchen','summary',peer);
 check(page.cookCount === 4 && page.signature[0].id === ids[1], 'Hidden posts drop out');
 check((await rpc('kitchen','summary',{ peerID: users[3].id })).sousChefCount === 0, 'An empty Kitchen');

 // Total Sous Remakes (owner request, January 1, 2027): a remake by someone who is not a Sous Chef counts while
 // the Kitchen is Public, the person's own cooks never do, and visitors read the total only.
 const strangerLibrary = await cooking(3, 1);
 await actor(0); await rpc('social_people','unblock',{ peerID: users[3].id });
 const total = async n => { await actor(n); return (await rpc('kitchen','summary',peer)).sousRemakeCount; };
 check(await total(1) === 0, 'No Sous Remakes yet');
 const make = async (n, ranking, claim) => { const dish = randomUUID(); await db.exec('reset role');
  await db.query("insert into staygrubby.dishes(account_id,id,name,default_course_code,created_at_ref) values($1,$2,'My version','soup',2000)",[users[n].id,dish]);
  await db.query("insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values($1,$2,$3,'My version',2000,0,1)",[users[n].id,claim.itemID,ranking]);
  await db.query("insert into staygrubby.cooking_attempts(account_id,id,dish_id,ranked_item_id,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import) values($1,$2,$3,$4,'soup',1,2000,2000,false)",[users[n].id,randomUUID(),dish,claim.itemID]); };
 await actor(3); const postClaim = await rpc('social_cooking','recreate',{ postID: ids[0] });
 await make(3, strangerLibrary.ranking, postClaim); await actor(3); await rpc('social_cooking','complete',{ originID: postClaim.id });
 check(await total(1) === 1, "A stranger's version of a Public Dish counts");
 const recipe = randomUUID(); await actor(0);
 await rpc('recipes','save',{ recipeID: recipe, recipe:{ title:'Bread', ingredients:['Flour'], steps:['Bake'] }, visibility:'friends' });
 await actor(3); const recipeClaim = await rpc('recipes','begin',{ recipeID: recipe, originID: randomUUID() });
 await make(3, strangerLibrary.ranking, recipeClaim);
 check(await total(1) === 2, "A stranger's cook of a Public Recipe counts");
 await db.exec('reset role');
 const ownRanking = (await db.query('select ranking_id from staygrubby.ranked_items where account_id=$1 limit 1',[users[0].id])).rows[0].ranking_id;
 await actor(0); const ownClaim = await rpc('recipes','begin',{ recipeID: recipe, originID: randomUUID() });
 await make(0, ownRanking, ownClaim);
 check(await total(1) === 2, "Your own cook of your Recipe never counts");
 await actor(0); check((await rpc('sous_remakes','mine')).remakes === 2, 'Your own page reads the same total');
 await rpc('social_identity','audience',{ shareAudience:'sous_chefs' });
 await actor(3); await rejects(() => rpc('kitchen','summary',peer));
 await rejects(() => rpc('social_cooking','recreate',{ postID: ids[1] }));
 check(await total(1) === 2, 'Sous Chefs only: strangers can no longer remake, and earlier remakes stay counted');
 await db.exec('reset role');
 check((await db.query("select not has_function_privilege('authenticated','staygrubby.sous_remake_cooks(uuid)','EXECUTE') and not has_function_privilege('anon','staygrubby.sous_remake_cooks(uuid)','EXECUTE') ok")).rows[0].ok, 'Who remade something is never readable');
 await actor(1);

 await rejects(() => rpc('kitchen','everything',peer),'22023'); await rejects(() => rpc('kitchen','summary',{}),'22023');
 await rejects(() => rpc('kitchen','summary',{ peerID:'nope' }),'22023'); await rejects(() => rpc('kitchen','summary',{ peerID: randomUUID() }));
 await db.exec('reset role');
 check((await db.query("select not has_function_privilege('anon','api.kitchen(text,jsonb)','EXECUTE') and has_function_privilege('authenticated','api.kitchen(text,jsonb)','EXECUTE') and not has_function_privilege('anon','staygrubby.kitchen(text,jsonb)','EXECUTE') and not has_function_privilege('authenticated','staygrubby.kitchen_readable(uuid,uuid)','EXECUTE') and not has_function_privilege('authenticated','staygrubby.kitchen_sous_chefs(uuid)','EXECUTE') ok")).rows[0].ok, 'Authenticated only; helpers closed');
} finally { await finish(); }
