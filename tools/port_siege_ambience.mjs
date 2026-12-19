import {writeFileSync,mkdirSync} from "node:fs";
import path from "node:path";
import {pathToFileURL} from "node:url";
const {makeAtmosphere}=await import(pathToFileURL(path.resolve(process.argv[2],"sound-scene.js")));
const out=new URL("../assets/siege_ambience/",import.meta.url);
mkdirSync(out,{recursive:true});
const rate=24000;
const layers=[];
let noise;
let pending;
const fakeAudio={
 sampleRate:rate,currentTime:0,destination:{},
 createBuffer(c,n){noise=new Float32Array(n);return {getChannelData:()=>noise};},
 createBufferSource(){return {connect(node){return node;},start(){}};},
 createBiquadFilter(){pending={type:"",frequency:{value:0},Q:{value:0},connect(node){return node;}};return pending;},
 createGain(){layers.push(pending);return {gain:{setTargetAtTime(){}},connect(node){return node;}};},
};
makeAtmosphere(fakeAudio).update({wind:.015,embers:.027,creek:.079});
for(const [i,name] of ["wind","embers","creek"].entries()){
 const layer=layers[i];
 const w=2*Math.PI*layer.frequency.value/rate;
 const cos=Math.cos(w),sin=Math.sin(w);
 // WebAudio's lowpass Q is expressed in dB; bandpass uses a linear Q.
 const q=layer.type==="lowpass"?10**(layer.Q.value/20):layer.Q.value;
 const a=sin/(2*q),a0=1+a,a1=-2*cos,a2=1-a;
 const [b0,b1,b2]=layer.type==="lowpass"?[(1-cos)/2,1-cos,(1-cos)/2]:[a,0,-a];
 const size=noise.length*2;
 const bytes=Buffer.alloc(44+size);
 bytes.write("RIFF",0);bytes.writeUInt32LE(36+size,4);bytes.write("WAVEfmt ",8);
 bytes.writeUInt32LE(16,16);bytes.writeUInt16LE(1,20);bytes.writeUInt16LE(1,22);
 bytes.writeUInt32LE(rate,24);bytes.writeUInt32LE(rate*2,28);bytes.writeUInt16LE(2,32);
 bytes.writeUInt16LE(16,34);bytes.write("data",36);bytes.writeUInt32LE(size,40);
 let x1=0,x2=0,y1=0,y2=0;
 // Warm the filter with the same repeated source before saving one cycle.
 for(let cycle=0;cycle<2;cycle++)for(let j=0;j<noise.length;j++){
  const x=noise[j],y=(b0*x+b1*x1+b2*x2-a1*y1-a2*y2)/a0;
  if(!Number.isFinite(y)||Math.abs(y)>=1)throw Error(name);
  if(cycle===1)bytes.writeInt16LE(Math.round(32767*y),44+2*j);
  x2=x1;x1=x;y2=y1;y1=y;
 }
 writeFileSync(new URL(name+".wav",out),bytes);
}
