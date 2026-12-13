import { PGlite } from '@electric-sql/pglite';
import { storageStubSQL } from './storage-stub.mjs';
import { readFile,readdir } from 'node:fs/promises';
import { randomUUID } from 'node:crypto';
import assert from 'node:assert/strict';
// Verified production ledger: 51 baseline migrations, then these three independent
// deployments. --production-order rehearses pending migrations against that real state.
export const deployedAheadOfPending = [
 '20261120150047_dish_collections.sql',
 '20261120171728_dish_recipe_integrity.sql',
 '20261121023911_recipe_unlink_and_recently_deleted.sql'
];
// audience:'sous_chefs' runs a suite under the Sous Chefs only setting (public sharing, December 13, 2026).
export async function fixture({before, productionOrder=process.argv.includes('--production-order'), audience} = {}) {
 const db=new PGlite();let checks=0;
 await db.exec(`create role authenticated;create role anon;create role service_role;create schema auth;
 create table auth.users(id uuid primary key,is_anonymous boolean default false,deleted_at timestamptz);
 create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,not_after timestamptz);
 create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
 create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;`);
 await db.exec(storageStubSQL);
 const dir=new URL('../../supabase/migrations/',import.meta.url);
 const files=(await readdir(dir)).filter(f=>f.endsWith('.sql')).sort();
 let ordered=files;
 if(productionOrder){
  for(const f of deployedAheadOfPending)assert.ok(files.includes(f), 'Missing production predecessor: '+f);
  ordered=[...files.filter(f=>f<'20261116'),...deployedAheadOfPending,
   ...files.filter(f=>f>='20261116'&&!deployedAheadOfPending.includes(f))];
 }
 const stop=before?ordered.indexOf(before):-1;
 for(const f of stop>=0?ordered.slice(0,stop):ordered.filter(f=>!before||f<before))await db.exec(await readFile(new URL(f,dir),'utf8'));
 const users=[];
 for(let n=0;n<4;n++){
  const user=randomUUID(),session=randomUUID();
  await db.query('insert into auth.users(id) values($1)',[user]);
  await db.query('insert into auth.sessions(id,user_id) values($1,$2)',[session,user]);
  await db.exec('set role authenticated');
  await db.query("select set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claims',$2,false)",[user,JSON.stringify({sub:user,session_id:session})]);
  const receipt=(await db.query('select api.provision_account() value')).rows[0].value;
  users.push({user,session,id:receipt.account_id});await db.exec('reset role');
 }
 if(audience)await db.query('update staygrubby.profiles set share_audience=$1',[audience]);
 async function actor(n){await db.exec('reset role;set role authenticated');const u=users[n];await db.query("select set_config('request.jwt.claim.sub',$1,false),set_config('request.jwt.claims',$2,false)",[u.user,JSON.stringify({sub:u.user,session_id:u.session})]);}
 async function rpc(name,action,payload={}){return (await db.query(`select api.${name}($1,$2::jsonb) value`,[action,JSON.stringify(payload)])).rows[0].value;}
 function check(value,message){assert.ok(value,message);checks++;}
 async function rejects(fn,code='42501'){try{await fn();assert.fail('Expected rejection')}catch(e){assert.equal(e.code,code);checks++;}}
 async function cooking(n,count=1) {
  await db.exec('reset role');const owner=users[n].id,ranking=randomUUID(),attempts=[];
  await db.query("insert into staygrubby.rankings(account_id,id,name,created_at_ref,role) values($1,$2,'Fixture cooking',1000,'global')",[owner,ranking]);
  await db.query("insert into staygrubby.account_libraries(account_id,library_key,global_ranking_id,bridge_version) values($1,'local',$2,1)",[owner,ranking]);
  for(let i=0;i<count;i++){
   const dish=randomUUID(),item=randomUUID(),attempt=randomUUID();
   await db.query("insert into staygrubby.dishes(account_id,id,name,default_course_code,created_at_ref) values($1,$2,'Private fixture soup','soup',1000)",[owner,dish]);
   await db.query("insert into staygrubby.ranked_items(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty) values($1,$2,$3,'Fixture version',1000,$4,1)",[owner,item,ranking,i/10]);
   await db.query("insert into staygrubby.cooking_attempts(account_id,id,dish_id,ranked_item_id,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import) values($1,$2,$3,$4,'soup',1,1000,1000,false)",[owner,attempt,dish,item]);
   attempts.push(attempt);
  }
  return {ranking,attempts};
 }
 return {db,users,actor,rpc,cooking,check,rejects,finish:async()=>{console.log(`PASS ${checks} social assertions (${new URL(import.meta.url).pathname});`);await db.close();}};
}
