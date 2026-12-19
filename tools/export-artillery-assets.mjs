import {writeFile} from 'node:fs/promises';
import {resolve,join} from 'node:path';
import {pathToFileURL} from 'node:url';
import {execFileSync} from 'node:child_process';
import assert from 'node:assert/strict';
const [source,exporter]=process.argv.slice(2);
const commit=execFileSync('git',['-C',source,'rev-parse','HEAD'],{encoding:'utf8'}).trim();
assert.equal(commit,'f04c7397ad672ab78eedf20a8d7538f2a762e21e');
const web=p=>import(pathToFileURL(resolve(source,'dist',p)));
const T=await web('vendor/three.module.js');
const {GLTFExporter}=await import(pathToFileURL(resolve(exporter)));
const {makeBuilding,poseRigBranch}=await web('art.js');
const {RIG_PATHS,ballistaCycle,heavyCycle,stoneBranch,emberBranch}=await web('artillery-upgrade.js');
const {siegePrice}=await web('siege-purse.js');
globalThis.FileReader=class { async readAsArrayBuffer(blob){this.result=await blob.arrayBuffer();this.onloadend?.();} };
const scene=new T.Scene();
for(const kind of ['turret','catapult','cannon']){
 const model=makeBuilding(kind,false,true);
 model.name='Artillery_'+kind;
 if(kind==='turret')model.userData.head.name='Ballista traverse head';
 if(kind==='catapult')model.userData.lobArm.name='Catapult release arm';
 if(kind==='cannon')model.userData.head.name='Cannon traverse bell';
 for(const path of ['power','control']){
  poseRigBranch(model,kind,path);
  model.userData.branchGeometry.name='Upgrade_'+path;
 }
 for(const path of ['power','control'])model.userData.branchParts[path].visible=true;
 model.position.set(0,0,0);
 scene.add(model);
}
const raw=await new GLTFExporter().parseAsync(scene,{binary:true});
await writeFile(join('assets','artillery-v430.glb'),Buffer.from(raw));

const camp={armySiege:true,wave:4};
const names={turret:['Железный клык','Дозор'],catapult:['Камнелом','Болотная праща'],cannon:['Огненная корона','Грозовой колокол']};
const descriptions={turret:['60 урона по земле','Сбивает летучих мышей, стреляет дальше и чаще'],catapult:['Больше урон и радиус','Слизь замедляет врагов на 3,45 с'],cannon:['62 урона, шире взрыв','Чаще залпы, удар сковывает врагов']};
const balance={};
for (const kind of ['turret','catapult','cannon']){
 balance[kind]={};
 for(const [i,path] of ['base','power','control'].entries()){
  const info=RIG_PATHS[kind][path];
  const rig={type:kind,branch:path==='base'?null:path};
  balance[kind][path]={...kind==='turret'?ballistaCycle(rig):
   {...heavyCycle(rig),...(kind==='catapult'?stoneBranch(rig.branch):emberBranch(rig.branch))},
   ...(info?{name:names[kind][i-1],description:descriptions[kind][i-1],camp:info.camp,
    cost:info.cost,late:siegePrice(camp,kind,info.cost,true).coins}:{}),
  };
 }
}
await writeFile(join('data','artillery-v430.json'),JSON.stringify({commit,balance},null,2)+'\n');
