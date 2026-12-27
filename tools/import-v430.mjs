import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {resolve,join} from 'node:path';
import {pathToFileURL} from 'node:url';
import assert from 'node:assert/strict';
const [src, exporter, out=process.cwd()]=process.argv.slice(2);
const uri=p=>pathToFileURL(resolve(src,'dist',p)).href;
const T=await import(uri('vendor/three.module.js'));
const {GLTFExporter}=await import(pathToFileURL(resolve(exporter)).href);
const get=async f=>readFile(new URL(uri(f)));
const {loadVikingCast}=await import(uri('viking-cast.js'));
const {loadSkeletonCast}=await import(uri('skeleton-cast.js'));
await loadSkeletonCast(await Promise.all(['forest-skeleton-face.glb','forest-skeleton-face-lite.glb'].map(async n=>{const b=await get('assets/'+n);return b.buffer.slice(b.byteOffset,b.byteOffset+b.byteLength);})));
const {loadOrcLooks}=await import(uri('orc-looks.js'));
const {createWarfront,beginFortAssault}=await import(uri('warfront.js'));
const {stepGame,RECIPES,createGame}=await import(uri('sim.js'));
const {terrainHeight,worldLimit}=await import(uri('world.js'));
const {fortAssaultResult}=await import(uri('fort-assault-result.js'));
globalThis.window={devicePixelRatio:1};
globalThis.matchMedia=()=>({matches:false});
globalThis.FileReader=class {
  async readAsArrayBuffer(b){this.result=await b.arrayBuffer();this.onloadend?.();}
};
const viking=await loadVikingCast(await get('assets/stoneborn-cast.glb'));
const orcs=await loadOrcLooks(await get('assets/orc-look-kit.glb'));
globalThis.__stockViking=Promise.resolve(viking);
globalThis.__stockOrcs=Promise.resolve(orcs);
globalThis.__stockRocks=await (await import(uri('stoneborn-rocks.js'))).loadStonebornRocks(await get('assets/stoneborn-rocks.glb'));
let renderCamera;
globalThis.__renderSpy={domElement:{setAttribute(){}},shadowMap:{},setPixelRatio(){},setSize(){},render(s,c){s.updateMatrixWorld(true);renderCamera=c;}};
const raw=String(await get('view.js')).replace(/from '\.\/(.*?)'/g,(_,p)=>"from '"+uri(p)+"'")
 .replace("new THREE.WebGLRenderer({ antialias: !handheld, powerPreference: 'high-performance' })","globalThis.__renderSpy")
 .replace("preloadStonebornRocks().then","Promise.resolve(globalThis.__stockRocks).then")
 .replace("loadVikingCast().then","globalThis.__stockViking.then")
 .replace("loadOrcLooks().then","globalThis.__stockOrcs.then")
 .replace('get lite(){return lite;}','nativeExport:()=>({scene,buildings,heroes,enemies,portals,resources,frontierTerrain}),get lite(){return lite;}');
const {createView}=await import('data:text/javascript;base64,'+Buffer.from(raw).toString('base64'));
await mkdir(join(out,'assets'),{recursive:true});await mkdir(join(out,'data'),{recursive:true});
const mats=new Map(), unsupported=new Set();
let instanceSets=[];
const batchKeys=new WeakMap();
function mat(m){
 if(!m)return m;if(mats.has(m))return mats.get(m);
 let clone=m;
 if(m.isShaderMaterial){
  unsupported.add('custom shader');
  clone=new T.MeshStandardMaterial({color:0xffffff,roughness:.88,vertexColors:m.vertexColors,side:m.side});
 } else {
  clone=m.clone();
  for(const k of Object.keys(clone))if(clone[k]?.isTexture){unsupported.add(k);clone[k]=null;}
 }
 mats.set(m,clone);return clone;
}
function clean(o,key=null, local=false){
 if(!o.visible)return null;
 if(!o.isMesh&&!o.isGroup&&!o.isObject3D)return null;
 if(o.isLight||o.isCamera||o.isLine||o.isPoints||o.isSprite)return null;
 if(o.isSkinnedMesh)unsupported.add('live rig converted to reference pose');
 const mesh=o.isMesh&&o.geometry?.attributes.position;
 let t;
 if(o.isInstancedMesh&&mesh){
  if(!o.count)return null;
  t=new T.Mesh(o.geometry,Array.isArray(o.material)?o.material.map(mat):mat(o.material));
  key='NativeBatch_'+instanceSets.length;
  batchKeys.set(o,key);
  instanceSets.push({key,matrices:Array.from(o.instanceMatrix.array.subarray(0,o.count*16),v=>+v.toFixed(5)),colors:o.instanceColor?Array.from(o.instanceColor.array.subarray(0,o.count*3),v=>+v.toFixed(5)):null});
 }else if(mesh){
  let geometry=o.geometry;
  if(o.isSkinnedMesh){
   o.skeleton.update();geometry=geometry.clone();const a=geometry.attributes.position,v=new T.Vector3();
   for(let i=0;i<a.count;i++){o.applyBoneTransform(i,v.fromBufferAttribute(a,i));a.setXYZ(i,v.x,v.y,v.z);}
   geometry.deleteAttribute('skinIndex');geometry.deleteAttribute('skinWeight');geometry.computeBoundingBox();geometry.computeBoundingSphere();
  }
  t=new T.Mesh(geometry,Array.isArray(o.material)?o.material.map(mat):mat(o.material));
 }
 else t=new T.Group();
 t.name=key??o.name;
 if(!local){t.position.copy(o.position);t.quaternion.copy(o.quaternion);t.scale.copy(o.scale);}
 for(const c of o.children){const p=clean(c);if(p)t.add(p);}
 return t;
}
async function glb(name,root){
 let meshes=0;root.traverse(o=>{if(o.isMesh)meshes++;});assert(meshes>0,name);
 const bytes=await new GLTFExporter().parseAsync(root,{binary:true,onlyVisible:true});
 await writeFile(join(out,'assets',name+'.glb'),Buffer.from(bytes));
 return [meshes,bytes.byteLength];
}
const quant=v=>Math.round((v??0)*1000)/1000;
const pos=o=>[quant(o.x),quant(o.y),quant(o.z)];
const angles=o=>[quant(o.rotation.x),quant(o.rotation.y),quant(o.rotation.z)];
const originals=[],castKeys=new Set(),castRoot=new T.Scene();
castRoot.name='Production enemy models';
const castKey=e=>[e.cast??'',e.type,e.family??'',e.warfrontMage?'mage':e.warfrontBoulder?'thrower':'',e.palette??''].join('_').replace(/[^a-zA-Z0-9_]/g,'_');

if(process.env.EMBER_BUILD==='1'){
 const {RUIN_FORT}=await import(uri('ruin-fort.js'));
 const {RIDGE_TOWER}=await import(uri('ridge-tower.js'));
 const {VILLAGE_GALLERY,VILLAGE_SOLIDS}=await import(uri('viking-village.js'));
 const {trailAnchors}=await import(uri('trail-anchors.js'));
 const {wallHeight}=await import(uri('fort-wall.js'));
 const {onBoardwalk}=await import(uri('reedwater.js'));
 const {makeBuilding}=await import(uri('art.js'));
 const {craftPrice,recipeCost}=await import(uri('sim.js'));
 const models=new T.Scene();models.name="Build library v430";
 for(const type of ['wall','turret']){
  const n=clean(makeBuilding(type,false,true,type==='wall'),'Kit_'+type);
  if(n)models.add(n);
 }
 await glb('live-kits',models);
 const maps={};
 for(const frontier of [false,true]){
  const game=createGame(0,null,{frontier,ruins:true,cleanYard:true,firstNightGuide:true,campaignNights:true,quickBuild:true,castleOpening:true,foeFamilies:true,endless:true,armySiege:true,baseGarrison:true,throwableStones:true,firstSiege:true,verticalWorkshop:true});
  const boardwalk=[];
  for(let z=-worldLimit(game);z<=worldLimit(game);z++)for(let x=-worldLimit(game);x<=worldLimit(game);x++)if(frontier&&onBoardwalk(x,z))boardwalk.push([x,z]);
  maps[frontier?'frontier':'compact']={finds:game.finds.map(({x,z})=>[x,z]),boardwalk,prices:Object.fromEntries(['wall','turret'].map(type=>[type,craftPrice(game,type)])),reinforce:recipeCost(game,'wall')};
 }
 const v={maps,wallHeight:wallHeight({type:'wall',tallWall:true}),ruin:RUIN_FORT,tower:RIDGE_TOWER,village:VILLAGE_SOLIDS,gallery:VILLAGE_GALLERY,landmarks:trailAnchors};
 await writeFile(join(out,'data','live-build.json'),JSON.stringify(v));
 process.exit(0);
}
if(process.env.EMBER_LIVE==='1'){
 const {worldSolids}=await import(uri('world-solids.js'));
 const {creekWet}=await import(uri('reedwater.js'));
 const {enableCompanion}=await import(uri('companion.js'));
 const {makeBuilding}=await import(uri('art.js'));
 const opts={ruins:true,firstNightGuide:true,campaignNights:true,cleanYard:true,firstSiege:true,baseGarrison:true,throwableStones:true,castleOpening:true,quickBuild:true,foeFamilies:true,endless:true,armySiege:true,verticalWorkshop:true};
 for(const frontier of [false,true]){
  const name=frontier?'frontier':'compact';instanceSets=[];
  globalThis.location={search:'?map='+name};
  const g=createGame(0,null,{...opts,frontier});enableCompanion(g);
  const view=createView({clientWidth:1440,clientHeight:810,append(){}},{graphicsLite:true,autumn:true,sculptedTrees:true,carvedTrees:true,livingHearth:true,livingRifts:true,livingFort:true,landscape:true,readableRaid:true,fullMeadow:true,orcLooks:true});
  await new Promise(resolve=>setImmediate(resolve));
  for(let j=0;j<4;j++)view.frame(g,'host',{yaw:0,pitch:-.22},false,.04,j*.04,null);
  await new Promise(resolve=>setImmediate(resolve));
  view.frame(g,'host',{yaw:0,pitch:-.22},false,.04,.16,null);
  const {scene,heroes,resources,frontierTerrain}=view.nativeExport();
  const byResource=new Map([...resources].map(([id,node])=>[node,'Gather_'+id]));
  const actorNodes=new Set(Object.values(heroes));
  const root=new T.Scene();root.name='Emberwatch live '+name;
  for(const child of scene.children){
   if(actorNodes.has(child))continue;
   const n=clean(child,byResource.get(child));if(n)root.add(n);
  }
  const slots={};
  for(const [id,slot] of frontierTerrain?.userData.harvestForest??[]){
   slots[id]={parts:slot.parts.map(p=>[batchKeys.get(p.batch),p.index]).filter(x=>x[0]),
    stump:slot.stump&&batchKeys.has(slot.stump.batch)?[batchKeys.get(slot.stump.batch),slot.stump.index,slot.stump.matrix.toArray()]:null};
  }
  const resourcePoints=new Map(g.resources.map(r=>[r.x+':'+r.z,r.id]));
  const solids=worldSolids(g).map(s=>{
   const id=(s.a.x===s.b.x&&s.a.z===s.b.z)?resourcePoints.get(s.a.x+':'+s.a.z):null;
   return [s.a.x,s.a.z,s.b.x,s.b.z,s.radius,Number.isFinite(s.clearance)?s.clearance:100,id??null,s.tag];
  });
  const limit=worldLimit(g), ground=[], wet=[];
  for(let z=-limit;z<=limit;z++)for(let x=-limit;x<=limit;x++){
   ground.push(quant(terrainHeight(x,z)));
   wet.push(frontier?quant(creekWet(x,z)):0);
  }
  const models=new T.Scene();models.name='Build library';
  for(const item of ['wall','turret']){
   const node=clean(makeBuilding(item),'Kit_'+item);if(node)models.add(node);
  }
  if(!frontier)await glb('live-kits',models);
  const actor=new T.Scene();actor.name='Live Stoneborn';
  for(const [id,node] of Object.entries(heroes)){const n=clean(node,'Hero_'+id);if(n)actor.add(n);}
  await glb(name+'-live-heroes',actor);
  const mesh=await glb(name+'-live',root);
  for(const player of Object.values(g.players))delete player.items.fence;
  const meta={name,limit,stock:g.stock,players:g.players,portals:g.portals,camp:g.camp,chest:g.chest,workbench:g.workbench};
  await writeFile(join(out,'data',name+'-live.json'),JSON.stringify({meta,resources:g.resources,solids,slots,instanceSets,ground,wet}));
  console.log('Live export',name,mesh,'resources',resources.size,'forest slots',Object.keys(slots).length);
 }
 process.exit(0);
}
for(const frontier of [false,true]){
 const name=frontier?'frontier':'compact';instanceSets=[];
 globalThis.location={search:'?map='+name};
 const g=createWarfront({frontier,assault:true});
 const view=createView({clientWidth:1440,clientHeight:810,append(){}},{graphicsLite:true,autumn:true,sculptedTrees:true,carvedTrees:true,livingHearth:true,livingRifts:true,livingFort:true,landscape:true,readableRaid:true,fullMeadow:true,orcLooks:true});
 await new Promise(resolve=>setImmediate(resolve));
 for(let j=0;j<4;j++) view.frame(g,'host',{yaw:0,pitch:-.22},false,.04,j*.04,null);
 await new Promise(resolve=>setImmediate(resolve));
 view.frame(g,'host',{yaw:0,pitch:-.22},false,.04,.16,null);
 const {scene,heroes,buildings,portals}=view.nativeExport();
 assert.equal(g.buildings.length,82);
 assert.equal(buildings.size,g.buildings.length);
 const dynamic=new Map([...buildings.entries()].map(([id,node])=>[node,'Build_'+id]));
 const actors=new Set(Object.values(heroes));
 const root=new T.Scene();root.name='Emberwatch '+name;
 for(const child of scene.children){
  if(dynamic.has(child)||actors.has(child))continue;
  const n=clean(child);if(n)root.add(n);
 }
 const castle=new T.Scene();castle.name='Warfront preset';
 for(const [node,id] of dynamic){const n=clean(node,id);if(n)castle.add(n);}
 const actor=new T.Scene();actor.name='Stoneborn heroes';
 for(const [id,node] of Object.entries(heroes)){const n=clean(node,'Hero_'+id);if(n)actor.add(n);}
 const meta={name,limit:worldLimit(g),camera:{pos:pos(renderCamera.position),quat:renderCamera.quaternion.toArray(),fov:renderCamera.fov},heroes:Object.values(g.players).map(p=>[p.id,p.x,p.z,p.yaw]),total:96,buildings:g.buildings.map(b=>({id:b.id,type:b.type,x:b.x,z:b.z,yaw:b.yaw,hp:b.hp,maxHp:b.maxHp,branch:b.branch??null,story:b.story??null,kind:b.fortKind??null})),portals:g.portals.map(p=>({id:p.id,x:p.x,z:p.z})),exports:{scene:await glb(name+'-scene',root),fort:await glb(name+'-fort',castle),hero:await glb(name+'-heroes',actor)}};
 const grid=[];for(let z=-20;z<=24;z++)for(let x=-15;x<=15;x++)grid.push(quant(terrainHeight(x,z)));
 meta.groundProbe={width:31,depth:45,origin:[-15,-20],heights:grid};
 assert(beginFortAssault(g));assert.equal(g.spawnQueue.length,96);
 const frames=[];
 for(let i=0;i<2700&&g.phase==='wave';i++){
  stepGame(g,.04);
  if(i%4===0||g.phase!=='wave'){
   const newTypes=g.enemies.filter(e=>e.endless&&!castKeys.has(castKey(e)));
   if(newTypes.length){
    view.frame(g,'host',{yaw:0,pitch:-.22},false,.04,g.time,null);
    for(const e of newTypes){
     const key=castKey(e);if(castKeys.has(key))continue;
     const o=view.nativeExport().enemies.get(e.id);if(!o?.visible)continue;
     const health=o.userData.health?.bar;const was=health?.visible;if(health)health.visible=false;
     const cleaned=clean(o,'Foe_'+key,true);if(health)health.visible=was;
     if(!cleaned)continue;
     castRoot.add(cleaned);castKeys.add(key);
    }
   }
   frames.push({t:quant(g.time),fire:quant(g.fire),spawn:g.spawnIndex,
    lost:meta.buildings.filter(b=>!g.buildings.some(a=>a.id===b.id&&a.hp>0)).map(b=>b.id),
    foes:g.enemies.filter(e=>e.endless).map(e=>[e.id,e.type,e.palette??'',quant(e.x),quant(terrainHeight(e.x,e.z)+(e.y??0)),quant(e.z),quant(e.yaw),quant(e.hp),castKey(e)])});
  }
 }
 assert.equal(g.spawnIndex,96);assert.equal(g.phase,'lose');
 const result=fortAssaultResult(g);assert(result);
 const record={meta,frames,result,instanceSets,baseline:'f04c7397ad672ab78eedf20a8d7538f2a762e21e',notes:'Authoritative unattended v430 replay, not native combat. Custom materials and VFX are not fully exported.',stripped:[...unsupported]};
 await writeFile(join(out,'data',name+'.json'),JSON.stringify(record));
 originals.push({map:name,frames:frames.length,...meta.exports,result:result.stats,stripped:[...unsupported]});
}
await glb('enemy-cast',castRoot);
console.log('Enemy models:',castKeys.size);
await writeFile(join(out,'data','recipes.json'),JSON.stringify(RECIPES,null,2));
console.log(JSON.stringify(originals,null,2));
