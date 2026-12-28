import {fixture} from './social-harness.mjs';
import {randomUUID} from 'node:crypto';

// Tag a Sous Chef lists the people you cook with most first (owner request, December 19, 2026).
const {db,users,actor,rpc,cooking,check,rejects,finish}=await fixture();
try {
 for (let n=0;n<4;n++) { await actor(n); await rpc('social_identity','save',{displayName:'Tagger '+n,username:'tagger_'+n}); }
 for (const n of [1,2,3]) { await actor(0); await rpc('social_people','request',{peerID:users[n].id}); await actor(n); await rpc('social_people','accept',{peerID:users[0].id}); }
 await actor(1); await rpc('social_people','request',{peerID:users[2].id}); await actor(2); await rpc('social_people','accept',{peerID:users[1].id});
 const a=await cooking(0,7), b=await cooking(1,1);
 const frequent=async()=>(await rpc('sous_chef_tags','frequent')).people.map(p=>p.id);
 await actor(0);
 check((await frequent()).length===0,'No tagging history means no frequent Sous Chefs (alphabetical fallback)');
 const tag=async(i,ids)=>{const eventID=randomUUID();await rpc('social_cooking','create',{eventID,attemptID:a.attempts[i],participantIDs:ids,confirmed:true});return eventID;};
 // Tagger 2 three times, Tagger 1 once (just now), Tagger 3 twice but over a year ago.
 await tag(0,[users[2].id]); await tag(1,[users[2].id,users[1].id]); await tag(2,[users[2].id]);
 const old1=await tag(3,[users[3].id]), old2=await tag(4,[users[3].id]);
 await db.exec('reset role');
 await db.query("update staygrubby.shared_cooks set created_at=now()-interval '400 days' where id=any($1::uuid[])",[[old1,old2]]);
 await actor(0);
 check((await frequent()).join()===[users[2].id,users[1].id,users[3].id].join(),'Most often and most recent first; an old habit fades');
 const card=(await rpc('sous_chef_tags','frequent')).people[0];
 check(card.username==='tagger_2' && card.displayName==='Tagger 2' && card.relationship==='friends','Returns the same person card as the Sous Chef list');
 // Two more tags for Tagger 1 (three in all, more recent than Tagger 2's).
 await tag(5,[users[1].id]); await tag(6,[users[1].id]);
 check((await frequent())[0]===users[1].id,'Tagging someone more often moves them up');
 // A removed invitation does not count.
 await db.exec('reset role');
 await db.query("update staygrubby.shared_participants set state='removed' where account_id=$1",[users[1].id]);
 await actor(0);
 check((await frequent()).join()===[users[2].id,users[3].id].join(),'Removed tags are ignored');
 // Only the caller's own tagging history; never another account's.
 await actor(1);
 check((await frequent()).length===0,'A Sous Chef does not see who you tag');
 const e=randomUUID(); await rpc('social_cooking','create',{eventID:e,attemptID:b.attempts[0],participantIDs:[users[2].id],confirmed:true});
 check((await frequent()).join()===users[2].id,'Each account ranks only its own tags');
 // No longer Sous Chefs or blocked: hidden.
 await actor(0); await rpc('social_people','block',{peerID:users[3].id});
 check((await frequent()).join()===users[2].id,'A blocked person drops out');
 await actor(0); await rpc('social_people','remove',{peerID:users[2].id});
 check((await frequent()).length===0,'A former Sous Chef drops out');
 await rejects(()=>rpc('sous_chef_tags','everyone'),'22023');
 await db.exec('reset role');
 check((await db.query("select not has_function_privilege('anon','api.sous_chef_tags(text,jsonb)','EXECUTE') and has_function_privilege('authenticated','api.sous_chef_tags(text,jsonb)','EXECUTE') and not has_function_privilege('anon','staygrubby.sous_chef_tags(text,jsonb)','EXECUTE') ok")).rows[0].ok,'Authenticated only');
} finally { await finish(); }
