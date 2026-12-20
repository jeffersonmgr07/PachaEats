import assert from 'node:assert/strict';
import {test} from 'node:test';
import {config,signature,parseNotification,paidTransaction} from './izipay.mjs';
const secret='testpassword_12345678901234567890', shop='12345678';
const payment={shopId:shop,orderCycle:'CLOSED',orderStatus:'PAID',orderDetails:{mode:'TEST',orderId:'pe-izi-qa-'+'a'.repeat(32),orderCurrency:'PEN',orderTotalAmount:2500,orderEffectiveAmount:2500},transactions:[{shopId:shop,amount:2500,currency:'PEN',status:'PAID',uuid:'b'.repeat(32),paymentMethodType:'CARD'}]};
test('disabled and production credentials denied',()=>{
 const vars={PE_IZI_QA_ENABLED:'1',PE_IZI_QA_SHOP_ID:shop,PE_IZI_QA_API_PASSWORD:secret,PE_IZI_QA_PUBLIC_KEY:shop+':testpublickey_example',PE_MP_QA_CUSTOMER_ID:'00000000-0000-0000-0000-000000000001'};
 assert.ok(config(k=>vars[k]));
 assert.equal(config(k=>k==='PE_IZI_QA_API_PASSWORD'?'productionpassword_bad':vars[k]),null);
 assert.equal(config(k=>k==='PE_IZI_QA_ENABLED'?'0':vars[k]),null);
});
test('signed notification and tampered data',async()=>{
 const raw=JSON.stringify(payment);const hash=await signature(raw,secret);
 const params=new URLSearchParams({'kr-answer':raw,'kr-hash':hash,'kr-hash-key':'password','kr-hash-algorithm':'sha256_hmac'});
 assert.deepEqual(await parseNotification(params.toString(),secret),payment);
 params.set('kr-answer',raw.replace('2500','2501'));
 assert.equal(await parseNotification(params.toString(),secret),null);
 params.set('kr-answer',raw); params.append('kr-answer',raw);
 assert.equal(await parseNotification(params.toString(),secret),null);
});
test('reject real, wrong shop/currency/amount, incomplete and duplicate transactions',()=>{
 assert.equal(paidTransaction(payment,shop).method,'CARD');
 for(const patch of [{mode:'PRODUCTION'},{orderCurrency:'USD'},{orderEffectiveAmount:2499},{orderId:'real-order'}]){
  assert.equal(paidTransaction({...payment,orderDetails:{...payment.orderDetails,...patch}},shop),null);
 }
 assert.equal(paidTransaction(payment,'87654321'),null);
 assert.equal(paidTransaction({...payment,orderStatus:'UNPAID'},shop),null);
 assert.equal(paidTransaction({...payment,transactions:[...payment.transactions,...payment.transactions]},shop),null);
});

test('cart amount must be server reserved and exact',()=>{
 const p=structuredClone(payment);p.orderDetails.orderId='pe-izi-cart-'+'a'.repeat(32);p.orderDetails.orderTotalAmount=3290;p.orderDetails.orderEffectiveAmount=3290;p.transactions[0].amount=3290;
 const cart=/^pe-izi-cart-[a-f0-9]{32}$/;
 assert.ok(paidTransaction(p,shop,3290,cart));
 assert.equal(paidTransaction(p,shop,3291,cart),null);
 assert.equal(paidTransaction(p,shop,NaN,cart),null);
 assert.equal(paidTransaction(p,shop),null);
 p.transactions[0].amount=3289;assert.equal(paidTransaction(p,shop,3290,cart),null);
});
