import test from 'node:test';
import assert from 'node:assert/strict';
import {gateway,createPayment,validateCart,settings,paidReference} from './providers.mjs';
import {tokenizeYape} from './checkout.mjs';
const grant={customer:'a',business:'b',productIds:['one','two'],expires:100};
const line={id:'one',qty:1,unit_cents:300,line_cents:300,options:[]};
const row={id:'00000000-0000-4000-8000-000000000001',customer:'a',business:'b',state:'claimed',service:'pickup',shipping:0,cents:300,lines:[line],method:'yape',email:'a@example.org',providerId:'ORD1'};
const cfg={shop:'12345678',seller:'999',access:'example',password:'example'};
test('restricted pickup',()=>{
  assert.ok(validateCart(row,grant,1));
  for(const change of [{customer:'x'},{business:'z'},{service:'delivery'},{shipping:1},{lines:[{...line,id:'x'}]}])
    assert.equal(validateCart({...row,...change},grant,1),false);
  assert.equal(validateCart(row,grant,101),false);
  assert.equal(validateCart({...row,cents:2000,lines:[{line_cents:2000}]},null),true);
});
test('no fallback or test secrets',()=>{
  assert.throws(()=>gateway('other'));
  assert.throws(()=>settings(()=>undefined));
  assert.throws(()=>settings(()=> 'testpassword_example'));
  assert.equal(gateway('card'),'izipay');
  assert.equal(gateway('yape'),'mercadopago');
});
test('token only and stable reference',async()=>{
  const field={value:'123456'};
  const data=await tokenizeYape({yape:()=>({create:async()=>({id:'opaque'})})},'900000001',field);
  const r=createPayment(row,cfg,data);
  assert.equal(field.value,'');
  assert.equal(r.headers['X-Idempotency-Key'],row.id);
  assert.equal(r.body.total_amount,'3.00');
  assert.equal(JSON.stringify(r.body).includes('123456'),false);
  assert.equal(createPayment({...row,method:'card'},cfg).body.amount,300);
});
test('Yape requires authenticated production evidence',()=>{
  const t={id:'PAY1',payment_method:{id:'yape'},amount:'3.00',paid_amount:'3.00',status:'processed',status_detail:'accredited'};
  const o={id:'ORD1',live_mode:true,user_id:'999',currency:'PEN',external_reference:row.id,total_amount:'3.00',total_paid_amount:'3.00',status:'processed',status_detail:'accredited',transactions:{payments:[t]}};
  assert.equal(paidReference(row,cfg,o),'mercadopago:PAY1');
  for(const change of [{live_mode:false},{id:'ORD2'},{currency:'USD'},{user_id:'1'},{status:'pending'},{total_paid_amount:'2.99'},{transactions:{payments:[t,t]}}])
    assert.equal(paidReference(row,cfg,{...o,...change}),null);
});
test('card rejects test and partial results',()=>{
  const card={...row,method:'card'};
  const d={mode:'PRODUCTION',orderId:row.id.replaceAll('-',''),orderCurrency:'PEN',orderTotalAmount:300,orderEffectiveAmount:300};
  const t={uuid:'a'.repeat(32),shopId:cfg.shop,paymentMethodType:'CARD',amount:300,currency:'PEN',status:'PAID'};
  const o={orderDetails:d,shopId:cfg.shop,orderCycle:'CLOSED',orderStatus:'PAID',transactions:[t]};
  assert.ok(paidReference(card,cfg,o));
  for(const change of [{mode:'TEST'},{orderId:'other'},{orderEffectiveAmount:299}])
    assert.equal(paidReference(card,cfg,{...o,orderDetails:{...d,...change}}),null);
});
import {startOnce} from './providers.mjs';
test('a timeout followed by a change of method cannot initiate another charge',async()=>{
  let calls=0, existing=null;
  const claim=async r=>{
    if(existing)return {...existing,start:false};
    return existing={id:row.id,method:r.method,state:'claimed',start:true};
  };
  const send=async()=>{calls++;throw Error('timeout')};
  const access={...grant,expires:Date.now()+10000};
  await assert.rejects(startOnce(row,access,cfg,{phone:'900000001',token:'opaque'},claim,send),/timeout/);
  const resumed=await startOnce({...row,method:'card'},access,cfg,{},claim,send);
  assert.equal(resumed.start,false);
  assert.equal(resumed.reservation.method,'yape');
  assert.equal(calls,1);
});
