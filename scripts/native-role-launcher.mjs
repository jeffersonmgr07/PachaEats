import sharp from 'sharp';
import {mkdir,readdir,readFile,writeFile} from 'node:fs/promises';
import {join} from 'node:path';
// Source artwork is supplied by Pacha Eats; customer keeps the original logo.
const roleArtwork={merchant:['merchant.webp','#cb0e00'],rider:['rider.webp','#cb0e00'],admin:['admin.webp','#000000']};
async function roleIcon(source,size,scale=1){
 // Keep the artwork intact. Edge extension fills the extra area without
 // introducing a different-colored border or stretching the logo.
 const inner=Math.round(size*scale);
 const inset=Math.floor((size-inner)/2),far=size-inner-inset;
 const resized=await sharp(source).resize(inner,inner,{fit:'contain'}).png().toBuffer();
 if(inner===size)return resized;
 return sharp(resized).extend({top:inset,bottom:far,left:inset,right:far,extendWith:'copy'}).png().toBuffer();
}
export async function configureRoleLauncher(root,nativeDir,role){
 if(!['customer','merchant','rider','admin'].includes(role))throw Error('Unknown launcher role');
 const res=join(nativeDir,'app','src','main','res'),logo=join(root,'assets','img','logos','Logo1.png'),red='#e21f0c';
 const artwork=roleArtwork[role],source=artwork&&join(root,'assets','native-launcher',artwork[0]),background=artwork?artwork[1]:red;
 async function mark(size,height,background){
  const layer=await sharp(logo).trim().resize({width:height,height,fit:'inside'}).ensureAlpha().png().toBuffer();
  return sharp({create:{width:size,height:size,channels:4,background}}).composite([{input:layer,gravity:'center'}]).png().toBuffer();
 }
 const drawable=join(res,'drawable-nodpi'),values=join(res,'values'),adaptive=join(res,'mipmap-anydpi-v26');
 await Promise.all([mkdir(drawable,{recursive:true}),mkdir(values,{recursive:true}),mkdir(adaptive,{recursive:true})]);
 await writeFile(join(drawable,'pe_launcher_mark.png'),source?await roleIcon(source,432,.60):await mark(432,220,{r:0,g:0,b:0,alpha:0}));
 await writeFile(join(values,'pe_launcher_colors.xml'),'<?xml version="1.0" encoding="utf-8"?><resources><color name="pe_launcher_red">'+background+'</color></resources>');
 const xml='<?xml version="1.0" encoding="utf-8"?><adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@color/pe_launcher_red"/><foreground android:drawable="@drawable/pe_launcher_mark"/></adaptive-icon>';
 for(const name of ['ic_launcher','ic_launcher_round'])await writeFile(join(adaptive,name+'.xml'),xml);
 for(const d of await readdir(res,{withFileTypes:true})){
  if(!d.isDirectory())continue;if(/^mipmap-anydpi-v\d+$/.test(d.name)){for(const name of ['ic_launcher','ic_launcher_round'])await writeFile(join(res,d.name,name+'.xml'),xml);continue;}if(!/^mipmap-(mdpi|hdpi|xhdpi|xxhdpi|xxxhdpi)$/.test(d.name))continue;
  const size={mdpi:48,hdpi:72,xhdpi:96,xxhdpi:144,xxxhdpi:192}[d.name.slice(7)];
  const png=source?await roleIcon(source,size):await mark(size,Math.round(size*.66),red);
  const round=source?await roleIcon(source,size,.88):png;
  await writeFile(join(res,d.name,'ic_launcher.png'),png);
  await writeFile(join(res,d.name,'ic_launcher_round.png'),round);
 }
 const strings=join(values,'strings.xml');let s=await readFile(strings,'utf8');
 const label={customer:process.env.PE_MP_CARD_BOM?'Pacha Eats Pagos 4':'Pacha Eats',merchant:'Pacha Eats Restaurantes',rider:'Pacha Eats Repartidores',admin:'Pacha Eats Admin'}[role];
 for(const key of ['app_name','title_activity_main'])s=s.replace(new RegExp('(<string name="'+key+'">)[^<]*(</string>)'),'$1'+label+'$2');
 await writeFile(strings,s);
}

