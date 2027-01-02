import { storageStubSQL } from './storage-stub.mjs';
import { PGlite } from '@electric-sql/pglite';
import { readFile, readdir } from 'node:fs/promises';
import assert from 'node:assert/strict';

// A disposable PostgreSQL engine. These stubs emulate only the JWT-to-auth.uid SQL
// boundary, not real authentication, token validation, PostgREST or Storage.
const db = new PGlite();
let checks = 0;
const check = (value, message) => { assert.ok(value, message); checks++; };
const a='10000000-0000-0000-0000-000000000001', b='10000000-0000-0000-0000-000000000002';
const ua='20000000-0000-0000-0000-000000000001', ub='20000000-0000-0000-0000-000000000002';
const ranking='30000000-0000-0000-0000-000000000001';
const item1='40000000-0000-0000-0000-000000000001', item2='40000000-0000-0000-0000-000000000002';
await db.exec(`create role authenticated; create role anon; create role service_role; create schema auth;
 create table auth.users(id uuid primary key,is_anonymous boolean default false,deleted_at timestamptz);
 create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,not_after timestamptz);
 create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
 create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;`);
await db.exec(storageStubSQL);
const migrationDirectory = new URL('../../supabase/migrations/', import.meta.url);
const migrations = (await readdir(migrationDirectory)).filter(name => name.endsWith('.sql')).sort();
check(migrations.length === 91 && migrations.at(-1).endsWith('_recipe_sources.sql') && migrations.at(-2).endsWith('_recipe_videos.sql') && migrations.at(-3).endsWith('_recipe_components.sql') && migrations.at(-4).endsWith('_discover_feed.sql') && migrations.at(-5).endsWith('_sous_remake_totals.sql') && migrations.at(-6).endsWith('_link_preview.sql') && migrations.at(-7).endsWith('_rerank_after_delete.sql') && migrations.at(-8).endsWith('_credit_opens_post.sql') && migrations.at(-9).endsWith('_show_cook_tags.sql') && migrations.at(-10).endsWith('_ticket_food.sql') && migrations.at(-11).endsWith('_kitchen_pages.sql') && migrations.at(-12).endsWith('_credit_visible_to_everyone.sql') && migrations.at(-13).endsWith('_tag_tickets.sql') && migrations.at(-14).endsWith('_remake_original_creator.sql') && migrations.at(-15).endsWith('_sous_chef_tag_order.sql') && migrations.at(-16).endsWith('_profiles_always_findable.sql') && migrations.at(-17).endsWith('_public_sharing.sql') && migrations.at(-18).endsWith('_recipes_per_cook.sql') && migrations.at(-19).endsWith('_recipe_cooks_index.sql') && migrations.at(-20).endsWith('_sous_remakes_post_count.sql') && migrations.at(-21).endsWith('_sous_remakes_recipe_attribution.sql') && migrations.at(-22).endsWith('_sous_remakes.sql') && migrations.at(-23).endsWith('_love_it_reaction.sql') && migrations.at(-24).endsWith('_staff_status.sql') && migrations.at(-25).endsWith('_moderation_staff_roles.sql') && migrations.at(-26).endsWith('_staff_reported_photo_operation.sql'), 'Reviewed security corrections, Love It, Sous Remakes, its Recipe attribution fix, its post count, the Recipe cook index, Recipes per cook, public sharing, always-findable profiles, Sous Chef tag order, remake original creator, tag Tickets, credit for everyone, Kitchen pages, Ticket food, shown cook tags and credits that open their post, then Discover, and Kitchen Sous Remake totals follow the accepted baseline');
const acceptedPredecessors=migrations.slice(0,-26);
check(acceptedPredecessors.length === 65 && acceptedPredecessors.at(-1).endsWith('_canonical_cook_descriptions.sql') && acceptedPredecessors.at(-2).endsWith('_recipe_share_option_integrity.sql') && acceptedPredecessors.at(-3).endsWith('_report_based_image_publishing.sql') && acceptedPredecessors.at(-4).endsWith('_free_manual_image_moderation.sql') && acceptedPredecessors.at(-5).endsWith('_social_dish_identity.sql') && acceptedPredecessors.at(-6).endsWith('_image_moderation_foundation.sql') && acceptedPredecessors.at(-7).endsWith('_public_text_screening.sql') && acceptedPredecessors.at(-8).endsWith('_private_recipe_authorization.sql') && acceptedPredecessors.at(-9).endsWith('_idempotent_post_descriptions.sql') && acceptedPredecessors.at(-10).endsWith('_dish_owned_recipe_share_options.sql') && acceptedPredecessors.at(-11).endsWith('_public_mvp_moderation.sql') && acceptedPredecessors.at(-12).endsWith('_recipe_unlink_and_recently_deleted.sql') && acceptedPredecessors.at(-13).endsWith('_dish_recipe_integrity.sql') && acceptedPredecessors.at(-14).endsWith('_dish_collections.sql') && acceptedPredecessors.at(-15).endsWith('_idempotent_acknowledgements.sql') && acceptedPredecessors.at(-16).endsWith('_storage_safeguards.sql') && acceptedPredecessors.at(-17).endsWith('_erase_account_cooking_photo_manifests.sql') && acceptedPredecessors.some(name => name.endsWith('_non_retryable_conflicts.sql')) && acceptedPredecessors.some(name => name.endsWith('_food_bible_diet_index.sql')) && acceptedPredecessors.some(name => name.endsWith('_feature_flags.sql')) && acceptedPredecessors.some(name => name.endsWith('_dish_recipe_identity.sql')) && acceptedPredecessors.some(name => name.endsWith('_food_bible_dish_resolution.sql')) && acceptedPredecessors.some(name => name.endsWith('_dish_recipe_links.sql')) && acceptedPredecessors.some(name => name.endsWith('_recipe_cook_lifecycle.sql')) && acceptedPredecessors.some(name => name.endsWith('_ranking_assessment_client_guard.sql')) && acceptedPredecessors.some(name => name.endsWith('_dish_linked_recipe_components.sql')) && acceptedPredecessors.some(name => name.endsWith('_cookbook_search_index.sql')) && acceptedPredecessors.some(name => name.endsWith('_recipe_import_budget.sql')) && acceptedPredecessors.some(name => name.endsWith('_recipe_social_integration.sql')) && acceptedPredecessors.some(name => name.endsWith('_recipe_owned_copy_share_options.sql')) && acceptedPredecessors.some(name => name.endsWith('_stage3_directed_social_sharing.sql')) && acceptedPredecessors.some(name => name.endsWith('_stage4_recipe_cook_experience.sql')), 'Approved migration chain includes directed sharing and preserved Recipe foundations');
const initial = (await Promise.all(migrations.map(name => readFile(new URL(name, migrationDirectory), 'utf8')))).join('');
check(initial === await readFile(new URL('../schema.sql', import.meta.url), 'utf8'), 'Reference and complete migration chain agree');
for (const name of migrations) await db.exec(await readFile(new URL(name, migrationDirectory), 'utf8'));
const capacitySignals = async metrics => (await db.query(
  'select operations.capacity_signals($1::jsonb) as signals', [JSON.stringify(metrics)]
)).rows[0].signals;
check(Object.keys(await capacitySignals({ database_bytes:262143999, storage_bytes:699999999, app_rows_per_minute:null })).length===0,
  'Quiet capacity samples and missing rate observations do not emit alarms');
assert.deepEqual(await capacitySignals({ database_bytes:262144000, visible_disk_bytes:1200000000, storage_bytes:700000000, storage_unknown_sizes:1 }),
  { database_bytes:'warning', visible_disk_bytes:'warning', storage_bytes:'warning', storage_unknown_sizes:'warning' });
checks++;
check((await capacitySignals({visible_disk_bytes:1400000000})).visible_disk_bytes==='incident',
  'The disk floor includes an intermediate incident threshold');
assert.deepEqual(await capacitySignals({ visible_disk_bytes:1600000000, wal_bytes:629145600, storage_bytes:900000000,
  app_rows_per_minute:5000, wal_generated_bytes_per_minute:134217728, excess_rollbacks_per_minute:300 }),
  { visible_disk_bytes:'critical', wal_bytes:'critical', storage_bytes:'critical', app_rows_per_minute:'critical',
    wal_generated_bytes_per_minute:'critical', excess_rollbacks_per_minute:'critical' });
checks++;
check((await db.query("select bool_and(not has_schema_privilege(role,'operations','USAGE') and not has_table_privilege(role,'operations.capacity_state','SELECT') and not has_function_privilege(role,'operations.sample_capacity()','EXECUTE')) access_is_closed from unnest(array['anon','authenticated','service_role']) role")).rows[0].access_is_closed,
  'The sampler and aggregate results are accessible only to database operators');
const databasePath = (await db.query('show data_directory')).rows[0].data_directory;
db.Module.FS_createPath(databasePath, 'log', true, true);
await db.exec(`create schema cron;
 create table cron.job (jobid integer primary key, jobname text, username text);
 create table cron.job_run_details (runid integer primary key, jobid integer, end_time timestamptz);
 insert into cron.job values (1,'staygrubby-capacity',current_user),(2,'other-job',current_user);
 insert into cron.job_run_details select n,1,now()-interval '8 days' from generate_series(1,200) n;
 insert into cron.job_run_details values (201,1,now()),(202,1,null),(203,2,now()-interval '9 days');`);
check(Object.keys((await db.query('select operations.sample_capacity() as signals')).rows[0].signals).length===0,
  'Collector runs against a quiet disposable PostgreSQL instance');
const firstSample = (await db.query('select * from operations.capacity_state')).rows[0];
check(firstSample.metrics.visible_disk_bytes > 0 && firstSample.metrics.storage_objects === 0,
  'Collector separates local database/WAL size from object Storage');
check((await db.query('select count(*)::int as n from cron.job_run_details where runid<=200')).rows[0].n===8,
  'One run deletes at most 192 expired diagnostics');
await db.exec("update operations.capacity_state set sampled_at=sampled_at-interval '5 minutes', metrics=metrics||'{\"app_row_changes\":-6000}'::jsonb");
check((await db.query('select operations.sample_capacity() as signals')).rows[0].signals.app_rows_per_minute==='warning',
  'A measured write burst emits a warning');
const retainedRuns = (await db.query('select runid from cron.job_run_details order by runid')).rows.map(row => row.runid);
assert.deepEqual(retainedRuns, [201,202,203]);
checks++;
check((await db.query('select count(*)::int as n from operations.capacity_state')).rows[0].n===1,
  'Later measurements replace the one retained sample');
await assert.rejects(db.exec("insert into operations.capacity_state values (false, now(), now(), '{}', '{}', null)"), { code:'23514' });
checks++;
await db.exec(`insert into auth.users(id) values('${ua}'),('${ub}');
 insert into staygrubby.accounts(id) values('${a}'),('${b}');
 insert into staygrubby.auth_account_links(auth_user_id,account_id) values('${ua}','${a}'),('${ub}','${b}');
 insert into staygrubby.rankings(account_id,id,name,created_at_ref,role) values
 ('${a}','${ranking}','A cooking',123.1234567,'global'),('${b}','${ranking}','B cooking',123.1234567,'global');
 insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values
 ('${a}','${item1}','${ranking}','One',1,0.12345678901234567,1),
 ('${a}','${item2}','${ranking}','Two',2,-0.12345678901234567,1);`);
async function rejects(sql, message, code) {
 try { await db.exec(sql); assert.fail(message); }
 catch (error) { if (error.code) { if(code) assert.equal(error.code,code); checks++; } else throw error; }
}
async function actor(user) {
 await db.exec(`reset role; set role authenticated; select set_config('request.jwt.claim.sub','${user}',false)`);
}
await actor(ua);
check((await db.query('select id from staygrubby.accounts')).rows[0].id===a,'Auth identity maps to separate permanent account');
check((await db.query('select name from staygrubby.rankings')).rows.length===1,'A sees only one owned ranking');
check((await db.query('select name from staygrubby.rankings')).rows[0].name==='A cooking','A cannot see B');
await rejects(`insert into staygrubby.rankings(account_id,id,name,created_at_ref,role) values('${b}',gen_random_uuid(),'Forged',0,'historical')`,'Client cannot write another owner','42501');
await rejects(`update staygrubby.ranked_items set strength=9`,'Client cannot forge ranking caches or server versions','42501');
await rejects(`select * from staygrubby.auth_account_links`,'Private auth mapping is not a profile','42501');
await rejects(`update staygrubby.rankings set account_id='${b}'`,'Client cannot reassign ownership','42501');
await rejects(`insert into staygrubby.auth_account_links(auth_user_id,account_id) values(gen_random_uuid(),'${a}')`,'Client cannot forge identity links','42501');
await rejects(`truncate staygrubby.rankings cascade`,'TRUNCATE cannot bypass RLS','42501');
await rejects(`delete from staygrubby.rankings`,'Client cannot bypass atomic deletion','42501');
await actor(ub);
check((await db.query('select name from staygrubby.rankings')).rows[0].name==='B cooking','B sees only B');
check((await db.query('select * from staygrubby.ranked_items')).rows.length===0,'B sees no A item data');
await actor('');
check((await db.query('select * from staygrubby.rankings')).rows.length===0,'Expired/missing identity sees no private rows');
await db.exec('reset role; set role anon');
await rejects('select * from staygrubby.rankings','Anonymous API role denied','42501');
await rejects('select staygrubby.current_account_id()','Anonymous private helper denied','42501');
await db.exec('reset role');
await rejects(`insert into staygrubby.rankings(account_id,id,name,created_at_ref,role) values('${a}',gen_random_uuid(),'Duplicate',0,'global')`,'One active global ranking','23505');
await rejects(`insert into staygrubby.comparisons(account_id,id,ranking_id,first_item_id,second_item_id,preferred_item_id,is_tie,timestamp_ref) values('${b}',gen_random_uuid(),'${ranking}','${item1}','${item2}','${item1}',false,123)`,'Cross-account evidence rejected','23503');
await rejects(`insert into staygrubby.comparisons(account_id,id,ranking_id,first_item_id,second_item_id,preferred_item_id,is_tie,timestamp_ref) values('${a}',gen_random_uuid(),'${ranking}','${item1}','${item1}','${item1}',false,123)`,'Self-comparison rejected','23514');
await rejects(`insert into staygrubby.comparisons(account_id,id,ranking_id,first_item_id,second_item_id,preferred_item_id,is_tie,timestamp_ref) values('${a}',gen_random_uuid(),'${ranking}','${item1}','${item2}','${item1}',true,123)`,'Tie cannot have a winner','23514');
await db.exec(`insert into staygrubby.comparisons(account_id,id,ranking_id,first_item_id,second_item_id,preferred_item_id,is_tie,timestamp_ref) values
 ('${a}',gen_random_uuid(),'${ranking}','${item1}','${item2}','${item1}',false,123.1234567),
 ('${a}',gen_random_uuid(),'${ranking}','${item1}','${item2}',null,true,124.1234567);`);
check((await db.query('select * from staygrubby.comparisons')).rows.length===2,'Repeated pair and tie remain separate observations');
await rejects(`update staygrubby.ranked_items set strength='NaN'::double precision`,'Non-finite cache rejected','23514');
await rejects(`update staygrubby.ranked_items set id=gen_random_uuid()`,'Stable UUID cannot be replaced','P0001');
await rejects(`update staygrubby.comparisons set timestamp_ref=999`,'Evidence is immutable','P0001');
await rejects(`update staygrubby.ranked_items set account_id='${b}'`,'Owner cannot be reassigned even by a generic update','P0001');
const old=(await db.query('select row_version from staygrubby.ranked_items limit 1')).rows[0].row_version;
await db.exec(`update staygrubby.ranked_items set name='Renamed',row_version=999`);
check(Number((await db.query('select row_version from staygrubby.ranked_items limit 1')).rows[0].row_version)===Number(old)+1,'Version assigned by server trigger');
await db.exec(`insert into staygrubby.tags(account_id,tag_key,kind_code,value,label) values
 ('${a}','contains:milk','contains','milk','Milk'),('${a}','allergy:milkFree','allergy','milkFree','Milk-Free')`);
check((await db.query('select * from staygrubby.tags')).rows.length===2,'Contains and legacy Free remain distinct');
await rejects(`insert into staygrubby.tags(account_id,tag_key,kind_code,value,label) values('${a}','contains:milkFree','allergy','milkFree','Bad')`,'Tag key semantics cannot be inverted','23514');
await db.exec(`insert into staygrubby.profiles(account_id,username) values('${a}','Chef');`);
await rejects(`insert into staygrubby.profiles(account_id,username) values('${b}','chef')`,'Username uniqueness is case-insensitive; no recycling function','23505');
await db.exec(`update staygrubby.rankings set deleted_at=now() where account_id='${a}'; update staygrubby.accounts set status='deleting' where id='${a}'`);
await actor(ua);
check((await db.query('select * from staygrubby.rankings')).rows.length===0,'Deleting account loses private access without relying on stale JWT claims');
await db.exec('reset role');
const exposed=(await db.query(`select count(*)::int n from pg_tables where schemaname='staygrubby' and not rowsecurity`)).rows[0].n;
check(exposed===0,'Every application table has RLS');
check((await db.query(`select count(*)::int n from pg_tables where schemaname='staygrubby'`)).rows[0].n===50,'Private application tables retain reporting and historical audit without approval queues, plus the 30-day Recipe trash, Recipe tags and day-long video searches');
const permissions = (await db.query(`select c.relname,
 has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') as anon_access,
 has_table_privilege('authenticated',c.oid,'INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') as client_write,
 has_table_privilege('authenticated',c.oid,'SELECT') as client_read
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where n.nspname='staygrubby' and c.relkind='r'`)).rows;
check(permissions.every(p => !p.anon_access && !p.client_write), 'No client write/bypass privileges on any table');
check(permissions.every(p => p.client_read === !['auth_account_links','account_deletion_jobs','username_reservations','friendships','social_blocks','social_posts','social_comments','social_likes','social_reports','shared_cooks','recipe_tags','shared_participants','cooking_origins','social_notifications','recipes','recipe_tickets','recipe_cooks','profile_routes','dish_recipes','dish_recipe_links','feature_flags','recipe_revisions','recipe_import_usage','recipe_import_reservations','recipe_photos','post_recipes','recipe_forks','recipe_cook_links','recipe_activity','recipe_trash','moderation_reviewers','moderation_actions','staff_role_audit','image_review_actions','video_searches'].includes(p.relname)), 'Only intended owner-readable tables have SELECT grants');
check(!(await db.query(`select has_function_privilege('anon','staygrubby.current_account_id()','EXECUTE') as access`)).rows[0].access, 'No anonymous helper execution');
check(!(await db.query(`select has_function_privilege('authenticated','staygrubby.stamp_record()','EXECUTE') as access`)).rows[0].access, 'Trigger helper is not a client RPC');
await db.exec(`delete from auth.users where id='${ua}'`);
check((await db.query(`select * from staygrubby.accounts where id='${a}'`)).rows.length===1, 'Deleting provider identity does not delete permanent account');
check((await db.query(`select * from staygrubby.auth_account_links where auth_user_id='${ua}'`)).rows.length===0, 'Deleted Auth identity link cascades');
await db.exec(`delete from staygrubby.accounts where id='${a}'`);
check((await db.query(`select * from staygrubby.rankings where account_id='${a}'`)).rows.length===0, 'Explicit account erasure cascades cooking data');
// Provisioning uses simulated verified claims/sessions only in this disposable DB.
const newcomer='20000000-0000-0000-0000-000000000003';
const sid='60000000-0000-0000-0000-000000000003';
const anonymous='20000000-0000-0000-0000-000000000004';
const anonymousSession='60000000-0000-0000-0000-000000000004';
await db.exec(`insert into auth.users(id) values('${newcomer}');
 insert into auth.sessions(id,user_id) values('${sid}','${newcomer}');
 insert into auth.users(id,is_anonymous) values('${anonymous}',true);
 insert into auth.sessions(id,user_id) values('${anonymousSession}','${anonymous}');`);
await db.exec('set role anon');
await rejects('select api.provision_account()', 'Anonymous API role cannot provision', '42501');
await db.exec('reset role');
await actor('');
await rejects('select api.provision_account()', 'No authenticated identity cannot provision', '42501');
await actor(newcomer);
await rejects('select api.provision_account()', 'Missing live session cannot provision', '42501');
await db.exec(`select set_config('request.jwt.claims','{"session_id":"${sid}"}',false)`);
const first=(await db.query('select api.provision_account() as result')).rows[0].result;
check(first.auth_user_id===newcomer && first.account_id!==newcomer, 'Permanent account independent from authenticated identity');
check(first.format_version===1 && first.sync_revision===0 && first.library_state==='uninitialized', 'New account explicitly has no library');
const repeated=await Promise.all(Array.from({length:20},()=>db.query('select api.provision_account() as result')));
check(repeated.every(r=>r.rows[0].result.account_id===first.account_id), 'Queued/retried provisioning returns the same account');
await rejects(`select api.provision_account('${ub}'::uuid)`, 'No caller-supplied identity overload exists', '42883');
await rejects(`update staygrubby.auth_account_links set account_id='${b}'`, 'Provisioned client still cannot reassign links', '42501');
await db.exec('reset role');
check((await db.query(`select count(*)::int n from staygrubby.auth_account_links where auth_user_id='${newcomer}'`)).rows[0].n===1,'Exactly one protected link');
check((await db.query(`select count(*)::int n from staygrubby.profiles where account_id='${first.account_id}'`)).rows[0].n===1,'Exactly one minimal profile');
check((await db.query(`select count(*)::int n from staygrubby.accounts where id='${first.account_id}'`)).rows[0].n===1,'Exactly one permanent account');
check((await db.query(`select count(*)::int n from staygrubby.account_libraries where account_id='${first.account_id}'`)).rows[0].n===0,'No premature library');
check((await db.query(`select count(*)::int n from staygrubby.rankings where account_id='${first.account_id}'`)).rows[0].n===0,'No premature ranking');
await db.exec(`update auth.sessions set not_after=now()-interval '1 second' where id='${sid}'`);
await actor(newcomer); await db.exec(`select set_config('request.jwt.claims','{"session_id":"${sid}"}',false)`);
await rejects('select api.provision_account()','Expired server session rejected','42501');
await db.exec('reset role'); await db.exec(`update auth.sessions set not_after=null where id='${sid}'; update staygrubby.accounts set status='deleting' where id='${first.account_id}'`);
await actor(newcomer); await db.exec(`select set_config('request.jwt.claims','{"session_id":"${sid}"}',false)`);
await rejects('select api.provision_account()','Deleting account cannot be reprovisioned','42501');
await actor(anonymous); await db.exec(`select set_config('request.jwt.claims','{"session_id":"${anonymousSession}"}',false)`);
await rejects('select api.provision_account()','Supabase anonymous Auth user rejected','42501');
await actor(ub); await db.exec(`select set_config('request.jwt.claims','{"session_id":"${sid}"}',false)`);
await rejects('select api.provision_account()','Session belonging to a different user rejected','42501');
await db.exec('reset role');
check((await db.query(`select count(*)::int n from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='api' and p.proname not in('link_preview','reserve_recipe_import','begin_recipe_import','finish_recipe_import')`)).rows[0].n===36,'Approved API includes admin-only staff roles and retains cache authorization without image approval or worker endpoints (plus recipe_library: Unlink and Recently Deleted; recipe_cooks: your own cooks of a Recipe; sous_chef_tags: your most-tagged Sous Chefs; kitchen: another person\'s shared Kitchen; video_search: worker-only shared YouTube searches)');
check((await db.query(`select count(*)::int n from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='api' and p.proname in('reserve_recipe_import','begin_recipe_import','finish_recipe_import') and not has_function_privilege('authenticated',p.oid,'EXECUTE') and not has_function_privilege('anon',p.oid,'EXECUTE') and has_function_privilege('service_role',p.oid,'EXECUTE')`)).rows[0].n===3,'Exactly three server-only import budget RPCs are additional');
check((await db.query(`select not has_function_privilege('authenticated',p.oid,'EXECUTE') and not has_function_privilege('anon',p.oid,'EXECUTE') and has_function_privilege('service_role',p.oid,'EXECUTE') ok from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='api' and p.proname='link_preview'`)).rows[0].ok,'Link previews are callable only by the server');
check((await db.query(`select count(*)::int n from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='api' and p.proname in('consume_recipe_test_login','bind_recipe_test_identity') and not has_function_privilege('authenticated',p.oid,'EXECUTE') and not has_function_privilege('anon',p.oid,'EXECUTE') and has_function_privilege('service_role',p.oid,'EXECUTE')`)).rows[0].n===2,'Both development-auth functions remain server-only');
check((await db.query(`select count(*)::int n from pg_tables where schemaname='development' and rowsecurity and not has_table_privilege('authenticated',quote_ident(schemaname)||'.'||quote_ident(tablename),'SELECT,INSERT,UPDATE,DELETE') and not has_table_privilege('anon',quote_ident(schemaname)||'.'||quote_ident(tablename),'SELECT,INSERT,UPDATE,DELETE')`)).rows[0].n===2,'Development identity tables remain closed and RLS protected');
check((await db.query(`select count(*)::int n from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='api' and p.proname in('claim_image_reviews','finish_image_review','image_moderation')`)).rows[0].n===0,'No active image approval or classifier RPCs remain');
check((await db.query(`select has_function_privilege('authenticated','api.image_access(text,text)','EXECUTE') and not has_function_privilege('anon','api.image_access(text,text)','EXECUTE') ok`)).rows[0].ok,'Fresh cache permission retains the authenticated audience boundary');
check(!(await db.query(`select has_function_privilege('anon','api.provision_account()','EXECUTE') as access`)).rows[0].access,'Anonymous function execution denied');
check(!(await db.query(`select has_function_privilege('authenticated','api.erase_account_data(uuid)','EXECUTE') as access`)).rows[0].access,'Client cannot invoke privileged account erasure');
// Library bootstrap is authenticated, empty, idempotent, owner-derived and non-destructive.
await db.exec('reset role');
await db.exec(`update staygrubby.accounts set status='active' where id='${first.account_id}'`);
await actor(newcomer); await db.exec(`select set_config('request.jwt.claims','{"session_id":"${sid}"}',false)`);
const opened=(await db.query('select api.open_account_library() result')).rows[0].result;
check(opened.account.account_id===first.account_id && opened.account.library_state==='initialized','Library uses resolved permanent owner');
check(opened.graph.libraries.length===1 && opened.graph.rankings.length===1,'One clean library and global ranking');
check(['dishes','attempts','items','comparisons','sources','tags','media','legacyItemDates'].every(k=>opened.graph[k].length===0),'New account has zero cooking/demo records');
check(opened.account.sync_revision===1,'Initialization advances revision once');
const again=(await db.query('select api.open_account_library() result')).rows[0].result;
check(JSON.stringify(again)===JSON.stringify(opened),'Lost-reply/repeat bootstrap preserves IDs and revision');
await rejects(`select api.open_account_library('${b}'::uuid)`,'No caller-supplied owner overload','42883');
await db.exec('reset role');
const personalDish='50000000-0000-0000-0000-000000000009';
await db.exec(`insert into staygrubby.dishes(account_id,id,name,default_course_code,created_at_ref) values('${first.account_id}','${personalDish}','Personal existing dish','main',123.1234567)`);
await actor(newcomer);
const existing=(await db.query('select api.open_account_library() result')).rows[0].result;
check(existing.graph.dishes.length===1 && existing.graph.dishes[0].id===personalDish,'Existing data is returned instead of replaced');
check(existing.graph.rankings[0].id===opened.graph.rankings[0].id,'Existing ranking identity preserved');
await db.exec('reset role; set role anon');await rejects('select api.open_account_library()','Anonymous bootstrap denied','42501');
await db.exec('reset role');
await db.exec(`delete from auth.sessions where id='${sid}'`);await actor(newcomer);
await rejects('select api.open_account_library()','Revoked session cannot open library','42501');

// Account deletion is owner-derived, durable and ordered. Storage byte removal is
// represented by deleting only from this disposable catalog; production uses Storage API.
const deletingUser='20000000-0000-0000-0000-000000000005';
const deletingSession='60000000-0000-0000-0000-000000000005';
await db.exec(`reset role; insert into auth.users(id) values('${deletingUser}');
 insert into auth.sessions(id,user_id) values('${deletingSession}','${deletingUser}')`);
await actor(deletingUser); await db.exec(`select set_config('request.jwt.claims','{"session_id":"${deletingSession}"}',false)`);
const deletingAccount=(await db.query('select api.provision_account() result')).rows[0].result.account_id;
const started=(await db.query('select api.begin_account_deletion() result')).rows[0].result;
check(started.accountID===deletingAccount && started.state==='requested','Deletion derives the current permanent owner');
const repeatedStart=(await db.query('select api.begin_account_deletion() result')).rows[0].result;
check(JSON.stringify(repeatedStart)===JSON.stringify(started),'Repeated deletion start is idempotent');
check((await db.query('select api.account_deletion_state() result')).rows[0].result.pending===true,'Pending deletion survives retry/relaunch lookup');
await rejects(`select api.erase_account_data('${deletingUser}'::uuid)`,'Authenticated client cannot finalize any account','42501');
await db.exec('reset role; set role anon');
await rejects('select api.begin_account_deletion()','Anonymous deletion denied','42501');
await db.exec(`reset role; insert into storage.objects(bucket_id,name,metadata,owner_id)
 values('cooking-photos','${deletingAccount}/orphan/display.jpg','{"size":10,"mimetype":"image/jpeg"}','${deletingUser}')`);
await db.exec(`set role service_role; select api.advance_account_deletion('${deletingUser}'::uuid,'apple_revoked');
 select api.advance_account_deletion('${deletingUser}'::uuid,'storage_cleared')`);
await rejects(`select api.erase_account_data('${deletingUser}'::uuid)`,'Account graph cannot erase while private photo objects remain','55000');
await db.exec(`reset role; delete from storage.objects where name like '${deletingAccount}/%'; set role service_role`);
const erased=(await db.query(`select api.erase_account_data('${deletingUser}'::uuid) result`)).rows[0].result;
check(erased.state==='account_erased','Account graph erasure records a resumable Auth-cleanup stage');
check((await db.query(`select api.erase_account_data('${deletingUser}'::uuid) result`)).rows[0].result.state==='account_erased','Account graph erasure retry is idempotent');
await db.exec('reset role');
check((await db.query(`select count(*)::int n from staygrubby.accounts where id='${deletingAccount}'`)).rows[0].n===0,'Owned graph cascades from permanent account');
check((await db.query(`select count(*)::int n from staygrubby.accounts where id='${b}'`)).rows[0].n===1,'Another account is untouched');
check((await db.query(`select count(*)::int n from staygrubby.account_deletion_jobs where auth_user_id='${deletingUser}'`)).rows[0].n===1,'Job remains until Auth deletion succeeds');
await db.exec(`delete from auth.users where id='${deletingUser}'`);
check((await db.query(`select count(*)::int n from staygrubby.account_deletion_jobs where auth_user_id='${deletingUser}'`)).rows[0].n===0,'Auth deletion removes the final deletion job');
// P0 Nov 11 2026: PostgREST retries SQLSTATE 40001/40P01 without limit, so a deterministic
// business error with those codes never returns and loops forever. Conflicts use PT409.
await db.exec('reset role');
{ const retried = await db.query(String.raw`select n.nspname||'.'||p.proname fn from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname in ('staygrubby','api','development') and (p.prosrc ~* 'errcode\s*=\s*''40(001|P01)''' or p.prosrc ~* 'errcode\s*=\s*''(serialization_failure|deadlock_detected)''')`);
  check(retried.rows.length === 0, 'No StayGrubby function raises a PostgREST-retried SQLSTATE: ' + retried.rows.map(r => r.fn).join(', ')); }
console.log(`PASS ${checks} PostgreSQL schema/RLS assertions; simulated JWT mapping, no hosted project.`);
await db.close();
