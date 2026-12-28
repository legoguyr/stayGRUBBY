import {fixture} from './social-harness.mjs';
import {randomUUID} from 'node:crypto';

// Tag Tickets open the post and rank from it, filled in except private notes (owner request, December 23, 2026).
const {db,users,actor,rpc,cooking,check,rejects,finish}=await fixture();
try {
 for (let n=0;n<4;n++) { await actor(n); await rpc('social_identity','save',{displayName:'Tag '+n,username:'ticket_'+n}); }
 for (const n of [1,2]) { await actor(0); await rpc('social_people','request',{peerID:users[n].id}); await actor(n); await rpc('social_people','accept',{peerID:users[0].id}); }
 const a=await cooking(0,4), owner=users[0].id;
 await db.exec('reset role');
 const dishOf=async i=>(await db.query('select dish_id from staygrubby.cooking_attempts where id=$1',[a.attempts[i]])).rows[0].dish_id;
 const dish=await dishOf(0), source=randomUUID();
 await db.query("insert into staygrubby.dish_sources(account_id,id,dish_id,type_code,created_at_ref,updated_at_ref,friend_name,friend_note) values($1,$2,$3,'friendFamily',1,1,'Nonna','SECRET friend note')",[owner,source,dish]);
 await db.query("update staygrubby.dishes set source_id=$1,private_notes='SECRET dish note',public_description='legacy' where id=$2",[source,dish]);
 await db.query("update staygrubby.cooking_attempts set version_title='Extra lemon',notes='SECRET personal note',public_description='So good',cooked_at_ref=1234 where id=$1",[a.attempts[0]]);
 for (const [kind,value,label] of [['dietary','vegetarian','Vegetarian'],['contains','milk','Milk'],['custom','weeknight','Weeknight']]) {
  await db.query('insert into staygrubby.tags(account_id,tag_key,kind_code,value,label) values($1,$2,$3,$4,$5)',[owner,kind+':'+value,kind,value,label]);
  await db.query('insert into staygrubby.attempt_tags(account_id,attempt_id,tag_key) values($1,$2,$3)',[owner,a.attempts[0],kind+':'+value]);
 }
 const invited=async()=>(await rpc('social_notifications','page')).notifications.filter(n=>n.kind==='invited');
 const tag=async(i,extra={})=>{await actor(0);const eventID=randomUUID();await rpc('social_cooking','create',{eventID,attemptID:a.attempts[i],participantIDs:[users[1].id],confirmed:true,...extra});return eventID;};

 // A tag whose cook isn't posted: no post, still rankable.
 const event=await tag(0,{shareDetails:true});
 await actor(1); let ticket=(await invited())[0];
 check(ticket.postID===null&&ticket.canRank===true&&ticket.title==='Private fixture soup','An unposted tag has no post and can be ranked');
 // Once posted, the same Ticket opens the post.
 await actor(0); const postID=randomUUID();
 await rpc('social_content','prepare',{postID,attemptID:a.attempts[0],confirmed:true,expectedRevision:0,includeAttribution:true});
 await actor(1); ticket=(await invited())[0];
 check(ticket.postID===postID,'The Ticket opens the tagger\'s post of that cook');
 // Tickets show the food they are about (owner request, December 28, 2026), once its photo is ready.
 check(ticket.title==='Private fixture soup'&&ticket.photoPath===undefined,'A post without a ready photo names the Dish only');
 await db.exec('reset role'); const photoPath=owner+'/'+postID+'.jpg';
 const photoBefore=(await db.query('select photo_path,photo_ready from staygrubby.social_posts where id=$1',[postID])).rows[0];
 await db.query('update staygrubby.social_posts set photo_path=$1,photo_ready=true where id=$2',[photoPath,postID]);
 await actor(1); check((await invited())[0].photoPath===photoPath,'A posted photo comes with the Ticket');
 await rpc('social_interactions','like',{postID}); const commentID=randomUUID();
 await rpc('social_interactions','comment',{postID,commentID,body:'SECRET comment words'});
 await actor(0); const food=(await rpc('social_notifications','page')).notifications.filter(n=>['like','comment'].includes(n.kind));
 check(food.length===2&&food.every(n=>n.title==='Private fixture soup'&&n.photoPath===photoPath&&n.postID===postID)&&!JSON.stringify(food).includes('SECRET'),'Hands and comments name the Dish and its photo, never the comment text');
 await rpc('social_send','send',{targetType:'post',targetID:postID,peerID:users[2].id,originID:randomUUID()});
 await actor(2); const sent=(await rpc('social_notifications','page')).notifications.find(n=>n.kind==='post_shared');
 check(sent.title==='Private fixture soup'&&sent.photoPath===photoPath,'A sent post shows its food');
 await db.exec('reset role'); await db.query('update staygrubby.social_posts set photo_path=$1,photo_ready=$2 where id=$3',[photoBefore.photo_path,photoBefore.photo_ready,postID]); await actor(1);
 check((await rpc('social_cooking','event',{eventID:event})).postID===postID,'The event names the same post');

 const claim=await rpc('social_cooking','claim',{eventID:event}), d=claim.details;
 check(claim.kind==='together'&&claim.postID===postID,'Ranking from a tag keeps the Cooked Together credit and names the post for its photo');
 check(d.title==='Private fixture soup'&&d.cookName==='Extra lemon'&&d.description==='So good'&&d.cookedAt===1234,'Names, description and date are filled in');
 check(d.dietary.join()==='vegetarian'&&d.contains.join()==='milk'&&d.tags.join()==='Weeknight','Diet, Contains and custom tags are filled in');
 check(d.source.type==='friendFamily'&&d.source.friendName==='Nonna','Every source type is filled in');
 check(!JSON.stringify(claim).match(/SECRET|privateNotes|notes|score|strength|uncertainty/i),'No private note, score or ranking evidence');
 check(claim.recipeSnapshot===undefined,'No Recipe when the cook has none');
 check((await invited())[0].canRank===true,'Opening the form without saving keeps the Rank button');

 // The cook's Recipe, only while the tagged person can already see it.
 await actor(0); const recipeID=randomUUID();
 await rpc('recipes','save',{recipeID,recipeDishID:dish,visibility:'private',recipe:{title:'Lemon soup',ingredients:['1 lemon'],steps:['Simmer']}});
 await actor(1); check((await rpc('social_cooking','claim',{eventID:event})).recipeSnapshot===undefined,'A private Recipe is never handed over');
 await db.exec('reset role'); await db.query("update staygrubby.recipes set visibility='friends' where id=$1",[recipeID]);
 await actor(1); const withRecipe=await rpc('social_cooking','claim',{eventID:event});
 check(withRecipe.recipeSnapshot.title==='Lemon soup'&&withRecipe.recipeOriginID===claim.id&&withRecipe.itemID===claim.itemID,'A shared Recipe comes with the tag');
 check((await rpc('social_cooking','claim',{eventID:event})).recipeSnapshot.title==='Lemon soup','Retry returns the same Recipe');
 // The app copies it privately onto the ranker's own Dish; the creator keeps the credit.
 check(withRecipe.recipeID===recipeID,'The claim names the Recipe to copy');
 const copyID=randomUUID(), myDish=randomUUID(), fork=()=>rpc('recipes','fork',{recipeID,targetID:copyID,confirmed:true});
 await fork(); await fork(); const copy=await rpc('recipes','set_dish',{recipeID:copyID,recipeDishID:myDish});
 check(copy.visibility==='private'&&copy.isOwner===true&&copy.content.originalCreator==='Tag 0'&&copy.content.title==='Lemon soup','The copy is private, owned by the ranker and credits its creator');
 await rpc('recipes','set_dish',{recipeID:copyID,recipeDishID:myDish}); check((await rpc('recipes','get',{recipeID})).creator.id===owner,'The original stays the creator\'s');

 // Older builds promised allergens stay private: their tags never gain the new fields.
 const old=await tag(1); await actor(1); const legacy=await rpc('social_cooking','claim',{eventID:old});
 check(legacy.details===undefined&&legacy.metadata.title==='Private fixture soup','A tag from an older build shares only what it promised');
 await actor(1); await rejects(()=>rpc('social_cooking','update_selection',{attemptID:a.attempts[1],participantIDs:[],confirmed:true,shareDetails:true}));
 check((await rpc('social_cooking','claim',{eventID:old})).details===undefined,'Only the tagger can widen a tag');

 // Untagged people get nothing; declining removes the Ticket.
 for (const n of [2,3]) { await actor(n); await rejects(()=>rpc('social_cooking','claim',{eventID:event})); await rejects(()=>rpc('social_cooking','event',{eventID:event})); }
 await actor(1); await rpc('social_cooking','decline',{eventID:old}); check(!(await invited()).some(n=>n.targetID===old),'A declined tag leaves Tickets');

 // Ranked: the button goes away, the tagger's Ticket opens the post, and both posts carry the credit.
 const b=await cooking(1,1); await db.query("insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values($1,$2,$3,'Mine',1,0,1)",[users[1].id,claim.itemID,b.ranking]);
 await db.query('update staygrubby.cooking_attempts set ranked_item_id=$1 where account_id=$2 and id=$3',[claim.itemID,users[1].id,b.attempts[0]]);
 await actor(1); await rpc('social_cooking','complete',{originID:claim.id});
 check((await invited()).find(n=>n.targetID===event).canRank===false,'A ranked tag has no Rank button');
 const mine=randomUUID(); const card=(await rpc('social_content','prepare',{postID:mine,attemptID:b.attempts[0],confirmed:true,expectedRevision:0})).posts[0];
 check(card.provenance.kind==='together'&&card.provenance.people[0].id===owner,'The new post credits the tagger');
 await actor(0); const joined=(await rpc('social_notifications','page')).notifications.find(n=>n.kind==='joined');
 check(joined.postID===postID&&joined.canRank===undefined,'The joined Ticket opens the tagger\'s own post');
 // A deleted post falls back to the tag itself.
 await rpc('social_content','delete',{postID}); await actor(1);
 check((await invited()).find(n=>n.targetID===event).postID===null,'A deleted post is never linked');
 await db.exec('reset role');
 check((await db.query("select count(*)::int n from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='staygrubby' and p.proname in('shared_event_post','shared_cook_details','social_cooking_before_tag_prefill') and (has_function_privilege('anon',p.oid,'EXECUTE') or has_function_privilege('authenticated',p.oid,'EXECUTE'))")).rows[0].n===0,'New helpers have no client execution');
 check((await db.query("select not has_function_privilege('anon','api.social_cooking(text,jsonb)','EXECUTE') and has_function_privilege('authenticated','api.social_cooking(text,jsonb)','EXECUTE') ok")).rows[0].ok,'The API stays authenticated only');

 // Tag a Sous Chef on a Recipe, with or without a cook ("it's the same as a rank").
 await actor(0); const soup=randomUUID();
 await rpc('recipes','save',{recipeID:soup,visibility:'private',recipe:{title:'Uncooked soup',ingredients:['water'],steps:['Boil']}});
 const set=ids=>rpc('recipe_tags','set',{recipeID:soup,participantIDs:ids,confirmed:true});
 await rejects(()=>set([users[1].id]),'22023');
 const shared=await rpc('recipes','get',{recipeID:soup});
 await rpc('recipes','save',{recipeID:soup,visibility:'friends',expectedRevision:shared.revision,recipe:{title:'Uncooked soup',ingredients:['water'],steps:['Boil']}});
 check((await set([users[1].id,users[2].id])).people.length===2,'The owner tags current Sous Chefs on an uncooked Recipe');
 await set([users[1].id,users[2].id]);
 const recipeTickets=async()=>(await rpc('social_notifications','page')).notifications.filter(n=>n.kind==='recipe_shared'&&n.targetID===soup);
 await actor(1); let rt=await recipeTickets();
 check(rt.length===1&&rt[0].tagged===true&&rt[0].canRank===true&&rt[0].title==='Uncooked soup','One Ticket that opens the Recipe and offers ranking');
 check((await rpc('recipe_tags','get',{recipeID:soup})).people.map(p=>p.id).join()===users[1].id,'A tagged person sees themselves and shared Sous Chefs only');
 await rejects(()=>set([])); await rejects(()=>rpc('recipe_tags','get',{recipeID:randomUUID()}));
 const begun=await rpc('recipes','begin',{recipeID:soup,originID:randomUUID()});
 check(begun.recipeSnapshot.title==='Uncooked soup','A tagged person can rank from the Recipe');
 await actor(0); await rejects(()=>set([users[3].id])); await rejects(()=>set([users[0].id]));
 check((await rpc('recipe_tags','get',{recipeID:soup})).people.length===2,'A rejected change keeps the tags');
 await set([users[2].id]); await actor(1); check((await recipeTickets()).length===0,'Untagging removes the Ticket');
 // An ordinary send is not a tag.
 await actor(0); await rpc('social_send','send',{targetType:'recipe',targetID:soup,peerID:users[1].id,originID:randomUUID()});
 await actor(1); rt=await recipeTickets(); check(rt.length===1&&rt[0].tagged===undefined&&rt[0].canRank===undefined&&rt[0].title==='Uncooked soup','Send to Sous Chefs stays a plain share');
 await actor(0); await rpc('social_people','block',{peerID:users[2].id});
 check((await rpc('recipe_tags','get',{recipeID:soup})).people.length===0,'A blocked person is no longer shown');
 await db.exec('reset role;set role authenticated'); await rejects(()=>db.query('select * from staygrubby.recipe_tags'));
 await db.exec('reset role;set role anon'); await rejects(()=>rpc('recipe_tags','get',{recipeID:soup}));
 await db.exec('reset role');
} finally { await finish(); }
