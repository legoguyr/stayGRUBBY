import { fixture } from './social-harness.mjs';

// Every Kitchen is always findable by username (owner decision, December 13, 2026).
// Only a block, in either direction, hides someone from search.
const before = '20261213234720_profiles_always_findable.sql';
{
 // Upgrade: a profile saved as private before the migration becomes findable, other fields untouched.
 const { db, users, actor, rpc, check, finish } = await fixture({ before });
 try {
  await actor(0); await rpc('social_identity','save',{ displayName:'Jack', username:'jack', discoverable:false });
  await actor(1); await rpc('social_identity','save',{ displayName:'Guy', username:'guy_cook', discoverable:true });
  check((await rpc('social_people','search',{ query:'@Jack' })).people.length === 0, 'baseline: a private profile was hidden from search');
  await db.exec('reset role');
  const fields = "select account_id,username,display_name,share_audience,avatar_path,social_state from staygrubby.profiles order by account_id";
  const pre = JSON.stringify((await db.query(fields)).rows);
  await db.exec(await (await import('node:fs/promises')).readFile(new URL('../../supabase/migrations/'+before, import.meta.url), 'utf8'));
  check(JSON.stringify((await db.query(fields)).rows) === pre, 'backfill changes only discoverable');
  check((await db.query('select bool_and(discoverable) ok from staygrubby.profiles')).rows[0].ok, 'every existing profile is findable');
  await actor(1);
  const found = (await rpc('social_people','search',{ query:'@Jack' })).people;
  check(found.length === 1 && found[0].id === users[0].id && found[0].relationship === 'none', '@Jack (any case, with @) finds jack');
 } finally { await finish(); }
}
{
 const { db, users, actor, rpc, check, rejects, finish } = await fixture();
 try {
  for (let n = 0; n < 4; n++) { await actor(n); await rpc('social_identity','save',{ displayName:'Cook '+n, username:'find_cook_'+n, discoverable:false }); }
  check((await rpc('social_identity','get')).discoverable === true, 'saving discoverable:false still reports findable');
  await db.exec('reset role');
  check((await db.query('select bool_and(discoverable) ok from staygrubby.profiles')).rows[0].ok, 'new and re-saved profiles are always findable');
  await db.query('update staygrubby.profiles set discoverable=false');
  check((await db.query('select bool_and(discoverable) ok from staygrubby.profiles')).rows[0].ok, 'a direct update cannot hide a profile');
  check((await db.query("select not has_function_privilege('authenticated','staygrubby.profile_always_findable()','EXECUTE') ok")).rows[0].ok, 'trigger function is not callable by clients');

  await actor(1);
  check((await rpc('social_people','search',{ query:'find_cook' })).people.length === 3, 'everyone else appears in search');
  await rpc('social_people','request',{ peerID: users[0].id });
  check((await rpc('social_people','outgoing',{})).people[0].id === users[0].id, 'a request can be sent to someone found in search');

  // Blocks hide in both directions, only for that pair.
  await actor(2); await rpc('social_people','block',{ peerID: users[3].id });
  check(!(await rpc('social_people','search',{ query:'find_cook' })).people.some(p => p.id === users[3].id), 'blocker no longer finds the blocked person');
  await actor(3);
  check(!(await rpc('social_people','search',{ query:'find_cook' })).people.some(p => p.id === users[2].id), 'blocked person no longer finds the blocker');
  await rejects(() => rpc('social_people','request',{ peerID: users[2].id }));
  await actor(1);
  check((await rpc('social_people','search',{ query:'find_cook' })).people.length === 3, 'other people still find both');
 } finally { await finish(); }
}
