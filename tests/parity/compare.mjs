import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const [refPath,actualPath]=process.argv.slice(2);
assert(refPath&&actualPath,'Usage: node compare.mjs web-v430.json godot-observed.json');
const read=p=>JSON.parse(readFileSync(p,'utf8'));
const ref=read(refPath),actual=read(actualPath);
assert.equal(actual.schema,ref.schema,'fixture schema');
assert.equal(actual.commit,ref.commit,'baseline commit');
const subset=(actual,expected,path)=>{
 if(Array.isArray(expected)){
  assert(Array.isArray(actual),path);
  assert.equal(actual.length,expected.length,path+' length');
  expected.forEach((v,i)=>subset(actual[i],v,path+'['+i+']'));
 }else if(expected!==null&&typeof expected==='object'){
  assert(actual!==null&&typeof actual==='object',path);
  for(const [k,v] of Object.entries(expected))subset(actual[k],v,path+'.'+k);
 }else assert.equal(actual,expected,path);
};
const project=({map,startSeed,harvest,opener,collapse})=>({
 map,startSeed,
 harvest:harvest.map(({hitHp,before,after,event})=>({hitHp,before,after,event})),
 opener:opener.map(({input,craft,piece,x,z,...out})=>({...out,...(piece?{piece:{type:piece.type,hp:piece.hp}}:{})})),
 collapse:{broken:collapse.broken,breakOrder:collapse.breakOrder,surviving:[...collapse.surviving].sort(),landingFloor:collapse.landingFloor},
});
assert.deepEqual(actual.cases.map(c=>c.map).sort(),ref.cases.map(c=>c.map).sort(),'required maps');
for(const c of ref.cases){
 subset(project(actual.cases.find(a=>a.map===c.map)),project(c),c.map);
 console.log('PASS '+c.map+': harvesting, spend, overlap, opening shot, dependency collapse');
}
