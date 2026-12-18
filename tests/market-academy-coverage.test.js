const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const {selectCatalog}=require('../assets/js/customer-home.js'),{categories}=require('../assets/js/merchant-registration.js'),{videoId}=require('../assets/js/pe-academy.js'),{polygon}=require('../assets/js/pe-coverage.js');
test('market and pharmacy intake categories; customer filter uses establishment, not arbitrary product text',()=>{
 for(const v of ['Mercado','Minimarket','Bodega','Farmacia','Botica'])assert(categories.includes(v));
 const stores=[{id:'a',category:'Chifa'},{id:'b',category:'Minimarket'},{id:'c',category:'Botica'}];
 const items=[{id:'1',restaurantId:'a',name:'Combo mercado',available:true},{id:'2',restaurantId:'b',name:'Leche',available:true},{id:'3',restaurantId:'c',name:'Jabón',available:true},{id:'4',restaurantId:'c',name:'Agotado',available:false}];
 assert.deepEqual(selectCatalog(stores,items,'','Mercado').products.map(x=>x.id),['2']);
 assert.deepEqual(selectCatalog(stores,items,'','Farmacia').products.map(x=>x.id),['3']);
 assert.equal(selectCatalog(stores,items,'leche','Farmacia').products.length,0);
});
test('academy allows only canonical YouTube videos, never arbitrary links',()=>{
 const id='aBcdEFgh_12';for(const u of [id,'https://youtu.be/'+id,'https://www.youtube.com/watch?v='+id,'https://youtube.com/shorts/'+id])assert.equal(videoId(u),id);
 for(const u of ['https://example.org/watch?v='+id,'https://youtube.com.evil.invalid/watch?v='+id,'javascript:alert(1)','http://youtu.be/'+id,'https://user@youtube.com/watch?v='+id,'https://youtu.be/short',''])assert.equal(videoId(u),null);
});
test('coverage converts map coordinates to closed GeoJSON and refuses malformed input',()=>{
 assert.deepEqual(polygon([[-12,-76],[-12.1,-76],[-12.1,-76.1]]),{type:'Polygon',coordinates:[[[-76,-12],[-76,-12.1],[-76.1,-12.1],[-76,-12]]]});
 for(const p of [null,[],[[1,2],[1,2],[2,4]],[[0,0],[1,2],[91,3]],[[0,0],[1,2],[NaN,3]]])assert.equal(polygon(p),null);
});
test('new pages are packaged only for the authorized role and link to existing portals',async()=>{
 const {includePage}=await import('../scripts/native-roles.mjs');
 const pages={'admin/capacitacion.html':'admin','admin/cobertura.html':'admin','restaurantes/capacitacion.html':'merchant','restaurantes/notificaciones.html':'merchant','repartidores/capacitacion.html':'rider','repartidores/notificaciones.html':'rider'};
 const prep=fs.readFileSync('scripts/prepare-mobile.mjs','utf8');
 for(const [p,role] of Object.entries(pages)){assert(fs.existsSync(p));assert(prep.includes('"'+p+'"'));for(const other of ['admin','merchant','rider','customer'])assert.equal(includePage(p,other),other===role);}
});
test('new SQL keeps pharmacy activation locked and coverage in drafts',()=>{
 const m=fs.readFileSync('supabase/migrations/20261218184051_merchant_verticals_and_inbox_qa.sql','utf8');
 assert.match(m,/new.status='active' and new.category in \('Farmacia','Botica'\)/);
 const c=fs.readFileSync('supabase/migrations/20261218184110_coverage_demand_drafts_qa.sql','utf8');
 assert.match(c,/d.customers>=5/);assert.match(c,/'manchay','Manchay \(sin cobertura\)',true/);assert(!c.includes('pe_quote_delivery_qa'));
 for(const p of ['pe-academy.js','pe-coverage.js','pe-application-inbox.js'])new Function(fs.readFileSync('assets/js/'+p,'utf8'));
});
test('results-program example never increases noneligible commission or charges per click',()=>{
 const {evaluate}=require('../assets/js/pe-performance-program.js');
 assert.deepEqual(evaluate({baselineCents:10000,salesCents:29999,eligibleCents:10000}),{hit:false,rateBps:1000,commissionCents:3000});
 assert.deepEqual(evaluate({baselineCents:10000,salesCents:30000,eligibleCents:10000}),{hit:true,rateBps:1500,commissionCents:3500});
 assert.equal(evaluate({baselineCents:0,salesCents:30000,eligibleCents:10000}),null);
 assert.equal(evaluate({baselineCents:10000,salesCents:10000,eligibleCents:20000}),null);
});
test('conditional approval preserves original merchant and rider gates',()=>{
 const s=fs.readFileSync('supabase/migrations/20261218184113_noncritical_followups_qa.sql','utf8');
 assert.match(s,/perform private\.pe_rider_review_qa\(p_id,true\)/);
 assert.match(s,/perform private\.pe_admin_merchant_review_qa\(p_id,'approve'/);
 assert.match(s,/auth\.jwt\(\)->>'aal'/);
 assert(!s.includes('set review_checks='));
});
test('application notifications use ordinary Android channel and independent queue, without unregistering work FCM',()=>{
 const channel=fs.readFileSync('scripts/native-channel.mjs','utf8'),edge=fs.readFileSync('supabase/functions/pe-fcm-qa/index.ts','utf8'),registration=fs.readFileSync('assets/js/native-application-push.js','utf8');
 assert.match(channel,/pe_application_notices_v1/);assert.match(channel,/USAGE_NOTIFICATION/);assert.match(channel,/USAGE_ALARM/);
 assert.match(edge,/priority:"NORMAL".*"pe_application_notices_v1"/);
 assert.match(edge,/x-pe-notice-probe/);assert.match(edge,/merchant_order/);assert.match(edge,/rider_offer/);
 assert(!registration.includes('plugin.unregister('));
 assert.match(registration,/pe_application_push_device_qa/);
 new Function(registration);
});

test('application notice tap uses the role inbox and never replaces an operational banner',async()=>{
 const vm=require('node:vm'),listeners={},nodes=new Map(),navigated=[],timers=new Map();let counter=0;
 function element(tag){return {tag,children:[],style:{},setAttribute(k,v){this[k]=v;},append(...children){this.children.push(...children);for(const c of children)if(c.id)nodes.set(c.id,c);},replaceChildren(...children){this.children=children;},remove(){nodes.delete(this.id);}};}
 const document={body:element('body'),createElement:element,getElementById:id=>nodes.get(id)||null};
 const push={async addListener(event,handler){listeners[event]=handler;return{async remove(){delete listeners[event];}};}};
 const storage=new Map();
 vm.runInNewContext(fs.readFileSync('assets/js/native-order-tap.js','utf8'),{window:{Capacitor:{isNativePlatform:()=>true,getPlatform:()=> 'android',Plugins:{PushNotifications:push}},addEventListener(){}},document,location:{pathname:'/restaurantes/portal.html',search:'',assign:p=>navigated.push(p)},sessionStorage:{getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v)},setTimeout(fn){timers.set(++counter,fn);return counter;},clearTimeout:id=>timers.delete(id)});
 await new Promise(setImmediate);
 const id='11111111-2222-3333-4444-555555555555',info={kind:'application_notice',role:'merchant',notice_id:id},work={kind:'merchant_order',order_id:id};
 listeners.pushNotificationReceived({data:info});assert.equal(nodes.get('pe-native-application-banner').role,'status');
 listeners.pushNotificationReceived({data:work});assert(!nodes.has('pe-native-application-banner'));assert.equal(nodes.get('pe-native-push-banner').role,'alert');
 listeners.pushNotificationReceived({data:info});assert(!nodes.has('pe-native-application-banner'));assert(nodes.has('pe-native-push-banner'));
 listeners.pushNotificationActionPerformed({notification:{data:info}});assert.equal(navigated.at(-1),'/restaurantes/notificaciones.html');
 listeners.pushNotificationActionPerformed({notification:{data:{...info,role:'rider'}}});assert.equal(navigated.at(-1),'/repartidores/notificaciones.html');
 listeners.pushNotificationActionPerformed({notification:{data:work}});assert.equal(navigated.at(-1),'/restaurantes/pedidos-qa.html?order='+id);
 listeners.pushNotificationActionPerformed({notification:{data:{...info,notice_id:'https://evil.invalid'}}});assert.equal(navigated.length,3);
});

test('informational push opt-in checks account, disable does not unregister Firebase',async()=>{
 const vm=require('node:vm');let current='user-a',registered=0;const events={},calls=[],storage=new Map(),fields={'application-push-panel':{hidden:true},'application-push-toggle':{},'application-push-status':{}};
 const plugin={async checkPermissions(){return{receive:'granted'};},async addListener(n,handler){events[n]=handler;return{async remove(){delete events[n];}};},async register(){registered++;await events.registration({value:'synthetic-token'});}};
 const db={auth:{async getUser(){return{data:{user:{id:current}}};}},async rpc(name,args){calls.push([name,args]);return name==='pe_merchant_application_qa'?{data:{review_status:'pending'}}:{data:true};}};
 await vm.runInNewContext(fs.readFileSync('assets/js/native-application-push.js','utf8'),{window:{Capacitor:{isNativePlatform:()=>true,getPlatform:()=> 'android',Plugins:{PushNotifications:plugin}},addEventListener(){}},document:{body:{dataset:{audience:'merchant'}},getElementById:id=>fields[id]},PEBackend:{client:()=>db},localStorage:{getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v)},setTimeout,clearTimeout});
 const button=fields['application-push-toggle'];assert.equal(fields['application-push-panel'].hidden,false);assert.equal(registered,0);assert.equal(button.textContent,'Activar avisos');
 current='user-b';await button.onclick();assert.equal(registered,1);assert.equal(calls.filter(x=>x[0]==='pe_application_push_device_qa').length,0);assert.match(fields['application-push-status'].textContent,/sesión cambió/);
 current='user-a';await button.onclick();assert.equal(registered,2);assert.equal(button.textContent,'Desactivar avisos');assert.equal(calls.at(-1)[1].p_token,'synthetic-token');
 await button.onclick();assert.equal(button.textContent,'Activar avisos');assert.equal(calls.at(-1)[1].p_disable,true);assert.equal(registered,2);
});
test('demand hides low counts, malformed data, excluded and unmapped zones',()=>{
 const {demand}=require('../assets/js/pe-coverage.js');
 const zone={boundary:{},orders_30d:25};
 for(const n of [null,0,4,'10',NaN,-5,5.1])assert.equal(demand({...zone,orders_30d:n}).label,'Datos insuficientes');
 assert.equal(demand({...zone,excluded:true}),null);assert.equal(demand({...zone,boundary:null}),null);
 assert.equal(new Set([5,20,50,100].map(n=>demand({...zone,orders_30d:n}).color)).size,4);
 assert.equal(demand(zone).label,'25 pedidos');
});
test('only pending evidence may be uploaded and only administrators review submitted photos',()=>{
 const {actions}=require('../assets/js/pe-evidence.js');
 for(const state of ['requested','observed']){
  assert.deepEqual(actions(state,false,true),['upload']);assert.deepEqual(actions(state,true,true),[]);
 }
 assert.deepEqual(actions('sent',true,true),['view','accept','observe']);
 for(const admin of [true,false]){
  assert.deepEqual(actions('accepted',admin,true),[]);assert.deepEqual(actions('sent',admin,false),[]);
 }
 assert.deepEqual(actions('sent',false,true),[]);
});
test('evidence rejects nonimages and oversize input before decoding',async()=>{
 const {compress}=require('../assets/js/pe-evidence.js');
 for(const file of [null,{type:'image/svg+xml',size:10},{type:'image/png',size:10485761}])await assert.rejects(compress(file),/Selecciona una foto/);
});
test('returns change qualification and cannot be applied against an unrelated group',()=>{
 const {scenario}=require('../assets/js/pe-performance-program.js');
 const base={baselineCents:10000,salesCents:30000,eligibleCents:10000};
 assert.equal(scenario(base).extra,500);
 assert.equal(scenario({...base,refundOther:1}).gap,1);
 assert.equal(scenario({...base,refundEligible:1}).extra,0);
 assert.equal(scenario({...base,refundOther:20001}),null);
 assert.equal(scenario({...base,refundEligible:10001}),null);
 assert.equal(scenario({...base,refundOther:-1}),null);
});
test('comparison periods include both dates and handle leap years and changes of year',()=>{
 const {comparable}=require('../assets/js/pe-performance-program.js');
 assert.deepEqual(comparable('2024-03-01','2024-03-02'),{start:'2024-02-28',end:'2024-02-29',days:2});
 assert.deepEqual(comparable('2027-01-01','2027-01-01'),{start:'2026-12-31',end:'2026-12-31',days:1});
 assert.equal(comparable('2026-02-29','2026-03-01'),null);
 assert.equal(comparable('2027-01-02','2027-01-01'),null);
});
test('QA SQL fixture is transaction-scoped and uses no existing admin session',()=>{
 const script=fs.readFileSync('supabase/tests/market_academy_coverage_qa.sql','utf8');
 assert.match(script,/^begin;/m);assert.match(script,/rollback;\s*$/);
 assert.match(script,/admin uuid:=gen_random_uuid/);
 assert.doesNotMatch(script,/select user_id into admin/i);
});
test('sales simulator initializes the actual form, resets and recalculates when a return changes',()=>{
 const fields={baseline:'100',sales:'300',eligible:'100',refundEligible:'0',refundOther:'0',start:'2026-12-10',end:'2026-12-15'};
 const form={elements:Object.fromEntries(Object.entries(fields).map(([k,value])=>[k,{value}]))},out={};
 require('node:vm').runInNewContext(fs.readFileSync('assets/js/pe-performance-program.js','utf8'),{window:{},document:{getElementById:id=>id==='performance-form'?form:out}});
 const submit=()=>form.onsubmit({preventDefault(){},currentTarget:form});
 submit();assert(out.textContent.includes('S/ 35.00'));assert(out.textContent.includes('04/12/2026 al 09/12/2026'));
 form.elements.refundEligible.value='1';form.oninput();assert.equal(out.textContent,'');submit();assert(out.textContent.includes('Meta no alcanzada'));assert(out.textContent.includes('Faltan S/ 1.00'));
});
