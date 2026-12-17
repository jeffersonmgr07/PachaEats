const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const read=x=>fs.readFileSync(x,'utf8');
test('separate registration screens offer social access on both forms',()=>{
 for(const [html,js] of [['restaurantes/portal.html','assets/js/merchant.js'],['repartidores/login.html','assets/js/rider-login.js']]){
  assert.match(read(html),/id="register-form"/);assert.match(read(html),/Volver/);assert.match(read(js),/PESocialAuth\?\.mount\(/);assert.equal((read(js).match(/PESocialAuth\?\.mount\(/g)||[]).length,2);
 }
 assert.match(read('assets/js/pe-config.js'),/socialMicrosoftEnabled: false/);
});
test('cashback stays in profile with paginated read-only history',()=>{
 const h=read('clientes/perfil.html');assert.match(h,/id="cashback-dialog"/);assert.match(h,/id="profile-cashback"/);assert.doesNotMatch(read('seguimiento-pedido.html'),/customer-cashback/);
 assert.match(read('assets/js/customer-cashback.js'),/pe_customer_cashback_history_qa/);
 assert.match(read('supabase/migrations/20261217041842_customer_cashback_history_qa.sql'),/customer_id=u and status='delivered'/);
});
test('CSV export uses Android document picker and no copying-only button',()=>{
 assert.doesNotMatch(read('restaurantes/portal.html'),/id="csv-copy"/);assert.match(read('assets/js/merchant.js'),/native.saveCsv/);assert.match(read('native/android/merchant/TemplateDownloadPlugin.java'),/ACTION_CREATE_DOCUMENT/);
 assert.match(read('scripts/native-merchant-location.mjs'),/registerPlugin\(TemplateDownloadPlugin.class\)/);
});
test('notification channels and backend agree, with old preferences respected',async()=>{
 const {channels}=await import('../scripts/native-channel.mjs');const f=read('supabase/functions/pe-fcm-qa/index.ts');
 for(const id of Object.values(channels))assert.ok(f.includes(id));assert.match(read('scripts/native-channel.mjs'),/old\.shouldVibrate/);
});
