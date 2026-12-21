// Original bell-like telephone ring, generated deterministically for Android res/raw.
import {mkdirSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
export function ringBytes(){
 const rate=22050,seconds=4.6,n=Math.floor(rate*seconds),b=Buffer.alloc(44+n*2);
 b.write('RIFF',0);b.writeUInt32LE(b.length-8,4);b.write('WAVEfmt ',8);b.writeUInt32LE(16,16);b.writeUInt16LE(1,20);b.writeUInt16LE(1,22);b.writeUInt32LE(rate,24);b.writeUInt32LE(rate*2,28);b.writeUInt16LE(2,32);b.writeUInt16LE(16,34);b.write('data',36);b.writeUInt32LE(n*2,40);
 for(let i=0;i<n;i++){const t=i/rate;let v=0;for(const onset of [0,.48,1.65,2.13,3.3,3.78]){const a=t-onset;if(a<0||a>=.40)continue;const env=Math.min(1,a/.014,(.40-a)/.055)*Math.exp(-.65*a);const trem=.70+.30*Math.cos(2*Math.PI*25*a);v+=env*trem*(.52*Math.sin(2*Math.PI*440*a)+.34*Math.sin(2*Math.PI*480*a)+.09*Math.sin(2*Math.PI*880*a)+.05*Math.sin(2*Math.PI*960*a)+.10*Math.sin(2*Math.PI*1760*a)+.07*Math.sin(2*Math.PI*1920*a));}b.writeInt16LE(Math.round(Math.max(-1,Math.min(1,Math.tanh(v*2.0)*.98))*32767),44+i*2);}
 return b;
}
export function writeRing(nativeDir){
 const b=ringBytes();
 const dir=join(nativeDir,'app','src','main','res','raw');mkdirSync(dir,{recursive:true});writeFileSync(join(dir,'pe_order_ring.wav'),b);
}

