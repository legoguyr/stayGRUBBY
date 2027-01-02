import {handler} from './handler.ts';
import {INSTRUCTIONS} from './contract.ts';
import {candidateList,ideas} from './components.ts';
function assert(v:unknown,message='Assertion failed'):asserts v{if(!v)throw Error(message);}
const recipe={title:'Steak',description:'Good.',components:[{title:null,ingredients:['1 steak'],steps:['Sear.']}]};
const list=[{title:'Seared Steak',mine:true,uses:1,ingredients:'steak, salt'},{title:'Chimichurri',mine:false,uses:6,ingredients:'parsley'}];
async function send(body:any,answer:any=recipe){const sent:any[]=[],logs:any[]=[];
 const run=handler({key:'synthetic-test-only',authenticate:async()=>({user:'fixture',session:'fixture'}),reserve:async()=>true,log:x=>logs.push(x),fetch:(async(_:any,init:any)=>{sent.push(JSON.parse(init.body));return Response.json({candidates:[{finishReason:'STOP',content:{parts:[{text:JSON.stringify(answer)}]}}]});}) as any});
 const r=await run(new Request('https://example.invalid',{method:'POST',headers:{authorization:'Bearer synthetic','content-type':'application/json'},body:JSON.stringify({cloudConsent:true,contractVersion:4,...body})}));
 return {status:r.status,value:await r.json(),sent,logs};}
const prompt=(r:any)=>r.sent[0].systemInstruction.parts[0].text as string;
Deno.test('no mode keeps the accepted prompt exactly',async()=>{const r=await send({text:'steak'});assert(r.status===200&&prompt(r).startsWith(INSTRUCTIONS+'\nCanonical cuisines: ')&&!prompt(r).includes('EXCEPTION'));});
Deno.test('name and combine add one exception and return a normal draft',async()=>{for(const mode of ['name','combine']){const r=await send({text:'steak',mode});assert(r.status===200&&r.value.editorialVersion===4&&prompt(r).includes('EXCEPTION FOR THIS REQUEST'));}});
Deno.test('ideas sends names only and returns checked directions',async()=>{
 const r=await send({text:'steak night',mode:'ideas',candidates:list},{directions:[{title:'Steakhouse',note:'Herby.',parts:[{label:'Steak',options:[{component:0},{component:0},{component:9}]},{label:'Bright',options:[{component:1,name:null},{component:null,name:'Gremolata'}]},{label:'Empty',options:[]}]},{title:'',parts:[]}]});
 assert(r.status===200&&r.value.directions.length===1&&r.value.directions[0].parts.length===2);
 assert(JSON.stringify(r.value.directions[0].parts[0].options)==='[{"component":0,"name":null}]'&&r.value.directions[0].parts[1].options[1].name==='Gremolata');
 assert(!JSON.stringify(r.logs).includes('steak night')&&!JSON.stringify(r.logs).includes('Chimichurri'));
});
Deno.test('unusable ideas are refused, not shown',async()=>{assert((await send({text:'x',mode:'ideas',candidates:[]},{directions:[]})).status===422);assert(ideas({directions:[{title:'A',parts:[{label:'B',options:[{component:3}]}]}]},1)===null);});
Deno.test('bounds',async()=>{
 for(const b of [{text:'x',mode:'other'},{text:'x',mode:'name',contractVersion:3},{text:'x',mode:'name',candidates:[]},{text:'x',mode:'ideas'},{text:'x',mode:'ideas',candidates:[{...list[0],recipeID:'1'}]}])assert((await send(b)).status===400,JSON.stringify(b));
 assert((await send({text:'x'.repeat(501),mode:'ideas',candidates:list})).status===413);assert(candidateList(Array(61).fill(list[0]))===null);
});
