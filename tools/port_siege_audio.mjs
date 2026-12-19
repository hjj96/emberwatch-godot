import {readFileSync,writeFileSync,mkdirSync} from "node:fs";
import path from "node:path";
import {pathToFileURL} from "node:url";
const root=path.resolve(process.argv[2]??"");
const {actionSample}=await import(pathToFileURL(path.join(root,"action-audio.js")));
const {artillerySample}=await import(pathToFileURL(path.join(root,"artillery-audio.js")));
const {siegeClearSample}=await import(pathToFileURL(path.join(root,"sound-scene.js")));
const original=readFileSync(path.join(root,"main.js"),"utf8");
const out=new URL("../assets/siege_audio/",import.meta.url);
mkdirSync(out,{recursive:true});
const rate=24000,tau=Math.PI*2;
function oscillatorPreset(key){
 const match=original.match(new RegExp("["+String.raw`\s,{]+`+key+String.raw`:\[([\d.]+),([\d.]+),([\d.]+),'(triangle|sine)',([\d.]+)\]`));
 if(!match) throw new Error("Missing original preset: "+key);
 const [from,to,sec,shape,level]=[+match[1],+match[2],+match[3],match[4],+match[5]];
 const samples=new Float32Array(Math.ceil(sec*rate));
 let phase=0;
 for(let i=0;i<samples.length;i++){
  const t=i/rate;phase+=tau*from*Math.pow(to/from,t/sec)/rate;
  const envelope=t<.014?.001*Math.pow(level/.001,t/.014):level*Math.pow(.001/level,(t-.014)/(sec-.014));
  const tail=Math.min(1,(sec-t)/.012);
  samples[i]=(shape==="triangle"?2/Math.PI*Math.asin(Math.sin(phase)):Math.sin(phase))*envelope*tail/level;
 }
 return {samples,level};
}
function write(name,source){
 if(!source?.samples?.length||!source.samples.every(Number.isFinite))throw Error(name);
 const {samples,level}=source;const size=samples.length*2;
 const bytes=Buffer.alloc(44+size);
 bytes.write("RIFF",0);bytes.writeUInt32LE(36+size,4);bytes.write("WAVEfmt ",8);
 bytes.writeUInt32LE(16,16);bytes.writeUInt16LE(1,20);bytes.writeUInt16LE(1,22);
 bytes.writeUInt32LE(rate,24);bytes.writeUInt32LE(rate*2,28);bytes.writeUInt16LE(2,32);
 bytes.writeUInt16LE(16,34);bytes.write("data",36);bytes.writeUInt32LE(size,40);
 for(let i=0;i<samples.length;i++)bytes.writeInt16LE(Math.round(32767*Math.max(-.52,Math.min(.52,samples[i]*level*4.4))),44+2*i);
 writeFileSync(new URL(name+".wav",out),bytes);
}
const tones=["waveOpen","waveWind","wallBreak","wallRepair","thunderOn","runeSeat","runeArc"];
for(const key of tones)write(key,oscillatorPreset(key));
for(const key of ["axeContact","woodCut","stoneChip","coinCatch"])write(key,actionSample(key,rate));
for(const key of ["torsion","lever","stoneSettle","emberKick","emberScatter","socketLatch"])write(key,artillerySample(key,rate));
for(const key of ["siegeBreath","siegeHeld"])write(key,siegeClearSample(key,rate));
