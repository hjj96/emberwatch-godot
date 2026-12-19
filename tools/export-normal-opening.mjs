import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { execFileSync } from 'node:child_process';
const repo = resolve(process.argv[2] ?? '../web-v430');
const output = resolve(process.argv[3] ?? 'data/normal-opening.json');
const commit = execFileSync('git', ['-C', repo, 'rev-parse', 'HEAD'], {encoding:'utf8'}).trim();
assert.equal(commit, 'f04c7397ad672ab78eedf20a8d7538f2a762e21e');
const uid = name => pathToFileURL(join(repo, 'dist', name+'.js'));
const {createGame, act, stepGame, waveBrief} = await import(uid('sim'));
const {enableCompanion} = await import(uid('companion'));
const src = await readFile(join(repo, 'dist/sim.js'), 'utf8');
const range = src.match(/const ENEMIES = (\{[\s\S]*?\n\});\nconst ROUTE_PATTERNS/);
assert(range);
const stats = Function('"use strict"; return ('+range[1]+')')();
const result = {schema:1, commit, stats, maps:{}};
for (const frontier of [false,true]) {
 const g = enableCompanion(createGame(0,null,{frontier,ruins:true,cleanYard:true,firstNightGuide:true,campaignNights:true,quickBuild:true,castleOpening:true,foeFamilies:true,endless:true,armySiege:true,baseGarrison:true,throwableStones:true,firstSiege:true,verticalWorkshop:true}));
 assert(act(g,'host',{type:'ready'}));
 assert.equal(g.phase,'wave');
 assert(g.spawnQueue.length>0);
 let delay = 0.35;
 const brief = waveBrief(g);
 const queue = g.spawnQueue.map((entry,i)=>{
   const startAt = +delay.toFixed(5);
   delay += (entry.marchGap??brief.gap)+(i===7?1.35:0);
   return {...entry,startAt};
 });
 const startFire = g.fire, maxFire = g.maxFire;
 const observed = [];
 for(let i=0; i<2000 && observed.length<queue.length; i++) {
   const seen = g.spawnIndex;
   stepGame(g,0.01);
   if(g.spawnIndex!==seen){
     assert.equal(g.spawnIndex,seen+1);
     observed.push(g.time-g.waveLaunchedAt);
   }
 }
 assert.equal(observed.length,queue.length);
 for(let i=0;i<queue.length;i++) assert(Math.abs(queue[i].startAt-observed[i])<=0.011,
   'spawn time mismatch at '+i+': '+observed[i]+' against '+queue[i].startAt);
 result.maps[frontier?'frontier':'compact'] = {fire:startFire, maxFire, routes:brief.routes, queue};
}
await writeFile(output,JSON.stringify(result,null,2)+'\n');
