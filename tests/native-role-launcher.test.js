const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs/promises'),path=require('node:path'),os=require('node:os'),sharp=require('sharp');
const root=path.resolve(__dirname,'..');
test('Android launcher uses distinct supplied artwork for each operational role and keeps customer icon',async()=>{
 const {configureRoleLauncher}=await import('../scripts/native-role-launcher.mjs');
 const tmp=await fs.mkdtemp(path.join(os.tmpdir(),'pe-launcher-'));
 try{
  const roles={customer:'Pacha Eats',merchant:'Pacha Eats Restaurantes',rider:'Pacha Eats Repartidores',admin:'Pacha Eats Admin'};
  const unique=new Set();
  const px=async(p)=>sharp(p).removeAlpha().raw().toBuffer();
  for(const [role,label] of Object.entries(roles)){
   const native=path.join(tmp,role),res=path.join(native,'app/src/main/res');
   for(const dir of ['values','mipmap-mdpi','mipmap-hdpi','mipmap-xhdpi','mipmap-xxhdpi','mipmap-xxxhdpi','mipmap-anydpi-v33'])await fs.mkdir(path.join(res,dir),{recursive:true});
   await fs.writeFile(path.join(res,'values/strings.xml'),'<resources><string name="app_name">Old</string><string name="title_activity_main">Old</string></resources>');
   await configureRoleLauncher(root,native,role);
   const launcher=path.join(res,'mipmap-xxxhdpi/ic_launcher.png'),round=path.join(res,'mipmap-xxxhdpi/ic_launcher_round.png'),fg=path.join(res,'drawable-nodpi/pe_launcher_mark.png');
   for(const [density,size] of Object.entries({mdpi:48,hdpi:72,xhdpi:96,xxhdpi:144,xxxhdpi:192})){
    for(const file of ['ic_launcher.png','ic_launcher_round.png']){
     const meta=await sharp(path.join(res,'mipmap-'+density,file)).metadata();assert.equal(meta.width,size);assert.equal(meta.height,size);
    }
   }
   assert.equal((await sharp(fg).metadata()).width,432);
   const xml=await fs.readFile(path.join(res,'mipmap-anydpi-v26/ic_launcher.xml'),'utf8');assert(xml.includes('@drawable/pe_launcher_mark'));
   assert.equal(xml,await fs.readFile(path.join(res,'mipmap-anydpi-v33/ic_launcher_round.xml'),'utf8'));
   assert((await fs.readFile(path.join(res,'values/strings.xml'),'utf8')).includes('>'+label+'<'));
   if(role!=='customer'){
    const source=path.join(root,'assets/native-launcher',role+'.webp');
    const expected=await sharp(source).resize(192,192,{fit:'contain'}).removeAlpha().raw().toBuffer();
    assert.deepEqual(await px(launcher),expected);
    assert.notDeepEqual(await px(launcher),await px(round));
    const color=await fs.readFile(path.join(res,'values/pe_launcher_colors.xml'),'utf8');assert(color.includes(role==='admin'?'#000000':'#cb0e00'));
    // Full white artwork fits within Android's nominal 66dp safe circle
    // of a 108dp adaptive foreground.
    const {data,info}=await sharp(fg).removeAlpha().raw().toBuffer({resolveWithObject:true});
    const radius=432*33/108;let whites=0;
    for(let y=0;y<info.height;y++)for(let x=0;x<info.width;x++){
     const i=(y*info.width+x)*info.channels;
     if(data[i]>210&&data[i+1]>210&&data[i+2]>210){whites++;assert(Math.hypot(x-215.5,y-215.5)<=radius+1,'white mark clipped in '+role);}
    }
    assert(whites>100);
   }else{
    assert.deepEqual(await px(launcher),await px(round));
    assert((await fs.readFile(path.join(res,'values/pe_launcher_colors.xml'),'utf8')).includes('#e21f0c'));
   }
   unique.add((await fs.readFile(launcher)).toString('base64'));
  }
  assert.equal(unique.size,4);
 }finally{await fs.rm(tmp,{recursive:true,force:true});}
});
