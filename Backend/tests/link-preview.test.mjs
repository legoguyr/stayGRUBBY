import { randomUUID } from 'node:crypto';
import { fixture } from './social-harness.mjs';

// Shared-link previews (owner decision, December 30, 2026): name and photo for Public items only.
const { db, users, actor, rpc, cooking, check, rejects, finish } = await fixture();
try {
 for (let n = 0; n < 2; n++) { await actor(n); await rpc('social_identity','save',{ displayName:'Cook '+n, username:'preview_cook_'+n, discoverable:true }); }
 const owner = users[0].id, [post, draft, plain] = [randomUUID(), randomUUID(), randomUUID()], [recipe, secret, photoRecipe] = [randomUUID(), randomUUID(), randomUUID()], asset = randomUUID();
 const { attempts } = await cooking(0, 3);
 await db.exec('reset role');
 const insert = 'insert into staygrubby.social_posts(id,author_id,source_attempt_id,title,version_title,post_description,score_text,published,photo_path,photo_ready) values($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)';
 await db.query(insert,[post,owner,attempts[0],'Shakshuka','Extra feta','For the family','9.1',true,`${owner}/${post}.jpg`,true]);
 await db.query(insert,[draft,owner,attempts[1],'Draft soup',null,null,null,false,`${owner}/${draft}.jpg`,true]);
 await db.query(insert,[plain,owner,attempts[2],'Plain rice',null,null,null,true,`${owner}/${plain}.jpg`,false]);
 for (const [id, visibility, content] of [[recipe,'friends',{ title:'Shakshuka', notes:'secret step' }],[secret,'private',{ title:'Secret sauce' }],[photoRecipe,'friends',{ title:'Duck', photoID:asset }]]) {
  await db.query('insert into staygrubby.recipes(id,owner_id,content,visibility) values($1,$2,$3,$4)',[id,owner,JSON.stringify(content),visibility]);
  await db.query('insert into staygrubby.recipe_revisions(recipe_id,revision,content) values($1,1,$2) on conflict do nothing',[id,JSON.stringify(content)]);
 }
 await db.query("insert into staygrubby.recipe_photos(id,owner_id,path,sha256,byte_count,ready) values($1::uuid,$2::uuid,$2::text||'/'||$1::text||'.jpg',repeat('a',64),10,true)",[asset,owner]);
 await db.query('insert into staygrubby.post_recipes(post_id,recipe_id,recipe_revision) values($1,$2,1)',[post,recipe]);

 const preview = async (kind, id) => { await db.exec('reset role;set role service_role'); const value = (await db.query('select api.link_preview($1,$2) value',[kind,id])).rows[0].value; await db.exec('reset role'); return value; };
 const same = (value, expected, message) => check(JSON.stringify(Object.entries(value ?? {}).sort()) === JSON.stringify(Object.entries(expected).sort()), message+': '+JSON.stringify(value));
 const postPhoto = { bucket:'social-photos', path:`${owner}/${post}.jpg` };
 same(await preview('post',post),{ title:'Shakshuka', ...postPhoto },'a public post gives only its name and photo');
 same(await preview('post',plain),{ title:'Plain rice' },'an unfinished photo is left out');
 same(await preview('recipe',recipe),{ title:'Shakshuka', ...postPhoto },'a Recipe without a photo uses its public post photo');
 same(await preview('recipe',photoRecipe),{ title:'Duck', bucket:'recipe-photos', path:`${owner}/${asset}.jpg` },'a Recipe uses its own photo');
 same(await preview('post_recipe',post),{ title:'Shakshuka', ...postPhoto },'a Recipe shared on a post');
 for (const [kind, id] of [['post',draft],['recipe',secret],['post_recipe',plain],['post',randomUUID()],['recipe',post],['dish',post],['post',null],[null,post]]) check(await preview(kind,id) === null, 'nothing for '+kind);

 // Only the server may ask.
 for (const role of ['anon','authenticated']) {
  await db.exec('reset role;grant usage on schema api to anon;set role '+role);
  await rejects(() => db.query('select api.link_preview($1,$2)',['post',post]));
 }
 await db.exec('reset role');

 const gone = async (message, change, undo) => {
  await db.exec('reset role'); await db.query(change,[owner]);
  for (const [kind, id] of [['post',post],['recipe',recipe],['post_recipe',post]]) check(await preview(kind,id) === null, message+' '+kind);
  await db.query(undo,[owner]); check((await preview('post',post)).title === 'Shakshuka', message+' undone');
 };
 await gone('Sous Chefs only hides',"update staygrubby.profiles set share_audience='sous_chefs' where account_id=$1","update staygrubby.profiles set share_audience='public' where account_id=$1");
 await gone('suspended profile hides',"update staygrubby.profiles set social_state='hidden' where account_id=$1","update staygrubby.profiles set social_state='active' where account_id=$1");
 await gone('hidden by staff',"with r as(update staygrubby.recipes set moderation_state='hidden' where owner_id=$1) update staygrubby.social_posts set moderation_state='hidden' where author_id=$1","with r as(update staygrubby.recipes set moderation_state='active' where owner_id=$1) update staygrubby.social_posts set moderation_state='active' where author_id=$1");
 await db.query("update staygrubby.recipes set visibility='private' where id=$1",[recipe]);
 check(await preview('recipe',recipe) === null && await preview('post_recipe',post) === null, 'a Recipe made private disappears');
 await db.query('update staygrubby.social_posts set deleted_at=now() where id=$1',[post]);
 check(await preview('post',post) === null, 'a deleted post disappears');
} finally { await finish(); }
