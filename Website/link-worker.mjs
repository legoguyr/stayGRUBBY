// App-first pointers only. This Worker never fetches private application data.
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
const APPLE_CREDIT='Apple and the Apple logo are trademarks of Apple Inc., registered in the U.S. and other countries. App Store is a service mark of Apple Inc., registered in the U.S. and other countries.';
export function fallback(appURL,unavailable=false,direct=false,configured=distribution.url){
 const {url:acquire,store,appID}=acquisition(configured);
 const heading=unavailable ? 'Link unavailable' : store ? 'Your cooking. Your taste.' : 'We’re in beta.';
 // After launch: Apple's official badge (unmodified, never animated, one per page) plus its trademark credit.
 const cta=acquire ? (store ? `<p><a class="store-badge" href="${acquire}"><img src="/assets/brand/app-store-badge.svg" alt="Download on the App Store" width="120" height="40"></a></p>`
   : `<p><a class="button" href="${acquire}">Join StayGrubby Beta</a></p>`)
  : '<p>Ask the person who invited you for beta access.</p>';
 const banner=appID ? `<meta name="apple-itunes-app" content="app-id=${appID}">` : '';
 const open=appURL ? `<p><a href="${appURL}">Open StayGrubby</a></p><p>After installing, reopen the original link to see what was shared. Sign in and the owner’s sharing settings still apply.</p>` : '';
 // Only validated pointers and the configured Apple acquisition URL enter HTML.
 return `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex,nofollow">${banner}<title>${direct ? (store ? 'Get StayGrubby' : 'Join StayGrubby') : 'Open in StayGrubby'}</title><link rel="stylesheet" href="/assets/site.css"></head><body><header class="site-header"><a class="brand" href="/"><img src="/assets/wordmark.png" alt="#stayGRUBBY" width="1254" height="1254"></a></header><main class="reading"><article class="policy"><h1>${heading}</h1><p class="intro">Rank what you cook, save the recipes worth making again, and share them with your Sous Chefs.</p>${cta}${open}<p><a href="/support">Support</a> · <a href="/privacy">Privacy Policy</a> · <a href="/community-guidelines">Community Guidelines</a></p>${store ? `<p class="legal-credit">${APPLE_CREDIT}</p>` : ''}</article></main></body></html>`;
}
export default {
 async fetch(request,env){
  const url=new URL(request.url);
  if(!['GET','HEAD'].includes(request.method))return new Response(null,{status:405,headers:{...headers,Allow:'GET, HEAD'}});
  if(url.pathname==='/.well-known/apple-app-site-association'||url.pathname==='/apple-app-site-association'){
   return new Response(request.method==='HEAD'?null:JSON.stringify(association),{headers:{...headers,'Content-Type':'application/json','Cache-Control':'public, max-age=3600'}});
  }
  const target=destination(url);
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
