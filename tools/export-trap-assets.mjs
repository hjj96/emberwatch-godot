import {writeFile} from 'node:fs/promises';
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
const {makeBuilding}=await web('art.js');
const {craftPrice,craftCamp}=await web('sim.js');
const {FLOOR_SPIKES}=await web('floor-spikes.js');
const {GUST_PLATE}=await web('gust-plate.js');
globalThis.FileReader=class { async readAsArrayBuffer(blob){this.result=await blob.arrayBuffer();this.onloadend?.();} };
const scene=new T.Scene(), specs={};
for(const kind of ['spikes','gustplate']){
 const model=makeBuilding(kind,false,true);
 model.name='Trap_'+kind;
 if(kind==='spikes'){
  const {spikes,warn}=model.userData.pressureSpikes;
  spikes.name='TrapTeeth'; warn.name='TrapRails';
  spikes.visible=warn.visible=true;
 }else{
  const {rune,halo,funnel}=model.userData.gustKit;
  rune.name='TrapRune'; halo.name='TrapHalo'; funnel.name='TrapFunnel';
  halo.visible=funnel.visible=true;
 }
 specs[kind]={...kind==='spikes'?FLOOR_SPIKES:GUST_PLATE,camp:craftCamp({},kind),
  cost:craftPrice({quickBuild:true,wave:4,armySiege:true},kind)};
 scene.add(model);
}
await writeFile('assets/traps-v430.glb',Buffer.from(await new GLTFExporter().parseAsync(scene,{binary:true})));
await writeFile('data/traps-v430.json',JSON.stringify({commit,specs},null,2)+'\n');
