const {chromium}=require('playwright'),fs=require('node:fs'),assert=require('node:assert/strict');
(async()=>{
 const {addNativeSettings}=await import('../scripts/native-ui.mjs');
 const browser=await chromium.launch({executablePath:process.env.CHROME||'/usr/bin/chromium',args:['--no-sandbox']});
 try{
 for(const [role,path,last] of [
 ['customer','seguimiento-pedido.html','Ayuda y soporte'],
 ['merchant','restaurantes/pedidos-qa.html','Términos y políticas'],
 ['rider','repartidores/portal.html','Términos y políticas'],
 ['admin','admin/portal.html','Centro de aprendizaje']]){
 const p=await browser.newPage({viewport:{width:320,height:640}});
 p.on('pageerror',e=>console.error(e.message));
 await p.route('**/*',route=>route.fulfill({contentType:'text/html',body:addNativeSettings(fs.readFileSync(path,'utf8'),role,path).replace(/<script\b[^>]*>[\s\S]*?<\/script>|<link[^>]+>/gi,'')}));
 await p.goto('https://pe.local/'+path);
 for(const f of ['module-nav','pacha-select'])await p.addStyleTag({path:'assets/css/'+f+'.css'});
 for(const f of ['module-nav','pacha-select'])await p.addScriptTag({path:'assets/js/'+f+'.js'});
 const labels=await p.locator('.pe-module-nav nav :is(a,button)').allTextContents();
 assert.deepEqual(labels.slice(-2),[last,'Cerrar sesión']);
 assert(!labels.includes('Explorar restaurantes'));
 if(role==='admin'){
 assert(labels.includes('Libro de reclamaciones'));
 await p.evaluate(()=>{document.querySelector('#dashboard').hidden=false;document.querySelectorAll('[data-view]').forEach(n=>n.hidden=n.dataset.view!=='orders');document.body.style.fontSize='24px'});
 for(const width of [320,390,768]){
 await p.setViewportSize({width,height:720});
 const box=await p.locator('#filter').locator('..').locator('.pe-pacha-select-button').boundingBox({timeout:2500});
 assert(box&&box.width>180&&box.x+box.width<=width+1,JSON.stringify(box));
 }
 }else if(role==='customer'||role==='merchant'){
 await p.evaluate(()=>{
 window.PEBackend={client:()=>({auth:{getUser:async()=>({data:{user:{}}})},rpc:async name=>({data:name==='pe_my_role'?'customer':[{business_id:'a'}]}),from:()=>({select:()=>({in:()=>({order:async()=>({data:[{id:'a',name:'Local'}]})})})})})};
 window.PEDeliveryUX={customerHeader:o=>document.createTextNode(o.code)};
 window.PEOrders={labels:{},actions:()=>[],list:async()=>window.rows};
 window.row=(id,status,day)=>({id,code:id,status,items:[],business_name:'Local',created_at:'2026-12-'+day+'T15:00:00Z',pickup_local:true,address:{latitude:-12.2,longitude:-76.9,service:'pickup'}});
 window.rows=[row('old','cancelled',10),row('recent','rejected',12)];
 });
 await p.addScriptTag({path:'assets/js/orders-page.js'});
 const ids=()=>p.locator('#order-list article').evaluateAll(nodes=>nodes.map(a=>a.dataset.orderId));
 assert.deepEqual(await ids(),['recent','old'],await p.locator('#status').textContent());
 await p.evaluate(()=>{rows.push(row('new','ready',13));document.querySelector('#refresh').click()});
 assert.deepEqual(await ids(),['new']);
 if(role==='customer')assert.equal(await p.getByText('Ver en el mapa').count(),1);
 await p.locator('#order-view-toggle').click();
 assert.deepEqual(await ids(),['recent','old']);
 await p.evaluate(()=>document.querySelector('#refresh').click());
 assert.deepEqual(await ids(),['recent','old']);
 await p.evaluate(()=>{rows.push(row('next','ready',14));document.querySelector('#refresh').click()});
 assert.deepEqual(await ids(),['new','next']);
 }
 console.log(role,'OK');await p.close();
 }
 const page=await browser.newPage({viewport:{width:320,height:700}});
 const errors=[];
 page.on('pageerror',e=>errors.push(e.message));
 await page.setContent(fs.readFileSync('admin/finanzas.html','utf8').replace(/<script\b[^>]*>[\s\S]*?<\/script>|<link[^>]+>/gi,''));
 await page.addStyleTag({path:'assets/css/admin-qa.css'});
 await page.evaluate(()=>{
  window.calls=[];
  window.PEBackend={client:()=>({rpc:async name=>{
   window.calls.push(name);
   const line={gross_cents:300,commission_cents:30,igv_cents:5,net_cents:265,reason:'legacy',code:'PE-A'};
   return {data:[{...line,detail:[line],name:'Comercio',kind:'merchant',services:1,week:'2026-S51',start:'2026-12-14',end:'2026-12-20',state:'review'}]};
  }})};
 });
 await page.addScriptTag({path:'assets/js/admin-settlements.js'});
 await page.locator('.weekly summary').click({timeout:3000});
 assert(await page.getByText('Registro histórico sin comprobante verificado').isVisible());
 assert.deepEqual(await page.evaluate(()=>window.calls),['pe_admin_weekly_review']);
 assert.equal(await page.locator('#finance-totals').getByText('S/ 0.00').count(),2);
 await page.selectOption('#settlement-kind','rider');
 assert.equal(await page.locator('.weekly').count(),0);
 assert.deepEqual(errors,[]);
 console.log('conciliación OK');
 const settings=await browser.newPage({viewport:{width:320,height:640}});
 const {soundSettings}=await import('../scripts/native-ui.mjs');
 await settings.route('**/*',r=>r.fulfill({contentType:'text/html',body:fs.readFileSync('firebase/diagnostico.html','utf8').replace('__PE_ROLE__','rider').replace('__PE_SOUND__',soundSettings).replace(/<script\b[^>]*>[\s\S]*?<\/script>|<link[^>]+>/gi,'')}));
 await settings.goto('https://pe.local/firebase-diagnostico.html');
 settings.on('pageerror',e=>errors.push(e.message));
 await settings.addStyleTag({path:'assets/css/settings-sound.css'});
 await settings.evaluate(()=>{
  window.PE_CONFIG={};window.allowed=false;window.opened=0;
  window.Capacitor={isNativePlatform:()=>true,getPlatform:()=>'android',Plugins:{
   PushNotifications:{checkPermissions:async()=>({receive:'denied'})},
   RiderLocation:{checkLocationAccess:async()=>({granted:allowed}),requestLocationAccess:async()=>({granted:allowed=true}),openLocationSettings:async()=>{opened++}}
  }};
  window.supabase={createClient:()=>({auth:{getUser:async()=>({data:{user:{id:'r'}}}),onAuthStateChange:()=>{}},rpc:async key=>({data:key==='pe_my_role'?'rider':false})})};
 });
 await settings.addScriptTag({path:'assets/js/native-push-qa.js'});
 const gps=settings.locator('#rider-location-enable');
 await gps.click({timeout:3000});
 assert(await gps.isChecked());
 await gps.click();
 assert(await gps.isChecked());
 assert.equal(await settings.evaluate(()=>opened),1);
 await settings.evaluate(()=>{allowed=false;dispatchEvent(new Event('focus'));});
 assert(!await gps.isChecked());
 assert.deepEqual(errors,[]);
 console.log('Permisos de ubicación sincronizados con el adaptador Android de prueba');
 for(const role of ['admin','merchant','rider']){
 const page=await browser.newPage({viewport:{width:320,height:640}});
 await page.setContent('<body data-finance="'+role+'"><main></main></body>');
 await page.evaluate(()=>{
 window.calls=[];window.PEBackend={client:()=>({rpc:async(name,args)=>{
 window.calls.push(name);
 if(name==='pe_my_batches')return {data:[{id:'batch',name:'Local',week:'2026-S51',start:'2026-12-14',end:'2026-12-20',scheduled:'2026-12-22',state:calls.includes('pe_transfer_record')?'paid':'pending',paid_at:calls.includes('pe_transfer_record')?'2026-12-22T10:00:00Z':null,net_cents:1764,commission_cents:200,igv_cents:36,gross_cents:2000,detail:[]}]};
 if(name==='pe_transfer_destination')return {data:{cci:'123'}};
 if(name==='pe_transfer_record'&&args.p_net===1764&&args.p_operation==='OP-001')return {data:'batch'};
 return {error:true};
 }})};
 });
 await page.addScriptTag({path:'assets/js/weekly-transfers.js'});
 await page.getByText('Pendiente de pago · S/ 17.64').waitFor({timeout:3000});
 const register=page.getByText('Registrar pago');
 if(role==='admin'){
 await register.click();await page.locator('input:not([type])').fill('OP-001',{timeout:2500});
 await page.locator('input[type=file]').setInputFiles({name:'proof.png',mimeType:'image/png',buffer:Buffer.alloc(120)});
 await page.locator('input[type=checkbox]').check();
 await page.getByText('Confirmar pago').click();
 await page.getByText('Ver comprobante').waitFor({timeout:3000});
 assert.equal(await page.evaluate(()=>calls.filter(c=>c==='pe_transfer_record').length),1);
 }else assert.equal(await register.count(),0);
 await page.close();
 }
 console.log('Acceso a liquidaciones y confirmación externa por rol');
 const promptPage=await browser.newPage();
 const markup=addNativeSettings(fs.readFileSync('restaurantes/portal.html','utf8'),'merchant','restaurantes/portal.html');
 assert(markup.indexOf('pe-backend.js')>=0&&markup.indexOf('pe-backend.js')<markup.indexOf('merchant.js'));
 await promptPage.route('**/*',r=>r.fulfill({contentType:'text/html',body:markup.match(/<article class="settings-card pe-sound">[\s\S]*?<\/article>/)[0]}));
 await promptPage.goto('https://localhost/restaurantes/portal.html?view=settings');
 await promptPage.evaluate(()=>{
  const handlers={};window.devices=[];window.granted=false;window.sysPermit=true;
  window.PE_CONFIG={mode:'supabase',supabaseUrl:'https://example.invalid',supabasePublishableKey:'sb_publishable_mock'};
  window.supabase={createClient:(url,key,opts)=>{
   window.storageKey=opts.auth.storageKey;
   return {auth:{getUser:async()=>({data:{user:{id:'merchant1'}}}),getSession:async()=>({data:{}}),onAuthStateChange:()=>{}},rpc:async(name,args)=>{
    if(name==='pe_my_role')return {data:'merchant'};
    if(name==='pe_push_device_qa'){devices.push(args);return {data:true}}
    return {data:false};
   }};
  }};
  window.PENativeOnboarding={show:async()=>false};
  window.Capacitor={isNativePlatform:()=>true,getPlatform:()=>'android',Plugins:{PushNotifications:{
    checkPermissions:async()=>({receive:granted?'granted':'prompt'}),
    requestPermissions:async()=>({receive:(window.granted=sysPermit)?'granted':'denied'}),
    addListener:async(k,cb)=>{handlers[k]=cb;return {remove:async()=>{}}},
    register:async()=>handlers.registration({value:'mock-device'}),
    unregister:async()=>{},removeAllDeliveredNotifications:async()=>{}
  }}};
 });
 for(const f of ['pe-backend','native-push-qa'])await promptPage.addScriptTag({path:'assets/js/'+f+'.js'});
 const toggle=promptPage.locator('#push-toggle');
 await promptPage.waitForFunction(()=>!document.querySelector('#push-toggle').disabled,null,{timeout:4000});
 assert.equal(await promptPage.evaluate(()=>storageKey),'pe_merchant_auth_v1');
 await toggle.click();await promptPage.waitForFunction(()=>document.querySelector('#push-status').textContent.includes('activas'),null,{timeout:4000});
 assert(await toggle.isChecked());assert.equal(await promptPage.evaluate(()=>devices[0].p_app_role),'merchant');
 await toggle.click();assert(!await toggle.isChecked());assert(await promptPage.evaluate(()=>devices[1].p_disable));
 await promptPage.evaluate(()=>{window.granted=false;window.sysPermit=false});
 await toggle.click();assert(!await toggle.isChecked());assert.match(await promptPage.locator('#push-status').textContent(),/ajustes de Android/);
 await promptPage.close();console.log('Restaurantes: activar, desactivar y denegar permiso en Android simulado');
 }finally{await browser.close()}
})();
