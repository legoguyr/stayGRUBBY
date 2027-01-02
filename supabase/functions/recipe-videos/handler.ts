// YouTube for the Add a Video window: search, and the check YouTube requires before embedding a video
// (is it marked Made for Kids, and may it be embedded). Native-app endpoint: authenticated, bounded, no
// logging of searches or video IDs. TikTok and Instagram need no key and never come through here.
export const MAX_QUERY=100, MAX_RESULTS=10;
export type Video={id:string;title:string;creator:string;seconds:number|null;playable:boolean};
export type Reservation={state:"cached"|"search"|"limit";results?:Video[]};
export type Dependencies={
 authenticate:(token:string)=>Promise<string|null>;
 begin:(user:string,query:string)=>Promise<Reservation>;
 finish:(user:string,query:string,results:Video[])=>Promise<void>;
 fetch:typeof fetch;
 key?:string;
 log?:(event:Record<string,unknown>)=>void;
 timeoutMilliseconds?:number;
};
export async function boundedText(response:Request|Response,maximum:number):Promise<string>{
 const reader=response.body?.getReader();if(!reader)return "";
 const chunks:Uint8Array[]=[];let length=0;
 try{for(;;){const {done,value}=await reader.read();if(done)break;length+=value.byteLength;if(length>maximum){await reader.cancel();throw new Error("size");}chunks.push(value);}}
 finally{reader.releaseLock();}
 const bytes=new Uint8Array(length);let offset=0;for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.length;}
 return new TextDecoder("utf-8",{fatal:true}).decode(bytes);
}
const videoID=/^[A-Za-z0-9_-]{11}$/;
const clean=(value:unknown)=>typeof value==="string"?value.replace(/[\u0000-\u001F\u007F]/g," ").trim().slice(0,120):"";
/// "PT1H2M3S" → seconds; live or missing durations are null.
export function seconds(value:unknown):number|null{
 const m=typeof value==="string"?/^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$/.exec(value):null;
 const total=m?Number(m[1]??0)*3600+Number(m[2]??0)*60+Number(m[3]??0):0;
 return total>0?total:null;
}
class Upstream extends Error{constructor(readonly status:number,readonly code:string){super(code);}}
export function handler(d:Dependencies){
 const headers={"cache-control":"no-store","content-type":"application/json"};
 return async(req:Request):Promise<Response>=>{
  const start=Date.now();let action="none";
  const fail=(status:number,code:string)=>{d.log?.({fn:"recipe-videos",action,result:code,httpStatus:status,durationMS:Date.now()-start});return Response.json({error:code},{status,headers});};
  if(req.method!=="POST")return fail(405,"method");
  const token=/^Bearer (\S+)$/.exec(req.headers.get("authorization")??"")?.[1];
  if(!token)return fail(401,"unauthorized");
  try{
   const user=await d.authenticate(token);if(!user)return fail(401,"unauthorized");
   let body:any;try{body=JSON.parse(await boundedText(req,2_000));}catch{return fail(400,"invalid_request");}
   const query=typeof body?.query==="string"?body.query.replace(/[\u0000-\u001F\u007F\s]+/g," ").trim():"";
   if(body?.action==="search"?!query||query.length>MAX_QUERY:body?.action==="check"?!videoID.test(String(body.id)):true)return fail(400,"invalid_request");
   action=body.action;
   if(!d.key)return fail(503,"not_configured");
   const key=d.key;
   const call=async(path:string,parameters:Record<string,string>)=>{
    const response=await d.fetch(`https://www.googleapis.com/youtube/v3/${path}?${new URLSearchParams(parameters)}`,{headers:{"x-goog-api-key":key},signal:AbortSignal.timeout(d.timeoutMilliseconds??10_000)});
    if(!response.ok){
     let reason="";try{reason=JSON.parse(await boundedText(response,16_000))?.error?.errors?.[0]?.reason??"";}catch{/* ignore */}
     const resting=response.status===429||/quota|rateLimit/i.test(reason);
     throw new Upstream(resting?429:503,resting?"youtube_resting":"youtube_unavailable");
    }
    return JSON.parse(await boundedText(response,256_000));
   };
   // Titles and the kids/embedding status come from the video itself, in the order asked for.
   const details=async(ids:string[]):Promise<Video[]>=>{
    if(!ids.length)return [];
    const items=(await call("videos",{part:"snippet,contentDetails,status",id:ids.join(","),maxResults:String(ids.length)}))?.items;
    if(!Array.isArray(items))throw new Upstream(503,"youtube_unavailable");
    return ids.flatMap(id=>{
     const item=items.find((x:any)=>x?.id===id);if(!item)return [];
     return [{id,title:clean(item.snippet?.title),creator:clean(item.snippet?.channelTitle),seconds:seconds(item.contentDetails?.duration),
      playable:item.status?.embeddable===true&&item.status?.madeForKids===false}];
    });
   };
   let videos:Video[];
   if(action==="check"){videos=await details([body.id]);if(!videos.length)return fail(404,"not_found");}
   else{
    const reservation=await d.begin(user,query);
    if(reservation.state==="limit")return fail(429,"search_limit");
    if(reservation.state==="cached")videos=reservation.results??[];
    else{
     const found=(await call("search",{part:"id",type:"video",videoEmbeddable:"true",safeSearch:"moderate",maxResults:String(MAX_RESULTS),q:query}))?.items;
     if(!Array.isArray(found))return fail(503,"youtube_unavailable");
     videos=await details([...new Set(found.map((x:any)=>x?.id?.videoId).filter((id:unknown):id is string=>typeof id==="string"&&videoID.test(id)))].slice(0,MAX_RESULTS));
     try{await d.finish(user,query,videos);}catch{/* the answer is still good; it just isn't reused */}
    }
   }
   d.log?.({fn:"recipe-videos",action,result:"success",httpStatus:200,count:videos.length,durationMS:Date.now()-start});
   return Response.json({videos},{headers});
  }catch(error){return error instanceof Upstream?fail(error.status,error.code):fail(503,"service_unavailable");}
 };
}
