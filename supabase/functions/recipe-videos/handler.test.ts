import { handler, seconds, type Dependencies, type Reservation, type Video } from "./handler.ts";
function assert(ok:unknown,message="Assertion failed"):asserts ok{if(!ok)throw new Error(message);}
const a="aaaaaaaaaaa",b="bbbbbbbbbbb",c="ccccccccccc";
const item=(id:string,status={embeddable:true,madeForKids:false})=>({id,snippet:{title:`Title ${id[0]}`,channelTitle:"Sample"},contentDetails:{duration:"PT4M35S"},status});
function fixture(change:Partial<Dependencies>={},reservation:Reservation={state:"search"},items=[item(b,{embeddable:true,madeForKids:true}),item(a)]){
 const urls:string[]=[];let saved:Video[]|undefined;
 const deps:Dependencies={authenticate:async()=>"u",begin:async()=>reservation,finish:async(_u,_q,v)=>{saved=v;},key:"synthetic-test-only",
  fetch:(async(u:string)=>{urls.push(u);return Response.json({items:u.includes("/search?")?[{id:{videoId:a}},{id:{videoId:b}},{id:{videoId:c}},{id:{videoId:"bad"}}]:items});}) as typeof fetch,...change};
 return {run:handler(deps),urls,saved:()=>saved};
}
const request=(body:unknown,auth=true)=>new Request("https://example.invalid/recipe-videos",{method:"POST",headers:auth?{authorization:"Bearer t"}:{},body:JSON.stringify(body)});
Deno.test("requires a signed-in user and a valid request",async()=>{
 const f=fixture();assert((await f.run(request({action:"search",query:"norma"},false))).status===401);
 for(const body of [{},{action:"search"},{action:"search",query:" "},{action:"search",query:"x".repeat(101)},{action:"check",id:"nope"},{action:"delete",query:"x"}])assert((await f.run(request(body))).status===400,JSON.stringify(body));
 assert(!f.urls.length);assert((await fixture({authenticate:async()=>null}).run(request({action:"search",query:"x"}))).status===401);
 const g=fixture({key:undefined});assert((await g.run(request({action:"search",query:"x"}))).status===503&&!g.urls.length);
});
Deno.test("search keeps YouTube's order, drops missing videos and marks kids videos unplayable",async()=>{
 const f=fixture(),r=await f.run(request({action:"search",query:" pasta\n norma "}));const {videos}=await r.json();
 assert(r.status===200&&videos.length===2&&videos[0].id===a&&videos[0].playable&&videos[0].seconds===275&&videos[1].id===b&&!videos[1].playable);
 assert(f.urls.length===2&&f.urls[0].includes("q=pasta+norma")&&!f.urls.some(u=>u.includes("synthetic"))&&f.saved()?.length===2);
});
Deno.test("a reused search and a used-up account never call YouTube",async()=>{
 const f=fixture({},{state:"cached",results:[]});assert((await f.run(request({action:"search",query:"x"}))).status===200&&!f.urls.length);
 const g=fixture({},{state:"limit"}),r=await g.run(request({action:"search",query:"x"}));assert(r.status===429&&(await r.json()).error==="search_limit"&&!g.urls.length);
});
Deno.test("check reports kids, blocked and missing videos",async()=>{
 assert((await(await fixture().run(request({action:"check",id:a}))).json()).videos[0].playable);
 assert(!(await(await fixture().run(request({action:"check",id:b}))).json()).videos[0].playable);
 assert(!(await(await fixture({},undefined,[item(a,{embeddable:false,madeForKids:false})]).run(request({action:"check",id:a}))).json()).videos[0].playable);
 assert((await fixture().run(request({action:"check",id:c}))).status===404);
});
Deno.test("the used-up daily quota and failures never echo YouTube's text",async()=>{
 const quota=fixture({fetch:(async()=>Response.json({error:{errors:[{reason:"quotaExceeded"}],message:"secret"}},{status:403})) as typeof fetch});
 const r=await quota.run(request({action:"search",query:"x"})),text=await r.text();assert(r.status===429&&text.includes("youtube_resting")&&!text.includes("secret"));
 const down=fixture({fetch:(async()=>new Response("secret",{status:500})) as typeof fetch});assert((await down.run(request({action:"check",id:a}))).status===503);
});
Deno.test("durations",()=>{assert(seconds("PT1H2M3S")===3723&&seconds("PT59S")===59&&seconds("P0D")===null&&seconds(undefined)===null);});
