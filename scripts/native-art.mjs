import sharp from 'sharp';
import {mkdir} from 'node:fs/promises';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../',import.meta.url)),dir=join(root,'mobile-assets'),logo=join(root,'assets/img/logos/Logo1.png'),red='#e21f0c';await mkdir(dir,{recursive:true});
async function image(size,height,path){const mark=await sharp(logo).resize({height,fit:'inside'}).ensureAlpha().png().toBuffer();await sharp({create:{width:size,height:size,channels:3,background:red}}).composite([{input:mark,gravity:'center'}]).png().toFile(join(dir,path));}
await image(1024,680,'icon-only.png');await image(2732,440,'splash.png');await image(2732,440,'splash-dark.png');console.log('Native source artwork generated from official logo');
