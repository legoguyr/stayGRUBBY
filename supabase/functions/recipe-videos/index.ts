import { handler, boundedText } from "./handler.ts";
// The YouTube key is free and has no billing attached (supabase/README.md). Logs only actions, statuses and counts.
const url=Deno.env.get("SUPABASE_URL")??"";
const anon=Deno.env.get("SUPABASE_ANON_KEY")??"";
const admin=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")??"";
const videoSearch=async(body:Record<string,unknown>)=>{
 const response=await fetch(`${url}/rest/v1/rpc/video_search`,{method:"POST",headers:{apikey:admin,Authorization:`Bearer ${admin}`,"content-type":"application/json","content-profile":"api"},body:JSON.stringify(body),signal:AbortSignal.timeout(8000)});
 if(!response.ok)throw new Error("search_unavailable");
 return JSON.parse(await boundedText(response,64_000));
};
Deno.serve(handler({
 key:Deno.env.get("STAYGRUBBY_YOUTUBE_API_KEY"),
 log:event=>console.info(JSON.stringify(event)),
 fetch,
 authenticate:async token=>{
  const response=await fetch(`${url}/auth/v1/user`,{headers:{apikey:anon,Authorization:`Bearer ${token}`},signal:AbortSignal.timeout(8000)});
  if(!response.ok)return null;
  const user=JSON.parse(await boundedText(response,32_000));
  return user.id&&!user.is_anonymous?user.id:null;
 },
 begin:(user,query)=>videoSearch({p_user:user,p_action:"begin",p_query:query}),
 finish:async(user,query,results)=>{await videoSearch({p_user:user,p_action:"finish",p_query:query,p_results:results});},
}));
