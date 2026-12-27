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
const {makeBuilding,makeRollingRock}=await web('art.js');
const {craftPrice,craftCamp}=await web('sim.js');
const {ROLLING_STONE,ROLLING_FITS,NORMAL_BOULDER_LIMIT}=await web('rolling-stone.js');
globalThis.FileReader=class { async readAsArrayBuffer(blob){this.result=await blob.arrayBuffer();this.onloadend?.();} };
const scene=new T.Scene();
const model=makeBuilding('rollstone'); model.name='RollModel';
model.userData.rollingKit.rock.name='RollLoaded';
model.userData.rollingKit.pivot.name='RollLever'; scene.add(model);
for(const branch of ['base','power','control']){
 const rock=makeRollingRock(branch); rock.name='RollAmmo_'+branch; scene.add(rock);
}
const normal={armySiege:true,endless:true,quickBuild:true,wave:1};
const warfront={warfront:true,quickBuild:true,wave:1};
const {coins, ...late}=craftPrice({...normal,wave:4},'rollstone');
const data={commit,base:ROLLING_STONE,branches:ROLLING_FITS,normal:{cap:NORMAL_BOULDER_LIMIT,camp:craftCamp(normal,'rollstone'),
 initial:craftPrice(normal,'rollstone'),late},
 warfront:{camp:craftCamp(warfront,'rollstone'),cost:craftPrice(warfront,'rollstone')}};
await writeFile('assets/boulder-v430.glb',Buffer.from(await new GLTFExporter().parseAsync(scene,{binary:true})));
await writeFile('data/boulder-v430.json',JSON.stringify(data,null,2)+'\n');
