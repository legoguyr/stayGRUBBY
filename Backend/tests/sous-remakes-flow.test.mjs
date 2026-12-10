import {fixture} from './social-harness.mjs';
import {randomUUID} from 'node:crypto';
// Sous Remakes through the real client call sequence (owner verification, November 29, 2026): the
// creator posts, a Sous Chef taps Make My Version (`social_cooking recreate`), saves and syncs their own
// cook, and the native coordinator completes the Recipe and social origins. Only the remaker's own
// synced cook is simulated (the structured-sync upload), exactly as the other social tests do.
const {db,users,actor,rpc,cooking,check,rejects,finish}=await fixture();
try {
 for(let n=0;n<3;n++){await actor(n);await rpc('social_identity','save',{displayName:'Flow Cook '+n,username:'flow_cook_'+n,discoverable:true});}
 async function friends(a,b){await actor(a);await rpc('social_people','request',{peerID:users[b].id});await actor(b);await rpc('social_people','accept',{peerID:users[a].id});}
 await friends(0,1);await friends(0,2);
 const creator=await cooking(0,2),remaker=await cooking(1),third=await cooking(2);
 await db.exec('reset role');
 const dishOf=async(n,attempt)=>(await db.query('select dish_id from staygrubby.cooking_attempts where account_id=$1 and id=$2',[users[n].id,attempt])).rows[0].dish_id;
 const soupDish=await dishOf(0,creator.attempts[0]),saladDish=await dishOf(0,creator.attempts[1]);
 // The remaker's own saved cook, uploaded by structured sync: a new Dish (Make My Version never joins an
 // existing Dish), or Cook Again into the remake's Dish.
 async function save(n,ranking,itemID,dish=randomUUID(),sequence=1){
  await db.exec('reset role');const attempt=randomUUID();
  await db.query("insert into staygrubby.dishes(account_id,id,name,default_course_code,created_at_ref) values($1,$2,'My version','soup',2000) on conflict do nothing",[users[n].id,dish]);
  await db.query("insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values($1,$2,$3,'My version',2000,0,1)",[users[n].id,itemID,ranking]);
  await db.query("insert into staygrubby.cooking_attempts(account_id,id,dish_id,ranked_item_id,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import) values($1,$2,$3,$4,'soup',$5,2000,2000,false)",[users[n].id,attempt,dish,itemID,sequence]);
  return {attempt,dish};
 }
 // The coordinator's completion order (SharedCookingCoordinator.process): Recipe origin, then social origin.
 async function complete(n,claim){await actor(n);if(claim.recipeOriginID)await rpc('recipes','complete',{originID:claim.recipeOriginID});await rpc('social_cooking','complete',{originID:claim.id});}
 const counts=async()=>{await actor(0);return {mine:(await rpc('sous_remakes','mine')).remakes,soup:(await rpc('sous_remakes','dish',{dishID:soupDish})).remakes,
  salad:(await rpc('sous_remakes','dish',{dishID:saladDish})).remakes,recipe:(await rpc('sous_remakes','recipe',{recipeID:rid})).remakes};};
 const same=(a,b)=>JSON.stringify(a)===JSON.stringify(b);

 // Creator: a Recipe shared with Sous Chefs, a Soup post carrying it and a Salad post without one.
 const rid=randomUUID(),soupPost=randomUUID(),saladPost=randomUUID();
 await actor(0);await rpc('recipes','save',{recipeID:rid,recipe:{title:'Soup',ingredients:['Lemon'],steps:['Cook']},visibility:'friends'});
 await rpc('social_content','prepare',{postID:soupPost,attemptID:creator.attempts[0],expectedRevision:0,confirmed:true,includeRecipe:true,recipeID:rid,sourceRevision:1});
 await rpc('social_content','prepare',{postID:saladPost,attemptID:creator.attempts[1],expectedRevision:0,confirmed:true});
 check(same(await counts(),{mine:0,soup:0,salad:0,recipe:0}),'Nothing counted before anyone cooks');

 // Make My Version on the Soup post: reserved, not yet counted.
 await actor(1);const soupClaim=await rpc('social_cooking','recreate',{postID:soupPost});
 check(soupClaim.recipeOriginID,'Make My Version on a post with a shared Recipe also reserves a Recipe cook');
 check(same(await counts(),{mine:0,soup:0,salad:0,recipe:0}),'An unsaved Make My Version is not a remake');
 const remake=await save(1,remaker.ranking,soupClaim.itemID);await complete(1,soupClaim);
 check(same(await counts(),{mine:1,soup:1,salad:0,recipe:1}),'Saving the remake raises the creator, source Dish and source Recipe once each (one cook linked twice counts once)');
 await complete(1,soupClaim);check((await counts()).mine===1,'A completion retry never double-counts');
 // The Pass (December 9, 2026): anyone who can see the post reads its Dish's community count — the aggregate only.
 await actor(2);const seen=await rpc('sous_remakes','post',{postID:soupPost});
 check(seen.remakes===1&&Object.keys(seen).sort().join()==='cooks,remakes','A Sous Chef who can see the post reads its Sous Remakes count and nothing else');
 check((await rpc('sous_remakes','post',{postID:saladPost})).remakes===0,'A post nobody remade reads zero');
 await actor(0);check((await rpc('sous_remakes','post',{postID:soupPost})).remakes===1,'The creator reads the same count on their own post');
 await actor(1);const credit=(await rpc('social_cooking','own',{targetID:soupClaim.itemID})).origins.find(o=>o.kind==='recreated');
 check(credit?.creator?.id===users[0].id,'The remake keeps tappable credit to the original creator');

 // Cook Again of the remake: same Dish, counted again with no link of its own.
 const again=await save(1,remaker.ranking,randomUUID(),remake.dish,2);
 check(same(await counts(),{mine:2,soup:2,salad:0,recipe:2}),'Cook Again of a remake counts as another Sous Remake for the creator, Dish and Recipe');

 // Make My Version on the Salad post (no Recipe): only the creator and the Salad Dish count it.
 await actor(1);const saladClaim=await rpc('social_cooking','recreate',{postID:saladPost});
 check(!saladClaim.recipeOriginID,'A post without a Recipe reserves no Recipe cook');
 await save(1,remaker.ranking,saladClaim.itemID);await complete(1,saladClaim);
 check(same(await counts(),{mine:3,soup:2,salad:1,recipe:2}),'A remake of a post without a Recipe is not credited to any Recipe');

 // The creator later attaches the Recipe to the Salad post (⋯ › Recipe Sharing, or automatic post Recipes):
 // the earlier Salad remake was not cooked from it, so the Recipe's count must not change.
 await actor(0);await rpc('recipes','share_post',{postID:saladPost,confirmed:true,recipeID:rid,sourceRevision:1});
 check(same(await counts(),{mine:3,soup:2,salad:1,recipe:2}),'A Recipe attached after the remake is not credited with it');

 // Cooking straight from the Recipe (Rank My Version) also counts, linked to the Recipe's own Dish.
 await actor(2);const reservation=randomUUID();const fromRecipe=await rpc('recipes','begin',{recipeID:rid,originID:reservation});
 await save(2,third.ranking,fromRecipe.itemID);await actor(2);await rpc('recipes','complete',{originID:fromRecipe.id});
 check(same(await counts(),{mine:4,soup:2,salad:1,recipe:3}),'A cook from the Recipe counts for the creator and the Recipe');

 // Privacy and ownership: a remaker reads only their own figures.
 await actor(1);check((await rpc('sous_remakes','mine')).remakes===0,'A remaker has no Sous Remakes of their own');
 await rejects(()=>rpc('sous_remakes','dish',{dishID:soupDish}));await rejects(()=>rpc('sous_remakes','recipe',{recipeID:rid}));
 // Blocking either way withdraws that person's remakes; unblocking restores them.
 await rpc('social_people','block',{peerID:users[0].id});
 await rejects(()=>rpc('sous_remakes','post',{postID:soupPost}));
 check(same(await counts(),{mine:1,soup:0,salad:0,recipe:1}),'A block excludes the blocked person\'s remakes everywhere');
 await actor(1);await rpc('social_people','unblock',{peerID:users[0].id});
 check((await counts()).mine===4,'Unblocking restores them');
 // Deleting a cook stops it counting.
 await db.exec('reset role');await db.query('update staygrubby.cooking_attempts set deleted_at=now() where account_id=$1 and id=$2',[users[1].id,again.attempt]);
 check(same(await counts(),{mine:3,soup:1,salad:1,recipe:2}),'A deleted remake cook stops counting');

 // Every remaining entry point (December 9, 2026 attribution audit). The app completes a Recipe cook when the
 // saved cook syncs (the `reconcile_recipe_cook` trigger); the coordinator's explicit completion is a retry.
 // A saved Recipe (bookmark) stays the creator's: Rank My Version from it credits the creator and the Recipe.
 // (User 1's block above ended their Sous Chef connection, so user 2 is the reader from here.)
 await actor(2);await rpc('recipes','ticket',{recipeID:rid});
 const fromSaved=await rpc('recipes','begin',{recipeID:rid,originID:randomUUID()});
 await save(2,third.ranking,fromSaved.itemID);
 check(same(await counts(),{mine:4,soup:1,salad:1,recipe:3}),'A cook from a saved Recipe counts for the creator and the Recipe once it syncs');
 await db.exec('reset role');
 check((await db.query('select owner_id from staygrubby.recipes where id=$1',[rid])).rows[0].owner_id===users[0].id,'Saving a Recipe never changes its creator');
 // A private copy keeps its source identity; a cook from the copy counts for the original creator and Recipe.
 const copy=randomUUID();await actor(2);await rpc('recipes','fork',{recipeID:rid,targetID:copy,confirmed:true});
 await db.exec('reset role');
 const fork=(await db.query('select source_recipe_id,source_owner_id from staygrubby.recipe_forks where recipe_id=$1',[copy])).rows[0];
 check(fork?.source_recipe_id===rid&&fork?.source_owner_id===users[0].id,'A copy keeps the original Recipe and creator');
 await actor(2);const fromCopy=await rpc('recipes','begin',{recipeID:copy,originID:randomUUID()});
 await save(2,third.ranking,fromCopy.itemID);await actor(2);await rpc('recipes','complete',{originID:fromCopy.id});
 check(same(await counts(),{mine:5,soup:1,salad:1,recipe:4}),'A cook from a private copy counts once for the original creator and Recipe');
 // A cook ranked without any Recipe, whose Dish later gets the creator's Recipe linked, is never credited.
 await save(2,third.ranking,randomUUID());
 check((await counts()).mine===5,'A cook made without a Recipe or post is never a Sous Remake');
 // Your cooks of a Recipe (December 10, 2026): only the caller's own completed cooks, with the revision used.
 await actor(2);const own=(await rpc('recipe_cooks','mine',{recipeID:rid})).cooks;
 await db.exec('reset role');const mineItems=new Set((await db.query('select ranked_item_id from staygrubby.cooking_attempts where account_id=$1',[users[2].id])).rows.map(r=>r.ranked_item_id));await actor(2);
 check(own.some(c=>c.itemID===fromSaved.itemID&&c.revision===1)&&own.every(c=>mineItems.has(c.itemID)),'Your cooks of a Recipe list your own cook and the revision it used');
 check((await rpc('recipe_cooks','mine',{recipeID:copy})).cooks.length===1,'A cook from your private copy belongs to the copy');
 await actor(0);const creatorView=(await rpc('recipe_cooks','mine',{recipeID:rid})).cooks;
 check(!creatorView.some(c=>c.itemID===fromSaved.itemID),'The creator never sees another person\'s cooks of their Recipe');
 await actor(2);await rejects(()=>rpc('recipe_cooks','mine',{}),'22023');await rejects(()=>rpc('recipe_cooks','all',{recipeID:rid}),'22023');
 await actor(2);check((await rpc('sous_remakes','post',{postID:soupPost})).remakes===(await (async()=>{await actor(0);return (await rpc('sous_remakes','dish',{dishID:soupDish})).remakes;})()),'The post count always equals the creator\'s own Dish count');
 await actor(2);await rejects(()=>rpc('sous_remakes','post',{postID:randomUUID()}));await rejects(()=>rpc('sous_remakes','post',{postID:'not-a-uuid'}));
} finally { await finish(); }
