const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os'),vm=require('node:vm');
const {greeting,firstFilter}=require('../assets/js/admin-ui.js'),{warnings}=require('../assets/js/native-onboarding.js');
test('greeting is local to Lima, uses first registered name and open requests preferred',()=>{
 assert.equal(greeting('Jefferson García',new Date('2026-12-16T14:00:00Z')),'¡Buen día, Jefferson!');
 assert.equal(greeting('Adriana',new Date('2026-12-16T20:00:00Z')),'¡Buenas tardes, Adriana!');
 assert.equal(greeting('Adriana',new Date('2026-12-17T01:00:00Z')),'¡Buenas noches, Adriana!');
 assert.equal(firstFilter(3,0),'all');assert.equal(firstFilter(3,1),'open');
 assert.equal(warnings('merchant',{notifications:false,location:false}).length,1);
 assert.equal(warnings('rider',{notifications:false,location:false}).length,2);
 assert.equal(warnings('rider',{notifications:true,location:true}).length,0);
});
test('onboarding installation marker persists only locally, cancel requires confirmation and no GPS starts',async()=>{
 const {configureInstallPreferences}=await import('../scripts/native-install-preferences.mjs');
 const dir=fs.mkdtempSync(path.join(os.tmpdir(),'pe-inst-'));try{
 for(const id of ['com.pachaeats.restaurante.qa','com.pachaeats.repartidor.qa']){
  const java=path.join(dir,'app','src','main','java',...id.split('.'));fs.mkdirSync(java,{recursive:true});fs.writeFileSync(path.join(java,'MainActivity.java'),'super.onCreate(state);');configureInstallPreferences(process.cwd(),dir,id);configureInstallPreferences(process.cwd(),dir,id);const plugin=fs.readFileSync(path.join(java,'InstallPreferencesPlugin.java'),'utf8');assert(plugin.startsWith('package '+id));assert(plugin.includes('getNoBackupFilesDir()'));assert.equal((fs.readFileSync(path.join(java,'MainActivity.java'),'utf8').match(/registerPlugin\(InstallPreferencesPlugin.class\)/g)||[]).length,1);
 }
 const java=fs.readFileSync('native/android/rider/RiderLocationPlugin.java','utf8'),piece=java.split('public void requestLocationAccess')[1].split('private void locate')[0];assert(piece.includes('requestPermissionForAlias'));assert(!piece.includes('startService(call)'));
 }finally{fs.rmSync(dir,{recursive:true,force:true});}
});
test('onboarding prompts once, cancellation requires explicit confirmation and saves per installation',async()=>{
 const buttons=[],all=[];let saved=false,applied=[],completed=0,shown=0;
 function node(tag){const n={tag,children:[],textContent:'',className:'',append(...v){this.children.push(...v);},replaceChildren(...v){this.children=v;},prepend(v){this.children.unshift(v);},setAttribute(){},addEventListener(){},querySelectorAll(){const visit=x=>[...(x.children||[]).flatMap(visit),...(x.tag==='button'||x.tag==='input'?[x]:[])];return visit(this);},showModal(){shown++;},close(){},remove(){}};all.push(n);return n;}
 const body=node('body'),window={Capacitor:{getPlatform:()=> 'android',Plugins:{InstallPreferences:{status:async()=>({completed:saved}),complete:async()=>{saved=true;completed++;}}}}};
 const ctx={window,document:{createElement:node,body}};vm.runInNewContext(fs.readFileSync('assets/js/native-onboarding.js','utf8'),ctx);
 const pending=window.PENativeOnboarding.show({role:'rider',apply:async s=>{applied.push(s);return s;}});await new Promise(r=>setImmediate(r));
 const find=t=>all.filter(x=>x.tag==='button'&&x.textContent===t).at(-1);
 find('Cancelar').onclick();assert.equal(applied.length,0);find('Regresar a configurar').onclick();assert.equal(applied.length,0);
 find('Cancelar').onclick();find('Sí, continuar').onclick();assert.equal(await pending,true);assert.equal(applied.length,1);assert.equal(applied[0].notifications,false);assert.equal(applied[0].location,false);assert.equal(completed,1);
 assert.equal(await window.PENativeOnboarding.show({role:'rider',apply:async()=>{throw Error('should not prompt');}}),false);assert.equal(shown,1);
});
test('dashboard controls, finance filtering and application pagination are wired',()=>{
 const admin=fs.readFileSync('assets/js/admin-qa.js','utf8'),entities=fs.readFileSync('assets/js/admin-entities.js','utf8'),review=fs.readFileSync('assets/js/admin-rider-review.js','utf8');
 for(const route of ['filter=all','filter=active','filter=delivered','status=active','status=approved','state=open','filter=platform'])assert(admin.includes(route));
 assert(entities.includes("section=mode==='rating'?'ratings'"));assert(entities.includes('pe-business-logo'));assert(entities.includes('openDetail(k,mode)'));
 assert(review.includes("insight(db,'applications'"));assert(review.includes('pe_admin_merchant_review_qa'));
 const finance=fs.readFileSync('assets/js/admin-settlements.js','utf8');assert(finance.includes("kind==='all'||x.kind===kind"));
 for(const file of ['portal','entidades','finanzas','repartidores-qa'])assert(fs.readFileSync('admin/'+file+'.html','utf8').includes('admin-ui.js'));
});
