const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const {nearby,distanceKm}=require('../assets/js/rider-nearby.js');
const {homeCategories,selectCatalog}=require('../assets/js/customer-home.js');
const read=p=>fs.readFileSync(p,'utf8');
test('customer categories order and meaningful filters',()=>{
 assert.deepEqual(homeCategories.map(c=>c.name),['Alitas','Chifa','Pizzas','Hamburguesas','Combos','Mercado','Farmacia']);
 const stores=[{id:'x',name:'Local de comidas',category:'Comercio'},{id:'y',name:'Mi mercado',category:'Market'}],products=[{id:'1',restaurantId:'x',category:'Dúos',name:'Dúo familiar'},{id:'2',restaurantId:'x',name:'Pizza artesanal'},{id:'3',restaurantId:'y',name:'Leche'}];
 for(const [filter,id] of [['Combos','1'],['Pizzas','2'],['Mercado','3']])assert.deepEqual(selectCatalog(stores,products,'',filter).products.map(p=>p.id),[id]);
});
test('nearby restaurants use coordinates and 7 km radius, nearest first',()=>{
 const a={lat:-12.2,lng:-76.9},rows=[{id:'far',pickup_lat:-12.4,pickup_lng:-76.9},{id:'second',pickup_lat:-12.23,pickup_lng:-76.9},{id:'first',pickup_lat:-12.2,pickup_lng:-76.9},{id:'missing',pickup_lat:null,pickup_lng:null}];
 assert.deepEqual(nearby(rows,a).map(x=>x.id),['first','second']);assert.equal(distanceKm(a,a),0);
});
test('native menu hides installation links, places settings after benefits, and reuses header across roles',async()=>{
 const {addNativeSettings,settingsMenu,settingsHome,increaseOperationalFonts}=await import('../scripts/native-ui.mjs');
 for(const [role,source] of Object.entries({customer:'clientes/perfil.html',merchant:'restaurantes/portal.html',rider:'repartidores/portal.html',admin:'admin/portal.html'})){
  const html=addNativeSettings(read(source),role,source),menu=settingsMenu(html,source,role);
  assert(!html.includes('class="pe-install-menu"'));assert(menu.includes('pe-module-nav'));assert(menu.includes('id="settings-logout"'));assert(!menu.includes('href="../'));assert(html.includes('/firebase-diagnostico.html'));assert(!settingsHome[role].includes('login.html'));
  if(role==='rider')assert(menu.indexOf('Programa de beneficios')<menu.indexOf('href="/firebase-diagnostico.html"'));
  if(role==='merchant')assert(html.includes('Configurar notificaciones'));
 }
 assert.equal(increaseOperationalFonts('body{font:15px system-ui;padding:12px}h1{font-size:20px!important}'), 'body{font:16.05px system-ui;padding:12px}h1{font-size:21.4px!important}');
});
test('rider account is in profile, login remains hidden until restored, switch replaces buttons',()=>{
 const page=read('repartidores/portal.html'),login=read('repartidores/login.html'),diagnostic=read('firebase/diagnostico.html'),push=read('assets/js/native-push-qa.js');
 assert(page.includes('class="rider-account" data-rider-view="account"'));assert(!page.includes('Simulación · No se realizan entregas'));assert(page.includes('Entregas completadas'));assert(login.includes('id="login-panel" hidden'));assert(diagnostic.includes('role="switch" id="push-toggle" disabled'));assert(diagnostic.includes('__PE_MENU__'));assert(!diagnostic.includes('id="enable-push"'));assert(push.includes('pe_push_device_qa'));assert(push.includes('u.origin===location.origin'));
 for(const p of ['rider-portal.js','rider-login.js','rider-nearby.js','native-push-qa.js','module-nav.js'])new Function(read('assets/js/'+p));
});
test('notification switch toggles the account device and returns to the rider portal without login',async()=>{
 const vm=require('node:vm'),events={},calls=[],prefs=new Map();
 const els=Object.fromEntries(['push-status','push-toggle','send-test','push-received','return-app','settings-logout'].map(id=>[id,{disabled:true,checked:false,textContent:''}]));
 const db={auth:{getUser:async()=>({data:{user:{id:'rider1'}}}),onAuthStateChange(){},getSession:async()=>({data:{session:{access_token:'fake'}}})},rpc:async(name,args)=>{calls.push([name,args]);return {data:name==='pe_my_role'?'rider':name==='pe_push_status_qa'?false:true};}};
 const plugin={checkPermissions:async()=>({receive:'granted'}),addListener:async(event,handler)=>{events[event]=handler;return {remove:async()=>{}};},register:async()=>{await events.registration({value:'fake-test-token'});},unregister:async()=>{},removeAllDeliveredNotifications:async()=>{}};
 const ctx={window:{Capacitor:{isNativePlatform:()=>true,getPlatform:()=> 'android',Plugins:{PushNotifications:plugin}},supabase:{createClient:()=>db},PE_CONFIG:{supabaseUrl:'https://example.invalid',supabasePublishableKey:'test'},addEventListener(){}},document:{body:{dataset:{entry:'/repartidores/portal.html',role:'rider'}},referrer:'https://localhost/repartidores/portal.html?view=vehicle',getElementById:id=>els[id],addEventListener(){}},location:{origin:'https://localhost'},URL,localStorage:{getItem:k=>prefs.get(k)??null,setItem:(k,v)=>prefs.set(k,v)},setTimeout,clearTimeout};
 vm.runInNewContext(read('assets/js/native-push-qa.js'),ctx);await new Promise(resolve=>setImmediate(resolve));assert.equal(els['push-toggle'].disabled,false);assert.equal(els['push-toggle'].checked,false);assert.equal(els['return-app'].href,'/repartidores/portal.html?view=vehicle');
 els['push-toggle'].checked=true;await els['push-toggle'].onchange({currentTarget:els['push-toggle']});assert.equal(els['push-toggle'].checked,true);assert.equal(els['send-test'].disabled,false);assert.equal(prefs.get('pe_push_enabled_v2_rider_rider1'),'1');
 els['push-toggle'].checked=false;await els['push-toggle'].onchange({currentTarget:els['push-toggle']});assert.equal(els['push-toggle'].checked,false);assert.equal(els['send-test'].disabled,true);assert.equal(prefs.get('pe_push_enabled_v2_rider_rider1'),'0');assert(calls.some(([name,args])=>name==='pe_push_device_qa'&&args.p_disable===true));
});
