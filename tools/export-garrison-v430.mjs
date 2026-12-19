import {readFile,writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {execFileSync} from 'node:child_process';
import assert from 'node:assert/strict';
const [source,exporter]=process.argv.slice(2);
const commit=execFileSync('git',['-C',source,'rev-parse','HEAD'],{encoding:'utf8'}).trim();
assert.equal(commit,'f04c7397ad672ab78eedf20a8d7538f2a762e21e');
const web=p=>import(pathToFileURL(resolve(source,'dist',p)));
const T=await web('vendor/three.module.js');
const {GLTFExporter}=await import(pathToFileURL(resolve(exporter)));
const {loadVikingCast}=await web('viking-cast.js');
const {CAMP_GUARDS,WARFRONT_GUARDS,createWarfrontGuards}=await web('warfront-guard.js');
const {poseWarfrontGuardArt}=await web('warfront-guard-art.js');
globalThis.FileReader=class { async readAsArrayBuffer(blob){this.result=await blob.arrayBuffer();this.onloadend?.();} };
const a=await readFile(resolve(source,'dist/assets/stoneborn-cast.glb'));
const cast=await loadVikingCast(a);
const scene=new T.Scene();
const result={commit};
for(const [mode,defs] of [['normal',CAMP_GUARDS],['fort',WARFRONT_GUARDS]]){
 const camp=mode==='normal', models=new Map();
 const state={phase:'prep',warfront:!camp,[camp?'campGuards':'warfrontGuards']:createWarfrontGuards(camp)};
 poseWarfrontGuardArt(scene,models,state,cast,{x:0,z:0},{dt:0,time:0,gameTime:0,reduced:false,lite:false,attract:false});
 assert.equal(models.size,3);
 result[mode]=defs;
 for(const def of defs){
   const rig=models.get(def.id).rig;
   rig.name='Watch_'+def.id;
   rig.position.set(0,0,0);
   rig.rotation.set(0,0,0);
 }
}
await writeFile('assets/garrison-v430.glb',Buffer.from(await new GLTFExporter().parseAsync(scene,{binary:true})));
await writeFile('data/garrison-v430.json',JSON.stringify(result,null,2)+'\n');
