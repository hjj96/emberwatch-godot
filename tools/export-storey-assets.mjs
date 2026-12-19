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
const {makeVerticalFortPiece}=await web('art.js');
globalThis.FileReader=class { async readAsArrayBuffer(blob){this.result=await blob.arrayBuffer();this.onloadend?.();} };
const scene=new T.Scene();
for(const kind of ['frame','wall','deck','stairs']){
 const model=makeVerticalFortPiece(kind,true);
 model.name='Storey_'+kind;
 model.position.set(0,0,0);
 scene.add(model);
}
const raw=await new GLTFExporter().parseAsync(scene,{binary:true});
await writeFile(join('assets','storey-v430.glb'),Buffer.from(raw));
