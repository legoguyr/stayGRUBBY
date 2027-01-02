import {randomUUID} from 'node:crypto';
import {fixture} from './social-harness.mjs';

// Where a Recipe came from: kept for its owner, kept through older apps, and a family name never leaves its owner.
const {db,users,actor,rpc,check,rejects,finish}=await fixture();
const text=v=>JSON.stringify(v);
try {
 await actor(0);
 const id=randomUUID(), base={title:'Norma',ingredients:['eggplant'],steps:['Fry.']};
 const book={kind:'cookbook',name:' Sunday in Sicily ',author:'Sample Author',page:'112',changed:true};
 let recipe=await rpc('recipes','save',{recipeID:id,recipe:{...base,sourceDetails:{}},visibility:'private'});
 check(!recipe.content.sourceDetails||text(recipe.content.sourceDetails)==='{}','A first save without a source is fine');
 const save=async(content,visibility='private')=>recipe=await rpc('recipes','save',{recipeID:id,expectedRevision:recipe.revision,recipe:content,visibility});
 await save({...base,source:'Cookbook · Sunday in Sicily',sourceDetails:book});
 check(text(recipe.content.sourceDetails)===text({...book,name:'Sunday in Sicily'})||recipe.content.sourceDetails.name==='Sunday in Sicily'&&recipe.content.sourceDetails.page==='112'&&recipe.content.sourceDetails.changed===true,'Book, author, page and the change are kept');
 await save({...base,title:'Norma again',source:'Cookbook · Sunday in Sicily'});
 check(recipe.content.sourceDetails.page==='112','An older app that leaves the source alone keeps the details');
 await save({...base,source:'Cookbook · Zahav'});
 check(!('sourceDetails' in recipe.content),'An older app that changes the source drops the old details');
 check((await rpc('recipes','library_index',{})).entries.find(e=>e.recipeID===id).sourceDetails.name==='Zahav','A cookbook from an older app still counts as a book');
 await save({...base,source:'Cookbook · Zahav',sourceDetails:{kind:'cookbook',name:'Zahav'}});
 const mine=(await rpc('recipes','library_index',{})).entries.find(e=>e.recipeID===id);
 check(mine.sourceDetails.name==='Zahav'&&mine.source==='Cookbook · Zahav','Your library rows name the book');
 await save({...base,sourceDetails:{}});
 check(!('sourceDetails' in recipe.content)&&!('source' in recipe.content),'Choosing no source removes it');
 await save({...base,sourceDetails:{kind:'restaurant',name:'Trattoria',page:'9',author:'x',url:'https://evil.example',person:{username:'x'}}});
 check(text(Object.keys(recipe.content.sourceDetails).sort())==='["kind","name"]','Only what the kind uses is stored');
 for(const bad of ['x',[],{kind:'blog'},{name:'x'},{kind:'cookbook',name:'x'.repeat(201)},{kind:'cookbook',page:5},{kind:'cookbook',page:'1'.repeat(21)},{kind:'sousChef',personID:'me'},{kind:'other',changed:'yes'}])
  await rejects(()=>rpc('recipes','save',{recipeID:id,expectedRevision:recipe.revision,recipe:{...base,sourceDetails:bad},visibility:'private'}),'22023');

 // People: 1 reads 0's shared Recipe; 2 is the Sous Chef it came from.
 await db.exec('reset role');
 for(const [n,name] of [[0,'owner'],[1,'reader'],[2,'chef']])await db.query("update staygrubby.profiles set username=$2,display_name=$2,social_state='active',share_audience='public' where account_id=$1",[users[n].id,name+'_sample']);
 await actor(0);
 await save({...base,source:'Friend / Family · Grandma Rose',sourceDetails:{kind:'family',name:'Grandma Rose'}},'friends');
 check(recipe.content.sourceDetails.name==='Grandma Rose'&&recipe.content.source.includes('Rose'),'You see who it came from');
 await actor(1);
 const seen=await rpc('recipes','get',{recipeID:id});
 check(!text(seen).includes('Rose')&&seen.content.sourceDetails.kind==='family'&&seen.content.source==='Friend / Family','Nobody else sees the name');
 const copy=await rpc('recipes','fork',{recipeID:id,targetID:randomUUID(),confirmed:true});
 check(copy.isOwner&&!text(copy).includes('Rose'),'A copy does not carry it');
 const claim=await rpc('recipes','begin',{recipeID:id,originID:randomUUID()});
 check(claim.recipeSnapshot.title==='Norma'&&!text(claim).includes('Rose'),'A cook started from it does not carry it');
 const found=await rpc('social_feed','discover_recipes',{});
 check(text(found).includes(id)&&!text(found).includes('Rose'),'Discover lists it without the name');
 check(!text(await rpc('recipes','library_index',{})).includes('Rose'),'Library rows and search text do not carry it');
 await db.exec('reset role');
 const stored=(await db.query("select snapshot from staygrubby.recipe_cooks where account_id=$1",[users[1].id])).rows;
 check(!text(stored).includes('Rose'),'Nor does anything stored for them');

 await actor(0);
 await save({...base,source:'Sous Chef',sourceDetails:{kind:'sousChef',personID:users[2].id}},'friends');
 check(recipe.content.sourceDetails.person.username==='chef_sample','You see the Sous Chef');
 await save(recipe.content,'friends');
 await db.exec('reset role');
 check(!text((await db.query('select content from staygrubby.recipes where id=$1',[id])).rows).includes('chef_sample'),'Only the account is stored, never the name');
 await actor(1);
 check((await rpc('recipes','get',{recipeID:id})).content.sourceDetails.person.username==='chef_sample','Someone who may see them sees the name');
 const forked=await rpc('recipes','fork',{recipeID:id,targetID:randomUUID(),confirmed:true});
 await db.exec('reset role');
 check(!text((await db.query('select content from staygrubby.recipes where id=$1',[forked.id])).rows).includes('chef_sample'),'A copy stores no name either');
 await db.query("insert into staygrubby.social_blocks(blocker_id,blocked_id) values($1,$2)",[users[2].id,users[1].id]);
 await actor(1);
 const blocked=(await rpc('recipes','get',{recipeID:id})).content;
 check(!text(blocked).includes('chef_sample')&&!('personID' in blocked.sourceDetails),'Someone they blocked sees no name or account');
 await db.exec('reset role');
 // Components: the library still marks them, and another cook's read of one version follows the same rule.
 await actor(0);
 const sauce=randomUUID();
 const made=await rpc('recipes','save',{recipeID:sauce,visibility:'friends',recipe:{title:'Sauce',ingredients:['tomato'],steps:['Stir'],kind:'component',source:'Friend / Family · Rose',sourceDetails:{kind:'family',name:'Rose'}}});
 const row=(await rpc('recipes','library_index',{})).entries.find(e=>e.recipeID===sauce);
 check(row.kind==='component'&&row.sourceDetails.name==='Rose','Your Component keeps its mark and its source');
 await actor(1);
 const version=await rpc('recipes','component_version',{recipeID:sauce,expectedRevision:made.revision});
 check(version.content.title==='Sauce'&&!text(version).includes('Rose'),'A Component version hides the family name from others');
 await rejects(()=>db.query("select staygrubby.recipe_content_for($1,$1,'{}'::jsonb)",[users[1].id]));
} finally { await finish(); }
