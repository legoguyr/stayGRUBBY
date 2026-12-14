import assert from 'node:assert/strict';
import {test} from 'node:test';
import worker,{destination,fallback,acquisition} from './link-worker.mjs';
const id='20000000-0000-0000-0000-000000000001';
for(const path of ['/@friendly_cook','/%40friendly_cook','/p/'+id,'/p/'+id+'/recipe','/r/'+id])test('valid private pointer retains destination: '+path,async()=>{
 let reads=0;const response=await worker.fetch(new Request('https://staygrubby.com'+path),{ASSETS:{fetch:()=>{reads++;throw Error('Private fallback must not fetch any data')}}});
 assert.equal(response.status,200);assert.equal(response.headers.get('location'),null);assert.equal(reads,0);
 assert.equal(response.headers.get('content-type'),'text/html; charset=utf-8');
 assert.equal(response.headers.get('content-disposition'),null);
 const html=await response.text();assert(html.includes('href="staygrubby://open'+decodeURIComponent(path)+'"'));assert(!html.includes('<script'));assert(!html.includes('supabase'));assert(response.headers.get('content-security-policy').includes("default-src 'none'"));
});
test('HEAD and invalid app paths are explicit HTML, never untyped download responses',async()=>{
 for(const [path,status] of [['/beta',200],['/r/'+id,200],['/p/bad',404]]){
  for(const method of ['GET','HEAD']){
   const r=await worker.fetch(new Request('https://staygrubby.com'+path,{method}),{});
   assert.equal(r.status,status);assert.equal(r.headers.get('content-type'),'text/html; charset=utf-8');
   assert.equal(r.headers.get('content-disposition'),null);assert.equal(r.headers.get('location'),null);
   assert.equal(r.headers.get('cache-control'),'no-store, no-transform');
   const text=await r.text();if(method==='HEAD')assert.equal(text,'');else assert(text.startsWith('<!doctype html>'));
  }
 }
});
for(const path of ['/@ab','/@a__b','/@evil/extra','/p/bad','/p/'+id+'/history','/%40%22%3Ebad'])test('malformed path has no app action: '+path,()=>{assert.equal(destination(new URL('https://staygrubby.com'+path)),null)});
test('association is JSON200 without redirect and matches actual native identity',async()=>{const r=await worker.fetch(new Request('https://staygrubby.com/.well-known/apple-app-site-association'),{});assert.equal(r.status,200);assert.equal(r.headers.get('location'),null);const j=await r.json();assert.deepEqual(j.applinks.details[0].appIDs,['5DSB36G7LZ.com.guyrettig.StayGrubby']);assert.deepEqual(j.applinks.details[0].components.map(x=>x['/']),['/@*','/p/*','/r/*']);});
test('fallback makes no existence claim or public content request',async()=>{const a=await (await worker.fetch(new Request('https://staygrubby.com/p/'+id),{})).text();const b=await (await worker.fetch(new Request('https://staygrubby.com/p/30000000-0000-0000-0000-000000000001'),{})).text();assert.equal(a.replaceAll(id,'ID'),b.replaceAll('30000000-0000-0000-0000-000000000001','ID'));});
test('unsupported methods cannot write; canonical pages use exact assets',async()=>{const r=await worker.fetch(new Request('https://staygrubby.com/p/'+id,{method:'POST'}),{});assert.equal(r.status,405);let path;const p=await worker.fetch(new Request('https://staygrubby.com/privacy'),{ASSETS:{fetch:r=>{path=new URL(r.url).pathname;return new Response('Canonical policy')}}});assert.equal(path,'/privacy.html');assert.equal(p.status,200);for(const route of ['/community-guidelines']){await worker.fetch(new Request('https://staygrubby.com'+route),{ASSETS:{fetch:r=>{path=new URL(r.url).pathname;return new Response('Legal page')}}});assert.equal(path,route+'.html');}});

test('root explicitly serves index without HTML canonicalization',async()=>{
 let seen;const r=await worker.fetch(new Request('https://staygrubby.com/'),{ASSETS:{fetch:async request=>{seen=new URL(request.url).pathname;return new Response('home')}}});
 assert.equal(r.status,200);assert.equal(seen,'/index.html');assert.equal(await r.text(),'home');
});

test('beta and private pointers offer the verified Apple invitation without a redirect', async () => {
 for (const path of ['/beta','/@friendly_cook','/p/'+id,'/p/'+id+'/recipe','/r/'+id]) {
  const response = await worker.fetch(new Request('https://staygrubby.com'+path),{});
  assert.equal(response.status,200);
  assert.equal(response.headers.get('location'),null);
  const html=await response.text();
  if (path === '/beta') assert.match(html,/<h1>We’re in beta\.<\/h1>/);
  assert.match(html,/Join StayGrubby Beta/);
  assert.match(html,/<a class="button" href="https:\/\/testflight\.apple\.com\/join\/JWckxC4r">Join StayGrubby Beta<\/a>/);
  assert.doesNotMatch(html,/<script|supabase|private-notes/i);
 }
});
test('referral is bounded, optional and only carried to the same native destination', () => {
 const base='https://staygrubby.com/r/'+id;
 const native='staygrubby://open/r/'+id;
 assert.equal(destination(new URL(base+'?ref=Abcd_01234567890')),native+'?ref=Abcd_01234567890');
 assert.equal(destination(new URL(base+'?ref=%22%3Ebad')),native);
 assert.equal(destination(new URL(base+'?ref=Abcd_01234567890&ref=Abcd_01234567890')),native);
 assert.equal(destination(new URL(base+'?ref=Abcd_01234567890&redirect=bad')),native+'?ref=Abcd_01234567890');
});
test('tracking and unknown query parameters never break a shared link and are never forwarded',async()=>{
 const fb='?fbclid=PAZnRzaAWMByBleHRuA2FlbQIxMQBwZG9mAmZkaWQWUUBAbiY4WnV3Lg3aF48JJXvi9l6P4nNydGMGYXBwX2lkDzEyNDAyNDU3NDI4NzQxNAABp-jYk_uVqTjuUB4UHsdHTrN2WxJ_RY2pXXp_GR5D35Pt3NiYref3xfqqpfZR_aem_UqwlyMDjCA6QIqpCowmeKA';
 for(const path of ['/@friendly_cook','/p/'+id,'/p/'+id+'/recipe','/r/'+id]){
  for(const query of [fb,'?utm_source=ig&utm_medium=social&igshid=abc','?token=secret','?redirect=https://evil.invalid','?ref=Abcd_01234567890&fbclid=x']){
   const native='staygrubby://open'+path+(query.includes('ref=')?'?ref=Abcd_01234567890':'');
   assert.equal(destination(new URL('https://staygrubby.com'+path+query)),native);
   const r=await worker.fetch(new Request('https://staygrubby.com'+path+query),{});
   assert.equal(r.status,200);const html=await r.text();
   assert.match(html,/<h1>(?!Link unavailable)/);assert(html.includes('href="'+native+'"'));
   assert(!/fbclid|utm_|igshid|evil|token=/.test(html));
  }
 }
});

test('App Store launch flip: store URL gives Apple\'s badge, its credit and a Smart App Banner, never beta wording',()=>{
 const store='https://apps.apple.com/us/app/staygrubby/id1234567890';
 assert.deepEqual(acquisition(store),{url:store,store:true,appID:'1234567890'});
 assert.equal(acquisition('https://apps.apple.com/us/app/bad_slug/id1').url,null);
 for(const html of [fallback('staygrubby://open/r/'+id,false,false,store),fallback(null,false,true,store)]){
  assert(html.includes(`<a class="store-badge" href="${store}"><img src="/assets/brand/app-store-badge.svg" alt="Download on the App Store" width="120" height="40"></a>`));
  assert.equal(html.match(/app-store-badge\.svg/g).length,1);
  assert(html.includes('App Store is a service mark of Apple Inc.'));
  assert(html.includes('<meta name="apple-itunes-app" content="app-id=1234567890">'));
  assert(!/testflight|in beta|beta access/i.test(html));
 }
 const beta=fallback(null,false,true,'https://testflight.apple.com/join/EXAMPLE1');
 assert(beta.includes('We’re in beta.')&&!beta.includes('apple-itunes-app')&&!beta.includes('app-store-badge')&&!beta.includes('Apple Inc.'));
});
