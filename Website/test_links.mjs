import assert from 'node:assert/strict';
import {test} from 'node:test';
import worker,{destination,fallback,acquisition} from './link-worker.mjs';
// No test reaches the network: previews answer 'not public' unless a test supplies one.
const nothingPublic=async()=>new Response(null,{status:404});
globalThis.fetch=nothingPublic;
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

test('the /beta address and private pointers offer the live App Store listing without a redirect', async () => {
 for (const path of ['/beta','/@friendly_cook','/p/'+id,'/p/'+id+'/recipe','/r/'+id]) {
  const response = await worker.fetch(new Request('https://staygrubby.com'+path),{});
  assert.equal(response.status,200);
  assert.equal(response.headers.get('location'),null);
  const html=await response.text();
  assert.match(html,/<h1>Your cooking\. Your taste\.<\/h1>/);
  assert.match(html,/<a class="store-badge" href="https:\/\/apps\.apple\.com\/us\/app\/staygrubby\/id6822883725">/);
  assert.doesNotMatch(html,/testflight|in beta|join[^<]*beta/i);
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

async function withPreview(answer,run){const asked=[];globalThis.fetch=async(url,init)=>{asked.push([String(url),init]);return answer(String(url))};try{await run(asked)}finally{globalThis.fetch=nothingPublic}}
const page=async path=>(await worker.fetch(new Request('https://staygrubby.com'+path),{})).text();
const title=html=>/<meta property="og:title" content="([^"]*)">/.exec(html)?.[1];
const image=html=>/<meta property="og:image" content="([^"]*)">/.exec(html)?.[1];
const brandCard='https://staygrubby.com/assets/brand/link-preview.png';
test('a public Dish or Recipe previews by name with its photo card',()=>withPreview(()=>Response.json({title:'Shakshuka',photo:true}),async asked=>{
 for(const [path,name,card,kind] of [['/p/'+id,'Shakshuka','p','post'],['/r/'+id,'Shakshuka Recipe','r','recipe'],['/p/'+id+'/recipe','Shakshuka Recipe','c','post_recipe']]){
  const html=await page(path+'?fbclid=x');
  assert.equal(title(html),name);assert(html.includes(`<title>${name}</title>`));assert.equal(image(html),`https://staygrubby.com/preview/${card}/${id}.jpg`);
  const [url,init]=asked.pop();assert(url.endsWith(`?kind=${kind}&id=${id}&view=text`));
  assert.equal(init.headers,undefined);assert.equal(init.cf.cacheTtlByStatus['300-599'],-1);
  assert(!/Open in StayGrubby|supabase|<script/.test(html));
 }
}));
test('names are escaped, "Recipe" is not doubled and a missing photo uses the brand card',()=>withPreview(()=>Response.json({title:'Mom\'s "Best" <b>Duck</b> & Rice Recipe',photo:false}),async()=>{
 const html=await page('/r/'+id);
 assert.equal(title(html),'Mom&#39;s &#34;Best&#34; &#60;b&#62;Duck&#60;/b&#62; &#38; Rice Recipe');assert.equal(image(html),brandCard);assert(!html.includes('<b>'));
}));
test('not public, failed, malformed and unreachable previews are all the same branded page',async()=>{
 const seen=new Set();
 for(const answer of [()=>new Response(null,{status:404}),()=>new Response(null,{status:503}),()=>Response.json({title:''}),()=>new Response('<html>'),()=>{throw Error('offline')}])
  await withPreview(answer,async()=>{const html=await page('/p/'+id);assert.equal(title(html),'Shared on #stayGRUBBY');assert.equal(image(html),brandCard);seen.add(html)});
 assert.equal(seen.size,1);
});
test('Kitchen links preview the username already in the link without looking anyone up',()=>withPreview(()=>{throw Error('no lookup')},async asked=>{
 const html=await page('/@friendly_cook');assert.equal(title(html),'@friendly_cook on #stayGRUBBY');assert.equal(image(html),brandCard);assert.equal(asked.length,0);
}));
test('photo cards are proxied only for exact IDs and fall back to the brand card',async()=>{
 const env={ASSETS:{fetch:async r=>new Response(new URL(r.url).pathname)}},get=(path,method='GET')=>worker.fetch(new Request('https://staygrubby.com'+path,{method}),env);
 await withPreview(()=>new Response('jpeg',{headers:{'content-type':'image/jpeg','set-cookie':'a=b'}}),async asked=>{
  const r=await get(`/preview/p/${id}.jpg`);assert.equal(r.status,200);assert.equal(await r.text(),'jpeg');
  assert.equal(r.headers.get('content-type'),'image/jpeg');assert.equal(r.headers.get('cache-control'),'public, max-age=300');assert.equal(r.headers.get('set-cookie'),null);
  assert(asked[0][0].endsWith(`?kind=post&id=${id}&view=image`));
  assert.equal(await (await get(`/preview/p/${id}.jpg`,'HEAD')).text(),'');
  asked.length=0;for(const bad of ['/preview/x/'+id+'.jpg','/preview/p/bad.jpg','/preview/p/'+id+'.jpg/more','/preview/'])assert.equal((await get(bad)).status,404);
  assert.equal(asked.length,0);
 });
 for(const answer of [()=>new Response(null,{status:404}),()=>new Response('x',{headers:{'content-type':'text/html'}}),()=>{throw Error('offline')}])
  await withPreview(answer,async()=>assert.equal(await (await get(`/preview/r/${id}.jpg`)).text(),'/assets/brand/link-preview.png'));
});
