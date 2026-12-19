import {writeFile,readFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {execFileSync} from 'node:child_process';
import assert from 'node:assert/strict';
const [source]=process.argv.slice(2);
const commit=execFileSync('git',['-C',source,'rev-parse','HEAD'],{encoding:'utf8'}).trim();
assert.equal(commit,'f04c7397ad672ab78eedf20a8d7538f2a762e21e');
const {TRIALS,createTrial}=await import(pathToFileURL(resolve(source,'dist','creator-trial.js')));
const maps={};
for(const id of ['compact','frontier']){
 const world=JSON.parse(await readFile('data/'+id+'-live.json','utf8'));
 const north=world.meta.portals.findIndex(p=>p.id==='north');
 const south=world.meta.portals.findIndex(p=>p.id==='south');
 assert(north>=0&&south>=0);
 maps[id]=Object.fromEntries(Object.keys(TRIALS).map(key=>{
  const trial=createTrial(key,{routes:[north,south]});
  return [key,{cap:trial.queue.length,routes:trial.routes,queue:trial.queue.map((foe,i)=>({
   ...foe,startAt:Math.round((.35+.92*i+(foe.warning?2.7:0))*1000)/1000}))}];
 }));
}
await writeFile('data/creator-trials.json',JSON.stringify({commit,maps},null,2)+'\n');
