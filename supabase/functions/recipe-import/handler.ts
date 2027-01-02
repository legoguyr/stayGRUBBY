import { construct, cuisines, allergens } from "./creator.ts";
import { NAME_INSTRUCTIONS, COMBINE_INSTRUCTIONS, IDEAS_INSTRUCTIONS, ideasSchema, candidateList, ideas } from "./components.ts";
import { MODEL, FALLBACK_MODEL, INSTRUCTIONS, schema, creatorSchema, geminiSchema, validationReport } from "./contract.ts";
export type Dependencies = {
  authenticate: (token:string)=>Promise<{user:string;session:string}|null>;
  reserve: (user:string,session:string)=>Promise<boolean>;
  fetch: typeof fetch;
  key?: string;
  log?: (event: Record<string,unknown>)=>void;
  timeoutMilliseconds?: number;
  /// Waits before each retry of a transient provider overload (HTTP 500/502/503/504).
  /// Bounded: at most these retries, inside the same request, with one budget reservation.
  /// Retries alternate to FALLBACK_MODEL (attempts 2, 4, …) while it stays usable.
  retryDelays?: number[];
};
const transient=(status:number)=>status===500||status===502||status===503||status===504;
// Only enumerated categories/statuses; never provider message, text, token or key.
function providerReason(status: number, error: unknown): string {
 const message=typeof (error as any)?.error?.message==="string" ? (error as any).error.message : "";
 const reasons=Array.isArray((error as any)?.error?.details)?(error as any).error.details.map((d:any)=>d?.reason):[];
 if(reasons.includes("API_KEY_INVALID"))return "invalid_key";
 if(reasons.includes("SERVICE_DISABLED"))return "api_disabled";
 if(reasons.some((r:unknown)=>typeof r==="string"&&["API_KEY_SERVICE_BLOCKED","API_KEY_HTTP_REFERRER_BLOCKED","API_KEY_IP_ADDRESS_BLOCKED","API_KEY_ANDROID_APP_BLOCKED","API_KEY_IOS_APP_BLOCKED"].includes(r)))return "provider_access";
 if (/API key not valid|API key expired|API_KEY_INVALID/i.test(message)) return "invalid_key";
 if (/has not been used|is disabled|SERVICE_DISABLED/i.test(message)) return "api_disabled";
 if (/not found|not supported for|not available.*model/i.test(message)) return "model_unavailable";
 if (/location.*not supported|region.*not supported/i.test(message)) return "region_unavailable";
 if (/billing|paid tier/i.test(message)) return "billing_required";
 return status===404 ? "model_unavailable" : status===429 ? "quota" : status===401 || status===403 ? "provider_access" : status===400 ? "request_format" : "provider_unavailable";
}
// A 400 alone does not identify its rejected field. Preserve only fixed vocabulary,
// never a free-form message/field/metadata value (which could echo a key or input).
function providerDiagnostic(error:unknown):Record<string,string> {
 const e=(error as any)?.error, result:Record<string,string>={};
 if(["INVALID_ARGUMENT","FAILED_PRECONDITION","UNAUTHENTICATED","PERMISSION_DENIED","NOT_FOUND","RESOURCE_EXHAUSTED","INTERNAL","UNAVAILABLE"].includes(e?.status))result.googleStatus=e.status;
 const details=Array.isArray(e?.details)?e.details:[];
 const allowedReasons=["API_KEY_INVALID","SERVICE_DISABLED","API_KEY_SERVICE_BLOCKED","API_KEY_HTTP_REFERRER_BLOCKED","API_KEY_IP_ADDRESS_BLOCKED","API_KEY_ANDROID_APP_BLOCKED","API_KEY_IOS_APP_BLOCKED","BILLING_DISABLED","CONSUMER_INVALID","RATE_LIMIT_EXCEEDED"];
 const reason=details.find((d:any)=>allowedReasons.includes(d?.reason))?.reason;if(reason)result.googleReason=reason;
 const text=[typeof e?.message==="string"?e.message:"",...details.flatMap((d:any)=>Array.isArray(d?.fieldViolations)?d.fieldViolations.map((v:any)=>typeof v?.field==="string"?v.field:""):[])].join(" ");
 if(/too many states|schema.*(?:too complex|complexity|too large)|(?:complex|large).*schema/i.test(text))result.requestIssue="schema_complexity";
 for(const [field,pattern] of [
  ["response_format",/\bresponse_?format\b/i],["response_json_schema",/\bresponse_?json_?schema\b/i],
  ["response_schema",/\bresponse_?schema\b/i],["temperature",/\btemperature\b/i],
  ["max_output_tokens",/\bmax_?output_?tokens\b/i],["system_instruction",/\bsystem_?instruction\b/i],
 ] as const)if(pattern.test(text)){result.requestField=field;break;}
 return result;
}
/// Cap streaming bodies even when content-length is absent or dishonest.
export async function boundedText(response: Request|Response, maximum:number): Promise<string> {
  const reader=response.body?.getReader();if(!reader)return "";
  const chunks:Uint8Array[]=[];let length=0;
  try { for(;;) { const {done,value}=await reader.read();if(done)break;length+=value.byteLength;if(length>maximum){await reader.cancel();throw new Error("size");}chunks.push(value); } }
  finally {reader.releaseLock();}
  const bytes=new Uint8Array(length);let offset=0;for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.length;}
  return new TextDecoder("utf-8",{fatal:true}).decode(bytes);
}
export function handler(d:Dependencies) {
 return async (req:Request):Promise<Response>=>{
  const requestID=crypto.randomUUID(), start=Date.now();let stage="request";
  // Request-local, opt-in review for the authenticated caller's own generation.
  // Never send this candidate to diagnostics/logging or treat it as an accepted Recipe.
  let diagnosticReview=false, reviewCandidate:unknown;
  const report=(event:Record<string,unknown>)=>d.log?.({requestID,stage,durationMS:Date.now()-start,...event});
  const headers=()=>({"Cache-Control":"no-store","x-recipe-request-id":requestID,"x-recipe-stage":stage,"x-recipe-configured":d.key?"true":"false"});
  const fail=(status:number,code:string,providerStatus?:number,reason?:string,diagnostic:Record<string,unknown>={})=>{
   report({result:code,httpStatus:status,...(providerStatus?{providerStatus}:{}),...(reason?{reason}:{}),...diagnostic});
   const review=diagnosticReview&&status===422&&stage==="validation"&&reviewCandidate!==undefined
    ? {candidate:reviewCandidate,...diagnostic} : undefined;
   return Response.json({code,stage,requestID,...(providerStatus?{providerStatus}:{}),...(reason?{reason}:{}),...(review?{review}:{})},{status,headers:headers()});
  };
  if(req.method!=="POST")return fail(405,"method_not_allowed");
  const token=req.headers.get("authorization")?.match(/^Bearer (\S+)$/i)?.[1];
  if(!token)return fail(401,"authentication_required");
  try {
   stage="authentication";const actor=await d.authenticate(token);if(!actor)return fail(401,"authentication_required");
   if(!req.headers.get("content-type")?.startsWith("application/json"))return fail(400,"invalid_request");
   let body;
   try {body=JSON.parse(await boundedText(req,40_000));}catch{return fail(413,"invalid_or_oversized_input");}
   if(!body || typeof body!=="object" || Array.isArray(body) || Object.keys(body).some(k=>!["text","cloudConsent","contractVersion","diagnosticReview","mode","candidates"].includes(k)) || typeof body.text!=="string" || body.cloudConsent!==true || (body.contractVersion!==undefined&&![2,3,4].includes(body.contractVersion)) || (body.diagnosticReview!==undefined&&typeof body.diagnosticReview!=="boolean") || !body.text.trim())return fail(400,"invalid_request");
   // Added modes (RECIPE_COMPONENTS_PLAN.md §5). Without a mode this is the accepted Paste Recipe path, unchanged.
   const mode:string|undefined=body.mode;
   if(mode!==undefined&&(!["name","combine","ideas"].includes(mode)||body.contractVersion!==4))return fail(400,"invalid_request");
   const candidates=mode==="ideas"?candidateList(body.candidates):undefined;
   if((mode==="ideas")!==(body.candidates!==undefined)||candidates===null)return fail(400,"invalid_request");
   if((mode==="name"||mode==="ideas")&&[...body.text].length>500)return fail(413,"input_too_long");
   diagnosticReview=body.diagnosticReview===true;
   if([...body.text].length>12_000 || new TextEncoder().encode(body.text).length>32_000)return fail(413,"input_too_long");
   const version=body.contractVersion??1, creator=version>=2;
   // Owner confirmed the dedicated project has no billing. No recurring timestamp gate.
   stage="configuration";
   if(!d.key)return fail(503,"not_configured");
   stage="account_budget";if(!await d.reserve(actor.user,actor.session))return fail(429,"formatting_limit");
   const controller=new AbortController();const timer=setTimeout(()=>controller.abort(),d.timeoutMilliseconds??45_000);
   const abort=()=>controller.abort();req.signal.addEventListener("abort",abort,{once:true});
   if(req.signal.aborted)controller.abort();
   try {
    stage="provider";
    const config={temperature:0,maxOutputTokens:8000,responseFormat:{text:{mimeType:"APPLICATION_JSON",schema:mode==="ideas"?ideasSchema:version>=4?geminiSchema:creator?creatorSchema:schema}}};
    const content=mode==="ideas"?{systemInstruction:{parts:[{text:IDEAS_INSTRUCTIONS}]},contents:[{role:"user",parts:[{text:JSON.stringify({request:body.text,components:candidates})}]}]}
     :{systemInstruction:{parts:[{text:INSTRUCTIONS+(mode==="name"?NAME_INSTRUCTIONS:mode==="combine"?COMBINE_INSTRUCTIONS:"")+"\nCanonical cuisines: "+cuisines.join(", ")+". Allergen codes: "+allergens.join(", ")}]},contents:[{role:"user",parts:[{text:body.text}]}]};
    // Gemini Flash-Lite often answers 503 UNAVAILABLE (overloaded) for a minute at a time
    // (logs, December 17-18, 2026). Keep trying inside this one request, bounded: a short
    // backoff, alternating to a second Flash model, never past the deadline, never on quota
    // (429) or client errors from the main model, and never re-spending the account budget.
    const delays=d.retryDelays??[400,1200,2500,4000,6000];const deadline=d.timeoutMilliseconds??45_000;
    let retries=0,fallbackUsable=true,usedFallback=false,primaryFailure:Response|undefined;let upstream!:Response;
    for(let attempt=0;;attempt++){
     const fallback=attempt%2===1&&fallbackUsable;const model=fallback?FALLBACK_MODEL:MODEL;
     const generationConfig=fallback?{...config,thinkingConfig:{thinkingLevel:"low"}}:config;
     const response=await d.fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,{
      method:"POST",signal:controller.signal,headers:{"content-type":"application/json","x-goog-api-key":d.key},body:JSON.stringify({...content,generationConfig}),
     });
     if(response.ok){upstream=response;usedFallback=fallback;break;}
     if(fallback){
      // The second model is a convenience: any non-overload refusal (not on this key's tier,
      // unknown model or setting, quota) just stops using it for this request.
      if(!transient(response.status))fallbackUsable=false;
      await response.body?.cancel();
     } else {
      if(!transient(response.status)){upstream=response;break;}
      await primaryFailure?.body?.cancel();primaryFailure=response;
     }
     const wait=delays[retries];
     if(wait===undefined||Date.now()-start+wait>deadline-15_000){upstream=primaryFailure??response;break;}
     retries++;await new Promise(r=>setTimeout(r,wait));
    }
    if(retries)report({providerRetries:retries,fallbackModel:usedFallback,result:upstream.ok?"retry_recovered":"retry_exhausted"});
    if(!upstream.ok){
     let error:unknown;try{error=JSON.parse(await boundedText(upstream,16_000));}catch{/* Never return/log raw upstream bytes. */}
     const reason=providerReason(upstream.status,error);
     return fail(upstream.status===429?429:503,upstream.status===429?"provider_quota":"provider_unavailable",upstream.status,reason,providerDiagnostic(error));
    }
    stage="provider_response";
    const envelope=JSON.parse(await boundedText(upstream,128_000));
    const candidate=envelope.candidates?.[0];
    if(candidate?.finishReason!=="STOP" || !Array.isArray(candidate.content?.parts))return fail(422,"invalid_recipe",200,"incomplete_output",{finishReason:["MAX_TOKENS","SAFETY","RECITATION","BLOCKLIST","PROHIBITED_CONTENT","SPII","OTHER"].includes(candidate?.finishReason)?candidate.finishReason:"OTHER"});
    const json=candidate.content.parts.filter((p:Record<string,unknown>)=>!p.thought && typeof p.text==="string").map((p:Record<string,unknown>)=>p.text).join("");
    if(new TextEncoder().encode(json).length>96_000)return fail(422,"invalid_recipe");
    stage="validation";let extraction;
    try{extraction=JSON.parse(json);}catch{return fail(422,"invalid_recipe",200,"structured_json");}
    if(mode==="ideas"){
     const result=ideas(extraction,candidates!.length);
     if(!result)return fail(422,"invalid_recipe",200,"object_fields");
     stage="complete";report({mode,directions:result.directions.length,candidates:candidates!.length,result:"success",httpStatus:200,providerStatus:upstream.status});
     return Response.json(result,{headers:headers()});
    }
    if(diagnosticReview)reviewCandidate=structuredClone(extraction);
    const metadataState=(v:any)=>Object.fromEntries(['yield','prepMinutes','cookMinutes','totalMinutes','cuisine'].map(k=>{const p=v?.metadata?.[k];return[k,{present:p?.value!=null,origin:['provided','derived','estimated','unknown'].includes(p?.origin)?p.origin:'absent'}];}));
    const metadataBefore=creator?metadataState(extraction):undefined;
    const initial=validationReport(extraction);
    if(Object.hasOwn(extraction??{},'editorialVersion')||!initial.valid)return fail(422,"invalid_recipe",200,initial.issues[0]?.rule??'object_fields',{validationIssues:initial.issues,structure:initial.structure});
    extraction=construct(extraction);
    if(version<4)delete extraction.description;
    extraction.editorialVersion=version;
    if(new TextEncoder().encode(JSON.stringify(extraction)).length>96_000)return fail(422,"invalid_recipe",200,"output_size");
    stage="complete";report({contractVersion:version,...(mode?{mode}:{}),...(creator?{metadataBefore,metadataAfter:metadataState(extraction),componentCount:extraction.components.length}:{}),result:"success",httpStatus:200,providerStatus:upstream.status});
    // Explicit development tooling can inspect the original successful
    // candidate too: HTTP 200 alone does not establish construction quality.
    const capture=diagnosticReview&&req.headers.get('x-staygrubby-development-review')==='candidate';
    return Response.json(capture?{extraction,review:{candidate:reviewCandidate}}:extraction,{headers:headers()});
   } catch {
    if(controller.signal.aborted)return fail(504,"formatting_timeout");
    return stage==="provider" ? fail(503,"provider_connection") : fail(422,"invalid_recipe");
   }
   finally {clearTimeout(timer);req.signal.removeEventListener("abort",abort);}

  } catch {return fail(503,"service_unavailable");}
 };
}
