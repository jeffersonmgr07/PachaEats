import test from 'node:test';import assert from 'node:assert/strict';import {createHmac,randomUUID as id} from 'node:crypto';
import {reference,receive} from '../supabase/functions/pe-izipay-live/notification.mjs';
test('IPN simulada verificada con rechazo de firma y entorno incorrectos',async()=>{
 const rid=id(),password='fixture-only',shop='12345678';
 const data={shopId:shop,orderCycle:'CLOSED',orderStatus:'PAID',orderDetails:{orderId:reference(rid),mode:'PRODUCTION',orderCurrency:'PEN',orderTotalAmount:2690,orderEffectiveAmount:2690},transactions:[{status:'PAID',shopId:shop,currency:'PEN',amount:2690,uuid:id().replaceAll('-',''),paymentMethodType:'CARD'}]};
 function form(){
  const raw=JSON.stringify(data);
  return new URLSearchParams({'kr-answer':raw,'kr-hash-key':'password','kr-hash-algorithm':'sha256_hmac','kr-hash':createHmac('sha256',password).update(raw).digest('hex')}).toString();
 }
 const ctx={password,lookup:async()=>({id:rid,shop,cents:2690}),review:async()=>{},record:async()=>'credited'};
 assert.equal(await receive(form()+'&kr-answer=duplicate',ctx),'invalid');
 assert.equal(await receive(form(),{...ctx,password:'other'}),'invalid');
 data.orderDetails.mode='TEST';assert.equal(await receive(form(),ctx),'invalid');
 data.orderDetails.mode='PRODUCTION';data.transactions[0].paymentMethodType='YAPE';
 assert.equal(await receive(form(),ctx),'review');
 data.transactions[0].paymentMethodType='CARD';
 for(let i=0;i<2;i++)assert.equal(await receive(form(),ctx),'credited');
});
import vm from 'node:vm';
import fs from 'node:fs';
test('Solo Yape para clientes generales y recuperación sin repetir el pago',async()=>{
 let calls=0;
 const storage=new Map();
 const window={PECheckout:{busy:()=>false,pay:async()=>++calls,recover:async()=>null}};
 const localStorage={getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v),removeItem:k=>storage.delete(k)};
 const PEBackend={client:()=>({functions:{invoke:async(_,{body})=>({data:body.action==='config'?{enabled:false}:{state:'pending',request:body.request}})}})};
 vm.runInNewContext(fs.readFileSync('preview/assets/js/pe-card-live.js','utf8'),{window,localStorage,PEBackend});
 assert.equal(await window.PECheckout.pay({},'customer'),1);
 storage.set('pe.card.live.customer','existing');
 assert.equal((await window.PECheckout.recover('customer')).state,'pending');
 await assert.rejects(window.PECheckout.pay({},'customer'),/verificar/);
 assert.equal(calls,1);
});
