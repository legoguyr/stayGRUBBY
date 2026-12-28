import {fixture} from './social-harness.mjs';
import {randomUUID} from 'node:crypto';

// Tagged Sous Chefs show on the post before they rank it (owner request, December 28, 2026).
const {db,users,actor,rpc,cooking,check,finish}=await fixture();
try {
 for(let n=0;n<4;n++){await actor(n);await rpc('social_identity','save',{displayName:'Shown '+n,username:'shown_'+n});}
 async function friends(a,b){await actor(a);await rpc('social_people','request',{peerID:users[b].id});await actor(b);await rpc('social_people','accept',{peerID:users[a].id});}
 // 0 knows everyone; 1 and 2 know each other; 3 knows only 0.
 for(const [a,b] of [[0,1],[0,2],[0,3],[1,2]])await friends(a,b);
 const a=await cooking(0,2);
 const publish=async(n,attemptID)=>{const postID=randomUUID();await actor(n);await rpc('social_content','prepare',{postID,attemptID,expectedRevision:0,confirmed:true});return postID;};
 const seen=async(viewer,postID)=>{await actor(viewer);return (await rpc('social_feed','post',{postID})).posts[0].provenance;};
 const names=value=>(value?.people??[]).map(p=>p.username).join();
 const post=await publish(0,a.attempts[0]);
 check(await seen(0,post)===undefined,'An untagged post names nobody');

 const eventID=randomUUID();await actor(0);
 await rpc('social_cooking','create',{eventID,attemptID:a.attempts[0],participantIDs:[users[1].id,users[2].id],confirmed:true,shareDetails:true});
 const own=await seen(0,post);
 check(own.kind==='together'&&names(own)==='shown_1,shown_2','The author sees everyone they tagged right away');
 await actor(0);check(names((await rpc('social_feed','page')).posts.find(p=>p.id===post)?.provenance)==='shown_1,shown_2','The Pass itself names them, not only the post page');
 check(names(await seen(1,post))==='shown_1,shown_2','A tagged person sees themselves and the Sous Chef they know');
 check(await seen(3,post)===undefined,'Someone who knows neither tagged person sees no names, as before');

 await actor(1);await rpc('social_cooking','claim',{eventID});
 check(names(await seen(0,post))==='shown_1,shown_2','Opening Rank It keeps the name');
 await actor(2);await rpc('social_cooking','decline',{eventID});
 check(names(await seen(0,post))==='shown_1','Declining takes the name off');
 await actor(1);await rpc('social_people','block',{peerID:users[0].id});
 check(await seen(0,post)===undefined,'A block hides the name');

 // A remake with tags keeps its credit: 2 remakes 0's second cook and tags 1.
 const root=await publish(0,a.attempts[1]);
 const mine=await cooking(2,1);await actor(2);const claim=await rpc('social_cooking','recreate',{postID:root});
 await db.exec('reset role');
 await db.query("insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values($1,$2,$3,'Mine',1,0,1)",[users[2].id,claim.itemID,mine.ranking]);
 await db.query('update staygrubby.cooking_attempts set ranked_item_id=$1 where account_id=$2 and id=$3',[claim.itemID,users[2].id,mine.attempts[0]]);
 await actor(2);await rpc('social_cooking','complete',{originID:claim.id});
 await rpc('social_cooking','create',{eventID:randomUUID(),attemptID:mine.attempts[0],participantIDs:[users[1].id],confirmed:true,shareDetails:true});
 const both=await seen(2,await publish(2,mine.attempts[0]));
 check(both.kind==='recreated'&&both.creator.id===users[0].id&&names(both)==='shown_1','A remake shows both its credit and its tags');
 await db.exec('reset role');
} finally { await finish(); }
