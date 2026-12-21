const test=require('node:test'),assert=require('node:assert/strict');
const {target,destination}=require('../assets/js/active-contact.js');
test('recojo separado de reparto',()=>{
 const order={pickup_local:true,status:'ready'};
 assert.equal(target('rider',order),null);
 assert.equal(target('merchant',order),'customer');
 assert.equal(target('customer',order),'merchant');
});
test('solo participantes de una etapa vigente',()=>{
 for(const status of ['delivered','cancelled','rejected','picked_up']){
  for(const role of ['merchant','customer','rider'])assert.equal(target(role,{status,fulfillment:'platform',rider_assigned:true}),null);
 }
 const ready={status:'ready',fulfillment:'platform',rider_assigned:true};
 assert.equal(target('merchant',ready),'rider');
 assert.equal(target('customer',ready),null);
 assert.equal(target('customer',{...ready,status:'on_the_way'}),'rider');
 assert.equal(target('rider',{...ready,status:'on_the_way'}),'customer');
});
test('enlaces seguros con mensaje editable',()=>{
 const code='PE-1234ABCD',phone='+51900000001';
 assert.equal(destination('call',phone,code),'tel:'+phone);
 assert(new URL(destination('whatsapp',phone,code)).searchParams.get('text').includes(code));
 assert.throws(()=>destination('call','1234',code));
 assert.throws(()=>destination('whatsapp',phone,'<script>'));
});
