import sharp from 'sharp';
import {mkdir,readdir,readFile,writeFile} from 'node:fs/promises';
import {join} from 'node:path';
export async function configureRoleLauncher(root,nativeDir,role){
 if(!['customer','merchant','rider','admin'].includes(role))throw Error('Unknown launcher role');
 const res=join(nativeDir,'app','src','main','res'),logo=join(root,'assets','img','logos','Logo1.png'),red='#e21f0c';
 async function mark(size,height,background){
  const layer=await sharp(logo).trim().resize({width:height,height,fit:'inside'}).ensureAlpha().png().toBuffer();
  return sharp({create:{width:size,height:size,channels:4,background}}).composite([{input:layer,gravity:'center'}]).png().toBuffer();
 }
 const drawable=join(res,'drawable-nodpi'),values=join(res,'values'),adaptive=join(res,'mipmap-anydpi-v26');
 await Promise.all([mkdir(drawable,{recursive:true}),mkdir(values,{recursive:true}),mkdir(adaptive,{recursive:true})]);
 await writeFile(join(drawable,'pe_launcher_mark.png'),await mark(432,220,{r:0,g:0,b:0,alpha:0}));
 await writeFile(join(values,'pe_launcher_colors.xml'),'<?xml version="1.0" encoding="utf-8"?><resources><color name="pe_launcher_red">'+red+'</color></resources>');
 const xml='<?xml version="1.0" encoding="utf-8"?><adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@color/pe_launcher_red"/><foreground android:drawable="@drawable/pe_launcher_mark"/></adaptive-icon>';
 for(const name of ['ic_launcher','ic_launcher_round'])await writeFile(join(adaptive,name+'.xml'),xml);
 for(const d of await readdir(res,{withFileTypes:true})){
  if(!d.isDirectory())continue;if(/^mipmap-anydpi-v\d+$/.test(d.name)){for(const name of ['ic_launcher','ic_launcher_round'])await writeFile(join(res,d.name,name+'.xml'),xml);continue;}if(!/^mipmap-(mdpi|hdpi|xhdpi|xxhdpi|xxxhdpi)$/.test(d.name))continue;
  const size={mdpi:48,hdpi:72,xhdpi:96,xxhdpi:144,xxxhdpi:192}[d.name.slice(7)];
  const png=await mark(size,Math.round(size*.66),red);
  for(const name of ['ic_launcher','ic_launcher_round'])await writeFile(join(res,d.name,name+'.png'),png);
 }
 const strings=join(values,'strings.xml');let s=await readFile(strings,'utf8');
 const label={customer:'Pacha Eats',merchant:'Pacha Eats Restaurantes',rider:'Pacha Eats Repartidores',admin:'Pacha Eats Admin'}[role];
 for(const key of ['app_name','title_activity_main'])s=s.replace(new RegExp('(<string name="'+key+'">)[^<]*(</string>)'),'$1'+label+'$2');
 await writeFile(strings,s);
}
