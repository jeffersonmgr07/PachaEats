// Original two-tone kitchen chime, generated deterministically for Android res/raw.
import {mkdirSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
export function writeRing(nativeDir){
 const rate=22050,seconds=3.2,n=Math.floor(rate*seconds),b=Buffer.alloc(44+n*2);
 b.write('RIFF',0);b.writeUInt32LE(b.length-8,4);b.write('WAVEfmt ',8);b.writeUInt32LE(16,16);b.writeUInt16LE(1,20);b.writeUInt16LE(1,22);b.writeUInt32LE(rate,24);b.writeUInt32LE(rate*2,28);b.writeUInt16LE(2,32);b.writeUInt16LE(16,34);b.write('data',36);b.writeUInt32LE(n*2,40);
 for(let i=0;i<n;i++){const t=i/rate;let v=0;for(let p=0;p<8;p++){const a=t-(Math.floor(p/4)*1.25+(p%4)*.24);if(a<0||a>=.21)continue;const env=Math.min(1,a/.012,(.21-a)/.035),f=p%2?1320:990;v+=env*(.72*Math.sin(2*Math.PI*f*a)+.28*Math.sin(2*Math.PI*f*1.5*a));}b.writeInt16LE(Math.round(Math.max(-1,Math.min(1,v*.86))*32767),44+i*2);}
 const dir=join(nativeDir,'app','src','main','res','raw');mkdirSync(dir,{recursive:true});writeFileSync(join(dir,'pe_order_ring.wav'),b);
}
