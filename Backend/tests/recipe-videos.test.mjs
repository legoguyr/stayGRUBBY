import {randomUUID} from 'node:crypto';
import {fixture} from './social-harness.mjs';

// Cooking videos on Recipes: one video each from three services, kept as IDs only, never lost to an older app.
const {db,users,actor,rpc,check,rejects,finish}=await fixture();
try {
 await actor(0);
 const id=randomUUID(), base={title:'Norma',ingredients:['eggplant'],steps:['Fry.']};
 let recipe=await rpc('recipes','save',{recipeID:id,recipe:base,visibility:'private'});
 const save=async content=>recipe=await rpc('recipes','save',{recipeID:id,expectedRevision:recipe.revision,recipe:content,visibility:'private'});
 check(!('videos' in recipe.content),'A Recipe without videos is unchanged');
 const yt={service:'youtube',id:'dQw4w9WgXcQ',title:' Frying eggplant ',creator:'Sample',tall:false}, tt={service:'tiktok',id:'6718335390845095173',creator:'@sample'}, ig={service:'instagram',id:'DhqgQC-OoLS'};
 await save({...base,videos:[yt,tt,ig]});
 check(recipe.content.videos.length===3&&recipe.content.videos[0].title==='Frying eggplant'&&recipe.content.videos[2].id===ig.id,'An existing Recipe takes one video from each service, in order');
 check(JSON.stringify(recipe.content.videos).length<400,'Videos cost a few hundred bytes, never a file');
 await save({...base,title:'Norma again'});
 check(recipe.content.title==='Norma again'&&recipe.content.videos.length===3,'An older app that knows nothing of videos keeps them');
 await save({...base,videos:[tt]});
 check(recipe.content.videos.length===1,'Removing some videos works');
 await save({...base,videos:[]});
 check(!('videos' in recipe.content),'Removing the last video leaves no list');
 const bad=[[{service:'vimeo',id:'12345'}],[{service:'youtube',id:'https://evil.example'}],[{service:'youtube',id:'short'}],[{service:'tiktok',id:'abc12345'}],[{service:'instagram',id:'a/../b123'}],
  [{service:'instagram',id:5}],[{...yt,title:'x'.repeat(121)}],[{...yt,tall:'yes'}],[yt,yt],[yt,tt,ig,{...yt,id:'aaaaaaaaaaa'}],{},['x']];
 for(const videos of bad)await rejects(()=>rpc('recipes','save',{recipeID:id,expectedRevision:recipe.revision,recipe:{...base,videos},visibility:'private'}),'22023');
 await save({...base,videos:[{...ig,url:'https://evil.example',note:'x'}]});
 check(JSON.stringify(Object.keys(recipe.content.videos[0]).sort())==='["id","service"]','Unknown fields, including links, are dropped');
 await rejects(()=>rpc('recipes','save',{recipeID:id,expectedRevision:recipe.revision,recipe:{...base,videos:[{...yt,title:'go kill yourself'}]},visibility:'friends'}),'PT422');

 await rejects(()=>db.query('select * from staygrubby.video_searches'));
 await rejects(()=>db.query("select api.video_search($1,'begin','norma')",[users[0].user]));
 await db.exec('reset role'); await db.exec('set role service_role');
 const search=async(user,action,query,results=null)=>(await db.query('select api.video_search($1,$2,$3,$4) v',[users[user].user,action,query,results&&JSON.stringify(results)])).rows[0].v;
 check((await search(0,'begin','  Pasta   NORMA ')).state==='search','A new search may go to YouTube');
 await search(0,'finish','pasta norma',[{id:yt.id}]);
 const cached=await search(0,'begin','Pasta norma');
 check(cached.state==='cached'&&cached.results[0].id===yt.id,'The same search within a day is reused');
 for(let n=0;n<14;n++)check((await search(0,'begin','dish '+n)).state==='search','Search '+n);
 check((await search(0,'begin','one more')).state==='limit','One account cannot use up the day for everyone');
 check((await search(0,'begin','pasta norma')).state==='cached','Reused answers never count');
 await rejects(()=>search(0,'begin','   '),'22023');
 await db.exec('reset role');
 await db.query("update staygrubby.video_searches set created_at=now()-interval '25 hours'");
 await db.exec('set role service_role');
 check((await search(0,'begin','one more')).state==='search','Yesterday’s searches are cleared');
 await db.exec('reset role');
 check((await db.query('select count(*)::int n from staygrubby.video_searches')).rows[0].n===1,'Old rows do not accumulate');
} finally { await finish(); }
