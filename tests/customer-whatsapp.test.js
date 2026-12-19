const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const sandbox={window:{},module:{exports:{}}};vm.runInNewContext(fs.readFileSync('assets/js/customer-whatsapp.js','utf8'),sandbox);const {number,valid}=sandbox.module.exports;
test('WhatsApp Perú valida el prefijo y los nueve dígitos',()=>{
 assert.equal(number('987 654 321','PE'),'+51987654321');
 assert.equal(number('+51 987-654-321','PE'),'+51987654321');
 for(const v of ['',null,'+51123456789','+5198765432','+519876543211','+5198765432a'])assert.equal(valid(v,'PE'),false);
 assert.throws(()=>number('912','PE'));
});
function load(){
 const d={body:{dataset:{authPage:'login'}}};
 const window={};vm.runInNewContext(fs.readFileSync('assets/js/customer-whatsapp.js','utf8'),{document:d,window});
 return {api:window.PEWhatsApp,d};
}
test('Una cuenta por correo se inicializa una vez y no sobrescribe las modificaciones de perfil',async()=>{
 const {api}=load();
 const user={user_metadata:{first_names:'Cliente',last_names:'Piloto',signup_whatsapp:'+51900000001',signup_country:'PE'}};
 let writes=0,saved={promotions:true};
 const db={rpc:async (n,a)=>{if(a){writes++;saved=a.p_data;}return {data:saved}}};
 await api.ensure(db,user);assert.equal(saved.whatsapp,'+51900000001');assert.equal(saved.promotions,true);
 saved.whatsapp='+51900000002';await api.ensure(db,user);assert.equal(writes,1);assert.equal(saved.whatsapp,'+51900000002');
});
test('Google y cuentas existentes con solo celular deben confirmar WhatsApp',async()=>{
 for(const saved of [{},{phone:'+51900000001',phone_country:'PE'}]){
  const {api,d}=load();d.createElement=tag=>{assert.equal(tag,'dialog');throw Error('prompt')};
  await assert.rejects(api.ensure({rpc:async()=>({data:saved})},{user_metadata:{full_name:'Cliente Piloto'}}),/prompt/);
 }
});
test('Correo requiere campo WhatsApp y el perfil admite un teléfono alternativo',()=>{
 assert.match(fs.readFileSync('clientes/registro.html','utf8'),/id="wa-number"[^>]*required/);
 assert.match(fs.readFileSync('clientes/perfil.html','utf8'),/id="different-phone"/);
});
