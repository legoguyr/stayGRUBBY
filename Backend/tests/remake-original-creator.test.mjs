import {fixture} from './social-harness.mjs';
import {randomUUID} from 'node:crypto';

// Remakes credit the person they were made from and the first creator (owner decision, December 23, 2026).
const {db,users,actor,rpc,cooking,check,finish}=await fixture();
try {
 for(let n=0;n<4;n++){await actor(n);await rpc('social_identity','save',{displayName:'Chain Cook '+n,username:'chain_cook_'+n});}
 async function friends(a,b){await actor(a);await rpc('social_people','request',{peerID:users[b].id});await actor(b);await rpc('social_people','accept',{peerID:users[a].id});}
 for(const [a,b] of [[0,1],[0,2],[0,3],[1,2],[1,3],[2,3]])await friends(a,b);
 const libraries=[];for(let n=0;n<4;n++)libraries.push(await cooking(n));
 async function save(n,itemID,dish=randomUUID(),sequence=1){
  await db.exec('reset role');const attempt=randomUUID(),id=users[n].id;
  await db.query("insert into staygrubby.dishes(account_id,id,name,default_course_code,created_at_ref) values($1,$2,'My version','soup',2000) on conflict do nothing",[id,dish]);
  await db.query("insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values($1,$2,$3,'My version',2000,0,1)",[id,itemID,libraries[n].ranking]);
  await db.query("insert into staygrubby.cooking_attempts(account_id,id,dish_id,ranked_item_id,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import) values($1,$2,$3,$4,'soup',$5,2000,2000,false)",[id,attempt,dish,itemID,sequence]);
  return {attempt,dish,itemID};
 }
 async function publish(n,attemptID){const postID=randomUUID();await actor(n);await rpc('social_content','prepare',{postID,attemptID,expectedRevision:0,confirmed:true});return postID;}
 async function remake(n,postID){
  await actor(n);const claim=await rpc('social_cooking','recreate',{postID});const cook=await save(n,claim.itemID);
  await actor(n);await rpc('social_cooking','complete',{originID:claim.id});return {...cook,postID:await publish(n,cook.attempt)};
 }
 const credit=async(viewer,postID)=>{await actor(viewer);return (await rpc('social_feed','post',{postID})).posts[0].provenance;};
 const reads=(value,creator,original)=>value?.kind==='recreated'&&value.creator?.id===(creator==null?undefined:users[creator].id)&&value.original?.id===(original==null?undefined:users[original].id);

 // 0 cooks it, 1 remakes 0, 2 remakes 1, 3 remakes 2.
 const root=await publish(0,libraries[0].attempts[0]);
 const one=await remake(1,root),two=await remake(2,one.postID),three=await remake(3,two.postID);
 const linked=await credit(3,two.postID);
 check(linked.creator.postID===one.postID&&linked.original.postID===root,'Each credit carries the post it opens');
 check(!(await credit(3,root)),'The first post has no credit');
 check(reads(await credit(3,one.postID),0,null),'A direct remake names one person once');
 check(reads(await credit(3,two.postID),1,0),'A remake of a remake credits the last person and the first creator');
 check(reads(await credit(1,three.postID),2,0),'A longer chain still shows only the last person and the first creator');
 check((await credit(0,two.postID)).original.username==='chain_cook_0','The first creator sees their own credit');
 await actor(2);const own=(await rpc('social_cooking','own',{targetID:two.itemID})).origins;
 check(own[0].creator.postID===one.postID&&own[0].original.postID===root,'The Cook page carries both posts');
 check(own.length===1&&own[0].creator.id===users[1].id&&own[0].original.id===users[0].id,'The Cook page returns both people');
 await actor(1);check(!(await rpc('social_cooking','own',{targetID:one.itemID})).origins[0].original,'The Cook page names one person once');

 // Cook Again of a remake has no link of its own; its Dish began as the remake.
 const again=await save(1,randomUUID(),one.dish,2),againPost=await publish(1,again.attempt);
 const fromAgain=await remake(3,againPost);
 check(reads(await credit(2,fromAgain.postID),1,0),'A remake of a Cook Again post still credits the first creator');
 // A remake of a Dish that was already the author's own never credits someone else for it.
 const base=await save(1,randomUUID()),basePost=await publish(1,base.attempt);
 await actor(1);const joined=await rpc('social_cooking','recreate',{postID:three.postID});
 await save(1,joined.itemID,base.dish,2);await actor(1);await rpc('social_cooking','complete',{originID:joined.id});
 check(reads(await credit(3,(await remake(2,basePost)).postID),1,null),'An older cook of the author\'s own Dish keeps the author as creator');
 // The creator remaking a remake of their own Dish is not credited to themselves.
 check(reads(await credit(3,(await remake(0,one.postID)).postID),1,null),'Your own post never says it was originally by you');

 // Counting is unchanged: every remake counts for the person it was made from.
 await actor(0);check((await rpc('sous_remakes','post',{postID:root})).remakes===2,'Sous Remakes still count direct remakes only');

 // Recipes: the first creator only, through every copy and edit.
 const rid=randomUUID(),copy=randomUUID(),second=randomUUID();
 await actor(0);await rpc('recipes','save',{recipeID:rid,recipe:{title:'Soup',ingredients:['Lemon'],steps:['Cook']},visibility:'friends'});
 await actor(1);await rpc('recipes','fork',{recipeID:rid,targetID:copy,confirmed:true});
 const edited=await rpc('recipes','save',{recipeID:copy,expectedRevision:1,recipe:{title:'My soup',ingredients:['Lime'],steps:['Cook'],originalCreator:'Someone else'},visibility:'friends'});
 check(edited.content.title==='My soup'&&edited.content.originalCreator==='Chain Cook 0','Editing a copy keeps the original creator');
 await rpc('recipes','save',{recipeID:copy,expectedRevision:edited.revision,recipe:{title:'My soup',ingredients:['Lime'],steps:['Cook']},visibility:'friends'});
 await actor(2);check((await rpc('recipes','fork',{recipeID:copy,targetID:second,confirmed:true})).content.originalCreator==='Chain Cook 0','A copy of a copy credits the original creator only');
 await actor(0);const typed=await rpc('recipes','save',{recipeID:rid,expectedRevision:1,recipe:{title:'Soup',ingredients:['Lemon'],steps:['Cook'],originalCreator:'Grandma'},visibility:'friends'});
 check((await rpc('recipes','save',{recipeID:rid,expectedRevision:typed.revision,recipe:{title:'Soup',ingredients:['Lemon'],steps:['Cook'],originalCreator:'Nana'},visibility:'friends'})).content.originalCreator==='Nana','Your own Recipe\'s creator field stays editable');

 // Credit follows the posts (owner decision, December 24, 2026): anyone who can open them sees both people.
 await actor(3);await rpc('social_people','remove',{peerID:users[0].id});await rpc('social_people','remove',{peerID:users[1].id});
 check(reads(await credit(3,two.postID),1,0),'Someone who is nobody\'s Sous Chef sees both people on public posts');
 check((await rpc('social_cooking','own',{targetID:fromAgain.itemID})).origins[0].creator.id===users[1].id,'The Cook page still names a public creator who is not a Sous Chef');
 // Sous Chefs only hides that person\'s posts, and their credit, from everyone else.
 await actor(0);await rpc('social_identity','audience',{shareAudience:'sous_chefs'});
 check(reads(await credit(3,two.postID),1,null),'A Sous Chefs only creator is not named to other people');
 check(reads(await credit(2,two.postID),1,0),'Their Sous Chefs still see the credit');
 await actor(0);await rpc('social_identity','audience',{shareAudience:'public'});
 // A block either way hides only that person.
 await actor(3);await rpc('social_people','block',{peerID:users[1].id});
 check(reads(await credit(3,two.postID),null,0),'A blocked person is never named; the other still is');
 check(!(await rpc('social_cooking','own',{targetID:fromAgain.itemID})).origins[0].creator,'The Cook page never names a blocked person');
 await actor(0);await rpc('social_people','block',{peerID:users[3].id});
 check(!(await credit(3,two.postID)),'Neither person shows when both are blocked');
 // Removing the first post removes its credit.
 await db.exec('reset role');await db.query('update staygrubby.social_posts set deleted_at=now() where id=$1',[root]);
 check(reads(await credit(2,two.postID),1,null),'Removing the first post removes its credit');
 await db.exec('reset role');
 check((await db.query("select count(*)::int n from pg_proc p join pg_namespace s on s.oid=p.pronamespace where s.nspname='staygrubby' and p.proname in ('cook_original','cook_credit_person','social_cooking_before_original') and has_function_privilege('authenticated',p.oid,'execute')")).rows[0].n===0,'The helpers are not callable by the app');
} finally { await finish(); }
