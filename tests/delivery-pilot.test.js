const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const read=p=>fs.readFileSync(p,'utf8'),js=n=>read('assets/js/'+n+'.js');
const sql=read('supabase/migrations/20261219185000_pilot_delivery_review.sql');
test('1 application notices automatically follow Android permission, without a manual toggle',async()=>{
 assert.doesNotMatch(read('repartidores/notificaciones.html'),/application-push-panel/);
 for(const granted of [false,true]){
  let count=0;const events={};
  const plugin={async checkPermissions(){return{receive:granted?'granted':'denied'}},async addListener(n,f){events[n]=f},async register(){await events.registration({value:'mock'})}};
  const db={auth:{async getUser(){return {data:{user:{id:'a'}}}}},async rpc(name,args){assert.equal(args.p_role,'rider');count++;return{data:true}}};
  await vm.runInNewContext(js('native-application-push'),{window:{Capacitor:{isNativePlatform:()=>true,getPlatform:()=> 'android',Plugins:{PushNotifications:plugin}},addEventListener(){}},document:{getElementById:()=>null,addEventListener(){},body:{dataset:{audience:'rider'}}},localStorage:{setItem(){}},PEBackend:{client:()=>db},setTimeout,clearTimeout});
  assert.equal(count,+granted);
 }
});
test('2 registration has names and conditional credentials',()=>{
 const page=read('repartidores/portal.html');for(const f of ['surname','identityFile','licenseFile','soatFile'])assert.ok(page.includes('name="'+f+'"'));
 assert.doesNotMatch(page,/value="walk"/);assert.match(js('rider-portal'),/if\(R.needsPlate\(vehicle\)\)files.push/);
});
test('3 no global switch override',()=>assert.doesNotMatch(read('assets/css/pacha-select.css'),/role=switch/));
test('4 document header is sticky and keyboard aware',()=>{assert.match(js('pe-evidence'),/visualViewport/);assert.match(read('assets/css/pilot-ui.css'),/pe-doc-head.*position:sticky/)});
test('5 manual safety and plate checks do not require extra documents',()=>{assert.match(sql,/subject in \('Licencia de conducir','SOAT'\)/);assert.doesNotMatch(sql,/"ownership":true|"background":true/);assert.match(sql,/"safety":true/)});
test('6 document feedback includes subject and note',()=>{assert.match(sql,/Documento en revisión/);assert.match(js('pilot-ui'),/reason.join/)});
test('7 connecting only until native availability',()=>assert.match(js('rider-presence'),/nativeRunning\?\(p.online\?'online':'connecting'/));
test('8 customer location supports native, retry and manual map',()=>{assert.match(js('customer-addresses'),/attempt<2/);assert.match(read('scripts/native-platform.mjs'),/customer'\)configureMerchantLocation/)});
test('9 no permanent minimum indicator and no delivery in warning',()=>{assert.doesNotMatch(read('checkout.html'),/cart-minimum/);assert.match(js('app'),/minimum\(PEBasket.summary.*?\.cents\)/)});
test('10 telephone update bound to owner and active delivery',()=>{assert.match(sql,/customer_id=u and coalesce.*pickup.*delivered.*for update/);assert.doesNotMatch(sql,/update private.pe_customer_details/)});
