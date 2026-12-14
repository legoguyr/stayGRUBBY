import { randomUUID } from 'node:crypto';
import { fixture } from './social-harness.mjs';

// Public sharing by default (owner decision, December 13, 2026) and Request as Sous Chef from a link.
const { db, users, actor, rpc, cooking, check, rejects, finish } = await fixture();
try {
 for (let n = 0; n < users.length; n++) { await actor(n); await rpc('social_identity','save',{ displayName:'Cook '+n, username:'link_cook_'+n, discoverable:true }); }
 const post = randomUUID(), draft = randomUUID(), shared = randomUUID(), privateRecipe = randomUUID();
 const { attempts } = await cooking(0, 2);
 await db.exec('reset role');
 check((await db.query("select bool_and(share_audience='public') ok from staygrubby.profiles")).rows[0].ok, 'every existing account defaults to public');
 await db.query("insert into staygrubby.social_posts(id,author_id,source_attempt_id,title,published) values($1,$2,$3,'Shared soup',true)",[post,users[0].id,attempts[0]]);
 await db.query("insert into staygrubby.social_posts(id,author_id,source_attempt_id,title,published) values($1,$2,$3,'Draft soup',false)",[draft,users[0].id,attempts[1]]);
 await db.query("insert into staygrubby.recipes(id,owner_id,content,visibility) values($1,$2,'{\"title\":\"Soup\"}','friends'),($3,$2,'{\"title\":\"Secret\"}','private')",[shared,users[0].id,privateRecipe]);
 await db.query("insert into staygrubby.recipe_revisions(recipe_id,revision,content) values($1,1,'{\"title\":\"Soup\"}'),($2,1,'{\"title\":\"Secret\"}')",[shared,privateRecipe]).catch(()=>{});

 // A stranger opens a public link, but The Pass stays Sous Chefs only.
 await actor(1);
 check((await rpc('social_feed','post',{ postID: post })).posts[0].id === post, 'a non-Sous Chef opens a public post');
 check((await rpc('recipes','get',{ recipeID: shared })) != null, 'a non-Sous Chef opens a Sous-Chef-shared Recipe of a public cook');
 await rejects(() => rpc('recipes','get',{ recipeID: privateRecipe }));
 await rejects(() => rpc('social_feed','post',{ postID: draft }));
 check((await rpc('social_feed','page',{})).posts.length === 0, 'The Pass does not show strangers');
 check((await rpc('social_feed','activity_page',{})).activities.length === 0, 'The Pass activity does not show strangers');

 // Request as Sous Chef from the link.
 let page = await rpc('profile_link','author',{ targetType:'post', targetID: post });
 check(page.people[0].id === users[0].id && page.isOwn === false && page.people[0].relationship === 'none', 'link author card for Request as Sous Chef');
 check(!JSON.stringify(page).includes('Shared soup'), 'author card carries no post content');
 check((await rpc('profile_link','author',{ targetType:'recipe', targetID: shared })).people[0].id === users[0].id, 'Recipe author resolves');
 await rpc('social_people','request',{ peerID: users[0].id });
 check((await rpc('profile_link','author',{ targetType:'post', targetID: post })).people[0].relationship === 'outgoing', 'request from the link works');
 await rejects(() => rpc('profile_link','author',{ targetType:'post', targetID: draft }));
 await rejects(() => rpc('profile_link','author',{ targetType:'post', targetID: randomUUID() }));
 await rejects(() => rpc('profile_link','author',{ targetType:'dish', targetID: post }), '22023');
 await rejects(() => rpc('profile_link','author',{ targetType:'post', targetID: 'not-a-uuid' }), '22023');

 // Sous Chefs see it in The Pass.
 await actor(0); await rpc('social_people','accept',{ peerID: users[1].id });
 check((await rpc('profile_link','author',{ targetType:'post', targetID: post })).isOwn === true, 'own link is recognised');
 await actor(1);
 check((await rpc('social_feed','page',{})).posts.some(p => p.id === post), 'Sous Chefs still see the post in The Pass');

 // Sous Chefs only: strangers lose access, Sous Chefs keep it; identity reports the setting.
 await actor(0);
 check((await rpc('social_identity','get')).shareAudience === 'public', 'identity reports public');
 await rejects(() => rpc('social_identity','audience',{ shareAudience:'everyone' }), '22023');
 check((await rpc('social_identity','audience',{ shareAudience:'sous_chefs' })).shareAudience === 'sous_chefs', 'owner can go Sous Chefs only');
 await actor(2);
 await rejects(() => rpc('social_feed','post',{ postID: post }));
 await rejects(() => rpc('recipes','get',{ recipeID: shared }));
 await actor(1);
 check((await rpc('social_feed','post',{ postID: post })).posts[0].id === post, 'Sous Chef keeps access when Sous Chefs only');

 // Public again also makes the Kitchen findable; blocks still win.
 // Every Kitchen is always findable (December 13, 2026): an old client asking to hide changes nothing.
 await actor(0); await rpc('social_identity','save',{ displayName:'Cook 0', username:'link_cook_0', discoverable:false });
 await actor(2); check((await rpc('profile_link','author',{ targetType:'post', targetID: post })).people[0].id === users[0].id, 'author stays findable from a link');
 await actor(0);
 const back = await rpc('social_identity','audience',{ shareAudience:'public' });
 check(back.shareAudience === 'public' && back.discoverable === true, 'going public also makes the Kitchen findable');
 await rpc('social_people','block',{ peerID: users[2].id });
 await actor(2);
 await rejects(() => rpc('social_feed','post',{ postID: post }));
 await rejects(() => rpc('profile_link','author',{ targetType:'post', targetID: post }));
 await actor(3); check((await rpc('social_feed','post',{ postID: post })).posts.length === 1, 'other viewers unaffected by a block');
 check((await rpc('profile_link','resolve',{ username:'link_cook_0' })).people[0].id === users[0].id, 'username resolve unchanged');

 await db.exec('reset role;set role anon');
 await rejects(() => rpc('social_feed','post',{ postID: post }));
 await rejects(() => rpc('profile_link','author',{ targetType:'post', targetID: post }));
 await rejects(() => db.query('select share_audience from staygrubby.profiles'));
} finally { await finish(); }
