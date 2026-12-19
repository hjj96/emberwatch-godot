import {writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {execFileSync} from 'node:child_process';
import assert from 'node:assert/strict';
const [source]=process.argv.slice(2);
const commit=execFileSync('git',['-C',source,'rev-parse','HEAD'],{encoding:'utf8'}).trim();
assert.equal(commit,'f04c7397ad672ab78eedf20a8d7538f2a762e21e');
const web=p=>import(pathToFileURL(resolve(source,'dist',p)));
const {createWarfront,beginFortAssault}=await web('warfront.js');
const {stepGame}=await web('sim.js');
const {terrainHeight}=await web('world.js');
const maps={};
for(const id of ['compact','frontier']){
 const g=createWarfront({frontier:id==='frontier',assault:true});
 const sourceRows=structuredClone(g.buildings);
 const scenario={fire:g.fire,maxFire:g.maxFire,stock:{...g.stock},coins:g.coins,
  resources:g.resources.map(r=>r.id),
  players:Object.fromEntries(Object.entries(g.players).map(([k,p])=>[k,{x:p.x,z:p.z,items:p.items}])),
  pieces:sourceRows.map(b=>({...b,ground:terrainHeight(b.x,b.z)}))};
 assert.equal(sourceRows.length,82);
 assert(beginFortAssault(g));assert.equal(g.spawnQueue.length,96);
 const cap=g.siegeActiveCap;
 const roster=structuredClone(g.spawnQueue);
 let position=0;
 const queue=[];
 for(let i=0;i<20000&&position<roster.length;i++){
  stepGame(g,.01);
  if(g.spawnIndex===position)continue;
  assert.equal(g.spawnIndex,position+1);
  const foe=g.enemies.findLast(e=>e.endless),r=roster[position];
  assert(foe&&foe.type===r.type);
  queue.push({type:r.type,portal:r.portal,rank:r.rank??position,march:!!r.siegeMarch,
   startAt:Math.round(foe.emergedAt*1000)/1000,shard:!!r.shard,mage:!!r.warfrontMage,
   thrower:!!r.warfrontBoulder,palette:foe.palette??null,hp:foe.hp,
   x:foe.x,z:foe.z});
  position++;
  // Capture portal clock and formation independently of local player damage and the cap.
  g.enemies=g.enemies.filter(e=>!e.endless);
 }
 assert.equal(queue.length,96);
 maps[id]={...scenario,opening:{queue,cap},portalIds:g.portals.map(p=>p.id)};
 console.log(id,queue[0].startAt,queue.at(-1).startAt,cap);
}
await writeFile('data/fort-test.json',JSON.stringify({commit,maps},null,2)+'\n');
