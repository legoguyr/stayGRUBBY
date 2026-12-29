import {fixture} from './social-harness.mjs';
import {randomUUID} from 'node:crypto';
// Sous Remakes: disposable fixture graphs only. Provenance rows are inserted the way the native flow
// leaves them after a completed save (origin/recipe reservation completed with the saved attempt).
const {db,users,actor,rpc,cooking,check,rejects,finish}=await fixture();
try {
 for(let n=0;n<4;n++){await actor(n);await rpc('social_identity','save',{displayName:'Cook '+n,username:'remake_cook_'+n,discoverable:true});}
 const creator=await cooking(0,2),one=await cooking(1,3),two=await cooking(2,1),blocked=await cooking(3,1);
 // one.attempts[1] is Cook Again of user 1's remake: same Dish as one.attempts[0].
 await db.exec('reset role');await db.query('update staygrubby.cooking_attempts set sequence_number=2,dish_id=(select dish_id from staygrubby.cooking_attempts where account_id=$1 and id=$2) where account_id=$1 and id=$3',[users[1].id,one.attempts[0],one.attempts[1]]);
 await actor(0);
 const post=(await rpc('social_content','prepare',{postID:randomUUID(),attemptID:creator.attempts[0],expectedRevision:0,confirmed:true})).posts[0];
 const rid=randomUUID();
 await rpc('recipes','save',{recipeID:rid,recipe:{title:'Original',ingredients:['Lemon'],steps:['Cook']},visibility:'friends'});
 await db.exec('reset role');
 const creatorDish=(await db.query('select dish_id from staygrubby.cooking_attempts where account_id=$1 and id=$2',[users[0].id,creator.attempts[0]])).rows[0].dish_id;
 const revision=(await db.query('select max(revision) r from staygrubby.recipe_revisions where recipe_id=$1',[rid])).rows[0].r;
 const origin=(n,attempt,{done=true,postID=post.id}={})=>db.query("insert into staygrubby.cooking_origins(account_id,kind,post_id,creator_id,attempt_id,completed_at) values($1,'recreated',$2,$3,$4,$5)",[users[n].id,postID,users[0].id,attempt,done?new Date():null]);
 const fromRecipe=(n,attempt,recipe=rid)=>db.query("insert into staygrubby.recipe_cooks(id,account_id,recipe_id,item_id,attempt_id,snapshot,recipe_revision,completed_at) values($1,$2,$3,$4,$5,'{}',$6,now())",[randomUUID(),users[n].id,recipe,randomUUID(),attempt,revision]);
 await origin(1,one.attempts[0]);            // Make My Version from the post.
 await fromRecipe(1,one.attempts[0]);        // Same cook also linked to the Recipe: counts once.
 // one.attempts[1] (Cook Again of that remake) counts again with no link of its own.
 await origin(2,two.attempts[0],{done:false});// Started, never saved: not counted through the post.
 await fromRecipe(2,two.attempts[0]);        // Cooked from the Recipe.
 await fromRecipe(0,creator.attempts[1]);    // The creator's own cook never counts.
 await origin(3,blocked.attempts[0]);        // Excluded while a block exists.
 await db.query('insert into staygrubby.social_blocks(blocker_id,blocked_id) values($1,$2)',[users[3].id,users[0].id]);
 const fingerprint=async()=>(await db.query("select md5(coalesce(string_agg(t::text,',' order by t::text),'')) h from (select * from staygrubby.cooking_origins union all select null,account_id,'r',null,null,null,item_id,attempt_id,created_at,completed_at,null from staygrubby.recipe_cooks) t")).rows[0].h;
 const before=await fingerprint();

 await actor(0);
 let mine=await rpc('sous_remakes','mine');
 check(mine.remakes===3&&mine.cooks===2,`Mine counts repeat cooks individually, dedupes double links, excludes own/unsaved/blocked (${JSON.stringify(mine)})`);
 check((await rpc('sous_remakes','dish',{dishID:creatorDish})).remakes===2,'Dish scope: remakes made from that Dish\'s post');
 check((await rpc('sous_remakes','recipe',{recipeID:rid})).remakes===3,'Recipe scope: cooks from that Recipe plus Cook Again of them, one per cook');
 await db.exec('reset role');await db.query('delete from staygrubby.social_blocks');
 await actor(0);check((await rpc('sous_remakes','mine')).remakes===4,'Lifting the block restores that remake');
 await db.exec('reset role');await db.query('update staygrubby.cooking_attempts set deleted_at=now() where account_id=$1 and id=$2',[users[1].id,one.attempts[1]]);
 await actor(0);mine=await rpc('sous_remakes','mine');check(mine.remakes===3&&mine.cooks===3,'A deleted cook stops counting; people counted once each');
 await db.exec('reset role');await db.query("update staygrubby.accounts set status='deleting' where id=$1",[users[2].id]);
 await actor(0);check((await rpc('sous_remakes','mine')).remakes===2,'Inactive accounts are excluded');
 await actor(1);mine=await rpc('sous_remakes','mine');check(mine.remakes===0&&mine.cooks===0,'A remaker has no remakes of their own');
 await rejects(()=>rpc('sous_remakes','dish',{dishID:creatorDish}));
 await rejects(()=>rpc('sous_remakes','recipe',{recipeID:rid}));
 await rejects(()=>rpc('sous_remakes','mine',{extra:true}),'22023');
 await rejects(()=>rpc('sous_remakes','everyone'),'22023');
 await db.exec('reset role');check(await fingerprint()===before,'Counting writes nothing');
 for(const role of ['anon']){await db.exec('reset role;set role '+role);await rejects(()=>db.query("select api.sous_remakes('mine','{}')"));}
} finally { await finish(); }
