// App-first pointers. The only application data this Worker reads is the link preview (a public item's name and
// photo card) from the link-preview Edge Function; the database decides what is public. It holds no key.
import association from './association.json' with {type:'json'};
import distribution from './distribution.json' with {type:'json'};

// Website/distribution.json is the single launch switch: a TestFlight invite gives beta wording, the App Store
// listing gives download wording and a Smart App Banner. Same URL patterns as build.py.
export function acquisition(value=distribution.url){
 const beta=/^https:\/\/testflight\.apple\.com\/join\/[A-Za-z0-9]+$/.test(value ?? '');
 const store=/^https:\/\/apps\.apple\.com\/[A-Za-z]{2}\/app\/[A-Za-z0-9-]+\/id([0-9]+)$/.exec(value ?? '');
 return {url:beta||store ? value : null, store:Boolean(store), appID:store ? store[1] : null};
}
export function referral(url) {
 const tokens = url.searchParams.getAll('ref');
 return tokens.length === 1 && /^[A-Za-z0-9_-]{16,64}$/.test(tokens[0]) ? tokens[0] : null;
}
const headers={
 'Content-Security-Policy':"default-src 'none'; img-src 'self'; style-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'; object-src 'none'",
 'X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer',
 'Permissions-Policy':'camera=(), microphone=(), geolocation=(), payment=(), usb=()',
 'Strict-Transport-Security':'max-age=31536000'
};
const fallbackHeaders={...headers,'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store, no-transform','X-Robots-Tag':'noindex, nofollow'};
export function destination(url){
 // Other query parameters (fbclid, utm_*, igshid from Facebook, Instagram, Messages, etc.) are ignored and
 // never forwarded: the destination is built only from the validated path and an optional valid ?ref.
 const token=referral(url);
 const suffix=token ? '?ref='+token : '';
 let path;try{path=decodeURIComponent(url.pathname)}catch{return null}
 const uuid='[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}';
 if(/^\/@[a-z0-9]+(?:_[a-z0-9]+)*$/.test(path)&&path.length>=5&&path.length<=26)return 'staygrubby://open'+path+suffix;
 if(new RegExp('^/(?:p/'+uuid+'(?:/recipe)?|r/'+uuid+')$').test(path))return 'staygrubby://open'+path.toLowerCase()+suffix;
 return null;
}
const PREVIEWS='https://ayjflxstqmnuoiphbyek.supabase.co/functions/v1/link-preview';
const KINDS={p:'post',r:'recipe',c:'post_recipe'};
const BRAND_CARD='/assets/brand/link-preview.png';
// Only successful answers are cached (five minutes), so an item shared right after posting previews correctly.
const previewRequest=(kind,id,view,ms)=>fetch(`${PREVIEWS}?kind=${kind}&id=${id}&view=${view}`,
 {signal:AbortSignal.timeout(ms),cf:{cacheEverything:true,cacheTtlByStatus:{'200-299':300,'300-599':-1}}});
export function previewTarget(path){
 const item=/^\/(p|r)\/([0-9a-f-]{36})(\/recipe)?$/.exec(path);
 return item ? {code:item[3] ? 'c' : item[1],id:item[2]} : null;
}
// Title and picture for Messages, Instagram, Facebook and similar apps. Anything not public, missing or slow gets
// the same branded preview, so a preview never says whether a hidden item exists.
async function linkPreview(target){
 const brand={title:'Shared on #stayGRUBBY',image:BRAND_CARD};
 const path=new URL(target).pathname;
 if(path.startsWith('/@'))return {...brand,title:path.slice(1)+' on #stayGRUBBY'};
 const item=previewTarget(path);
 try{
  const response=await previewRequest(KINDS[item.code],item.id,'text',4000);
  if(!response.ok){await response.body?.cancel();return brand}
  const {title,photo}=await response.json();
  if(typeof title!=='string'||!title.trim())return brand;
  const name=item.code==='p'||/\brecipe$/i.test(title.trim()) ? title.trim() : title.trim()+' Recipe';
  return {title:name,image:photo===true ? `/preview/${item.code}/${item.id}.jpg` : BRAND_CARD};
 }catch{return brand}
}
async function previewImage(request,url,env){
 const brand=()=>env.ASSETS.fetch(new Request(new URL(BRAND_CARD,url),{method:request.method}));
 const item=/^\/preview\/([prc])\/([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})\.jpg$/.exec(url.pathname);
 if(!item)return new Response(null,{status:404,headers});
 try{
  const response=await previewRequest(KINDS[item[1]],item[2],'image',9000);
  if(!response.ok||response.headers.get('content-type')!=='image/jpeg'){await response.body?.cancel();return brand()}
  if(request.method==='HEAD')await response.body?.cancel();
  return new Response(request.method==='HEAD'?null:response.body,{headers:{...headers,'Content-Type':'image/jpeg','Cache-Control':'public, max-age=300','X-Robots-Tag':'noindex, nofollow'}});
 }catch{return brand()}
}
const escape=text=>text.replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');
function previewTags({title,image}){
 const name=escape(title),src='https://staygrubby.com'+image;
 return `<title>${name}</title><meta property="og:type" content="website"><meta property="og:site_name" content="#stayGRUBBY"><meta property="og:title" content="${name}"><meta property="og:description" content="Open it in StayGrubby."><meta property="og:image" content="${src}"><meta property="og:image:width" content="1200"><meta property="og:image:height" content="630"><meta property="og:image:alt" content="${name}"><meta name="twitter:card" content="summary_large_image">`;
}
const APPLE_CREDIT='Apple and the Apple logo are trademarks of Apple Inc., registered in the U.S. and other countries. App Store is a service mark of Apple Inc., registered in the U.S. and other countries.';
export function fallback(appURL,unavailable=false,direct=false,configured=distribution.url,preview=null){
 const {url:acquire,store,appID}=acquisition(configured);
 const heading=unavailable ? 'Link unavailable' : store ? 'Your cooking. Your taste.' : 'We’re in beta.';
 // After launch: Apple's official badge (unmodified, never animated, one per page) plus its trademark credit.
 const cta=acquire ? (store ? `<p><a class="store-badge" href="${acquire}"><img src="/assets/brand/app-store-badge.svg" alt="Download on the App Store" width="120" height="40"></a></p>`
   : `<p><a class="button" href="${acquire}">Join StayGrubby Beta</a></p>`)
  : '<p>Ask the person who invited you for beta access.</p>';
 const banner=appID ? `<meta name="apple-itunes-app" content="app-id=${appID}">` : '';
 const open=appURL ? `<p><a href="${appURL}">Open StayGrubby</a></p><p>After installing, reopen the original link to see what was shared. Sign in and the owner’s sharing settings still apply.</p>` : '';
 // Only validated pointers, the configured Apple URL and the escaped preview enter HTML.
 const head=preview ? previewTags(preview) : `<title>${direct ? (store ? 'Get StayGrubby' : 'Join StayGrubby') : 'Open in StayGrubby'}</title>`;
 return `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex,nofollow">${banner}${head}<link rel="stylesheet" href="/assets/site.css"></head><body><header class="site-header"><a class="brand" href="/"><img src="/assets/wordmark.png" alt="#stayGRUBBY" width="1254" height="1254"></a></header><main class="reading"><article class="policy"><h1>${heading}</h1><p class="intro">Rank what you cook, save the recipes worth making again, and share them with your Sous Chefs.</p>${cta}${open}<p><a href="/support">Support</a> · <a href="/privacy">Privacy Policy</a> · <a href="/community-guidelines">Community Guidelines</a></p>${store ? `<p class="legal-credit">${APPLE_CREDIT}</p>` : ''}</article></main></body></html>`;
}
export default {
 async fetch(request,env){
  const url=new URL(request.url);
  if(!['GET','HEAD'].includes(request.method))return new Response(null,{status:405,headers:{...headers,Allow:'GET, HEAD'}});
  if(url.pathname==='/.well-known/apple-app-site-association'||url.pathname==='/apple-app-site-association'){
   return new Response(request.method==='HEAD'?null:JSON.stringify(association),{headers:{...headers,'Content-Type':'application/json','Cache-Control':'public, max-age=3600'}});
  }
  if(url.pathname.startsWith('/preview/'))return previewImage(request,url,env);
  const target=destination(url);
  if(target&&request.method==='GET')return new Response(fallback(target,false,false,distribution.url,await linkPreview(target)),{headers:fallbackHeaders});
  if(target||url.pathname==='/kitchen'||url.pathname==='/beta')return new Response(request.method==='HEAD'?null:fallback(target,false,url.pathname==='/beta'),{headers:fallbackHeaders});
  if(/^\/(?:@|%40|p\/|r\/)/i.test(url.pathname))return new Response(request.method==='HEAD'?null:fallback(null,true),{status:404,headers:fallbackHeaders});
  // Canonical HTML pages are requested by their real file, with html_handling=none.
  // This avoids the old rewrite-to-.html / redirect-to-extensionless loop.
  if(['/','/privacy','/support','/community-guidelines'].includes(url.pathname)){
   const asset=new URL(url);asset.pathname=url.pathname==='/'?'/index.html':url.pathname+'.html';
   return env.ASSETS.fetch(new Request(asset,request));
  }
  return env.ASSETS.fetch(request);
 }
};
