import {fixture} from './social-harness.mjs';
import {randomUUID} from 'node:crypto';

// A deleted cook can be made and ranked again: Make My Version, tags and Recipe Tickets (owner request, December 29, 2026).
const {db,users,actor,rpc,cooking,check,rejects,finish}=await fixture();
try {
 for(let n=0;n<4;n++){await actor(n);await rpc('social_identity','save',{displayName:'Again '+n,username:'again_'+n});}
 for(const [a,b] of [[0,1],[0,2],[1,2],[1,3],[2,3],[0,3]]){await actor(a);await rpc('social_people','request',{peerID:users[b].id});await actor(b);await rpc('social_people','accept',{peerID:users[a].id});}
 const libraries=[];for(let n=0;n<4;n++)libraries.push(await cooking(n,2));
 async function save(n,itemID,dish=randomUUID(),sequence=1){
  await db.exec('reset role');const attempt=randomUUID(),id=users[n].id;
  await db.query("insert into staygrubby.dishes(account_id,id,name,default_course_code,created_at_ref) values($1,$2,'My version','soup',2000) on conflict do nothing",[id,dish]);
  await db.query("insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values($1,$2,$3,'My version',2000,0,1)",[id,itemID,libraries[n].ranking]);
  await db.query("insert into staygrubby.cooking_attempts(account_id,id,dish_id,ranked_item_id,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import) values($1,$2,$3,$4,'soup',$5,2000,2000,false)",[id,attempt,dish,itemID,sequence]);
  return {attempt,dish,itemID};
 }
 async function remove(n,cook){
  await db.exec('reset role');
  await db.query('update staygrubby.cooking_attempts set deleted_at=now() where account_id=$1 and id=$2',[users[n].id,cook.attempt]);
  await db.query('update staygrubby.ranked_items set deleted_at=now() where account_id=$1 and id=$2',[users[n].id,cook.itemID]);
 }
 async function publish(n,attemptID){const postID=randomUUID();await actor(n);await rpc('social_content','prepare',{postID,attemptID,expectedRevision:0,confirmed:true});return postID;}
 const recreate=async(n,postID)=>{await actor(n);return rpc('social_cooking','recreate',{postID});};
 const complete=async(n,claim)=>{await actor(n);await rpc('social_cooking','complete',{originID:claim.id});if(claim.recipeOriginID)await rpc('recipes','complete',{originID:claim.recipeOriginID});};
 const original=async(viewer,postID)=>{await actor(viewer);return (await rpc('social_feed','post',{postID})).posts[0].provenance?.original?.id;};
 const count=async(sql,args=[])=>{await db.exec('reset role');return (await db.query(sql,args)).rows[0].n;};
 const tickets=async(n,kind)=>{await actor(n);return (await rpc('social_notifications','page')).notifications.filter(x=>x.kind===kind);};
 const remakes=async(n,action,payload={})=>{await actor(n);return (await rpc('sous_remakes',action,payload)).remakes;};

 // Make My Version, with a Recipe on the source cook.
 const root=await publish(0,libraries[0].attempts[0]);
 const claim=await recreate(1,root);
 check((await recreate(1,root)).itemID===claim.itemID,'Tapping twice before saving keeps one reservation');
 const first=await save(1,claim.itemID);await complete(1,claim);const firstPost=await publish(1,first.attempt);
 const alive=await recreate(1,root);
 check(alive.completed===true&&alive.itemID===claim.itemID&&alive.id===claim.id,'A cook that still exists stays the same completed reservation');
 // Person 2 made their version of person 1's cook, so the first creator is credited through it.
 const chained=await recreate(2,firstPost),second=await save(2,chained.itemID);await complete(2,chained);const secondPost=await publish(2,second.attempt);
 check(await original(3,secondPost)===users[0].id,'The first creator is credited before the delete');
 check((await tickets(0,'recreated')).length===1,'The creator hears once');

 await remove(1,first);
 check(await remakes(0,'mine')===0,'A deleted cook is not counted');
 const again=await recreate(1,root);
 check(again.completed===false&&again.id===claim.id&&again.itemID!==claim.itemID,'After the delete the same post can be made again, as a new cook');
 const retry=await recreate(1,root);check(retry.itemID===again.itemID&&retry.completed===false,'Opening the form twice keeps that one reservation');
 check(await original(3,secondPost)===users[0].id,'Someone else\'s chain keeps its first creator while the new cook is unfinished');
 check(await count('select count(*)::int n from staygrubby.cooking_origins where account_id=$1',[users[1].id])===2,'The deleted cook keeps one history row');
 const redo=await save(1,again.itemID);await complete(1,again);const redoPost=await publish(1,redo.attempt);
 check((await recreate(1,root)).completed===true,'The new cook completes it');
 await actor(3);const credited=(await rpc('social_feed','post',{postID:redoPost})).posts[0].provenance;
 check(credited.kind==='recreated'&&credited.creator.id===users[0].id,'The new post is inspired by the same person');
 check(await original(3,secondPost)===users[0].id,'And the other chain still credits the first creator');
 check(await remakes(0,'mine')===1&&await remakes(0,'post',{postID:root})===1,'Made again counts once');
 check((await tickets(0,'recreated')).length===1,'Making it again sends no second Ticket');
 // As many times as they like, also when it was deleted before it finished.
 await remove(1,redo);const third=await recreate(1,root);const unfinished=await save(1,third.itemID);await remove(1,unfinished);
 const fourth=await recreate(1,root);check(fourth.completed===false&&fourth.itemID!==third.itemID,'A cook deleted before it finished frees the post too');

 // Other cooks of the Dish still count for the creator after the linked one is deleted and restarted.
 const kept=await recreate(3,root),keptCook=await save(3,kept.itemID);await complete(3,kept);await save(3,randomUUID(),keptCook.dish,2);
 const before=await remakes(0,'post',{postID:root});check(before===2,'Both cooks of the Dish count');
 await remove(3,keptCook);await recreate(3,root);
 check(await remakes(0,'post',{postID:root})===1,'The remaining cook of that Dish still counts');

 // Rank It from a tag, with a Recipe.
 await db.exec('reset role');const dish=(await db.query('select dish_id from staygrubby.cooking_attempts where id=$1',[libraries[0].attempts[1]])).rows[0].dish_id;
 await actor(0);const recipeID=randomUUID(),eventID=randomUUID();
 await rpc('recipes','save',{recipeID,recipeDishID:dish,visibility:'friends',recipe:{title:'Lemon soup',ingredients:['1 lemon'],steps:['Simmer']}});
 await rpc('social_cooking','create',{eventID,attemptID:libraries[0].attempts[1],participantIDs:[users[1].id,users[2].id],confirmed:true,shareDetails:true});
 const canRank=async n=>{const t=(await tickets(n,'invited')).find(x=>x.targetID===eventID)?.canRank;await actor(n);const e=(await rpc('social_cooking','event',{eventID})).canRank;check(t===e,'The Ticket and the post agree');return e;};
 await actor(1);const tag=await rpc('social_cooking','claim',{eventID});check(tag.recipeSnapshot.title==='Lemon soup'&&await canRank(1)===true,'A tag can be ranked');
 const tagged=await save(1,tag.itemID);await complete(1,tag);check(await canRank(1)===false,'Ranked: no Rank It');
 await actor(1);check((await rpc('social_cooking','claim',{eventID})).completed===true,'A living tagged cook opens as before');
 await remove(1,tagged);check(await canRank(1)===true,'Deleted: Rank It is back');
 await actor(1);const retag=await rpc('social_cooking','claim',{eventID});
 check(retag.completed===false&&retag.itemID!==tag.itemID&&retag.id===tag.id&&retag.recipeSnapshot.title==='Lemon soup'&&retag.recipeOriginID===retag.id&&retag.recipeID===recipeID&&retag.details.title==='Private fixture soup','Everything fills in again, with the Recipe');
 check(await count("select count(*)::int n from staygrubby.recipe_cooks where account_id=$1 and item_id=$2 and completed_at is not null",[users[1].id,tag.itemID])===1,'What the deleted cook used stays recorded');
 const retagged=await save(1,retag.itemID);await complete(1,retag);
 check(await canRank(1)===false&&(await tickets(0,'joined')).length===1,'Ranked again, with one Ticket in total');
 await remove(1,retagged);await actor(1);await rpc('social_cooking','decline',{eventID});
 await rejects(()=>rpc('social_cooking','claim',{eventID}));check(true,'After a delete the tag can be declined instead');
 // A living cook can't be declined, and one person's delete changes nothing for the other.
 await actor(2);const other=await rpc('social_cooking','claim',{eventID});await save(2,other.itemID);await complete(2,other);
 await actor(2);await rejects(()=>rpc('social_cooking','decline',{eventID}),'PT409');
 check((await rpc('social_cooking','claim',{eventID})).itemID===other.itemID,'The other tagged person keeps their cook');

 // A Recipe Ticket reuses its own id as the reservation.
 await actor(3);const originID=randomUUID(),begun=await rpc('recipes','begin',{recipeID,originID});
 const soup=await save(3,begun.itemID);await actor(3);await rpc('recipes','complete',{originID});
 check((await rpc('recipes','begin',{recipeID,originID})).completed===true,'A living cook keeps its Recipe reservation');
 await remove(3,soup);await actor(2);await rejects(()=>rpc('recipes','begin',{recipeID,originID}));
 await actor(3);const rebegun=await rpc('recipes','begin',{recipeID,originID});
 check(rebegun.completed===false&&rebegun.itemID!==begun.itemID&&rebegun.id===originID,'After the delete it can be ranked again');

 // Access still comes first: a refused request changes nothing.
 await remove(2,second);await actor(0);await rpc('social_people','block',{peerID:users[2].id});
 const rows=await count('select count(*)::int n from staygrubby.cooking_origins');
 await actor(2);await rejects(()=>rpc('social_cooking','recreate',{postID:root}));await rejects(()=>rpc('social_cooking','claim',{eventID}));
 check(await count('select count(*)::int n from staygrubby.cooking_origins')===rows,'A blocked person releases nothing');
 check(await count("select count(*)::int n from pg_proc p cross join (values('anon'),('authenticated'),('service_role')) r(name) where p.pronamespace='staygrubby'::regnamespace and p.proname in('cook_deleted','tag_rankable','release_deleted_cook','release_deleted_recipe_cook') and has_function_privilege(r.name,p.oid,'EXECUTE')")===0,'No client can run the helpers');
} finally { await finish(); }
