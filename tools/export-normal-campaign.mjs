import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';
const repo = resolve(process.argv[2] ?? '../web-v430');
const output = resolve(process.argv[3] ?? 'data/normal-campaign.json');
const commit = execFileSync('git',['-C',repo,'rev-parse','HEAD'],{encoding:'utf8'}).trim();
assert.equal(commit,'f04c7397ad672ab78eedf20a8d7538f2a762e21e');
const modules = async key => import(pathToFileURL(join(repo,'dist',key+'.js')));
const {createGame,act,waveBrief,stepGame,recipeCost} = await modules('sim');
const {enableCompanion} = await modules('companion');
const {boneStats,BONE_CAST} = await modules('bone-night');
const {WARFRONT_HEX} = await modules('warfront-mage');
const {campaignProfile} = await modules('campaign');
const {DRUM_LEAD,siegeSupplies} = await modules('endless-siege');
const base = JSON.parse(await readFile('data/normal-opening.json','utf8'));
const prep = (frontier,wave)=>{
 const g=enableCompanion(createGame(0,null,{frontier,ruins:true,cleanYard:true,firstNightGuide:true,campaignNights:true,quickBuild:true,castleOpening:true,foeFamilies:true,endless:true,armySiege:true,baseGarrison:true,throwableStones:true,firstSiege:true,verticalWorkshop:true}));
 g.wave=wave;
 return g;
};
function draft(frontier,wave,validate=false){
 const g=prep(frontier,wave);
 assert(act(g,'host',{type:'ready'}));
 assert.equal(g.phase,'wave');
 const brief=waveBrief(g), flank=campaignProfile(g,brief);
 let last=0.35, pulseAt=null;
 const queue=g.spawnQueue.map((entry,i)=>{
   if(entry.pulseRank===1&&pulseAt!=null)last=Math.max(last,pulseAt+DRUM_LEAD);
   if(entry.warning)last+=2.7;
   const startAt=+last.toFixed(5);
   if(i+1===brief.pulse?.warn)pulseAt=last;
   last+=(entry.marchGap??brief.gap)+(wave===1&&i===7?1.35:0)+(flank?.firstPack===i+1?flank.breath:0);
   const bone=entry.cast===BONE_CAST;
   return {type:entry.type,portal:entry.portal,startAt,
     ...(entry.rank!=null?{rank:entry.rank}:{}),
     ...(entry.siegeMarch&&!entry.openingPress?{march:true}:{}),
     ...(bone?{bone:true}:{}),
     ...(entry.normalAshcaller?{mage:true}:{}),
     ...(entry.shard?{shard:true}:{})};
 });
 if(validate){
   const observed=[];
   for(let i=0;i<8000&&observed.length<queue.length;i++){
     const seen=g.spawnIndex;
     stepGame(g,.01);
     if(g.spawnIndex!==seen){
       assert.equal(g.spawnIndex,seen+1);
       const e=g.enemies.findLast(row=>Math.abs(row.emergedAt-g.time)<.001);
       assert(e);
       observed.push({time:g.time-g.waveLaunchedAt,type:e.type});
     }
   }
   assert.equal(observed.length,queue.length);
   for(let i=0;i<queue.length;i++){
     assert.equal(queue[i].type,observed[i].type);
     assert(Math.abs(queue[i].startAt-observed[i].time)<=.011,
      'wave '+wave+' spawn '+i+' time '+observed[i].time+' versus '+queue[i].startAt);
   }
 }
 return {routes:brief.routes,cap:g.siegeActiveCap??99,
   ...(flank?{flank:{index:flank.index,warnAfter:flank.warnAfter}}:{}),
   queue};
}
const result={schema:2,commit,stats:{...base.stats,bone:boneStats},mage:{hp:WARFRONT_HEX.hp,reach:WARFRONT_HEX.reach,wind:WARFRONT_HEX.wind,rest:WARFRONT_HEX.rest,damage:WARFRONT_HEX.damage},cycle:{start:17,length:24},maps:{}};
for(const frontier of [false,true]){
 const name=frontier?'frontier':'compact', g=prep(frontier,1);
 const scripts=Array.from({length:40},(_,i)=>draft(frontier,i+1,i<3));
 for(let n=17;n<=40;n++)assert.deepEqual(scripts[n-1],draft(frontier,n+24),name+' stable mature cycle at '+n);
 assert.equal(g.fire,base.maps[name].fire);
 result.maps[name]={fire:g.fire,maxFire:g.maxFire,waves:scripts,bolts:recipeCost(g,'bolts'),supplies:Array.from({length:24},(_,i)=>siegeSupplies(i+1))};
}
await writeFile(output,JSON.stringify(result)+'\n');
