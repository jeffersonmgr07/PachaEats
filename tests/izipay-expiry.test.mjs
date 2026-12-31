import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';
import {classify,recheck} from '../supabase/functions/pe-izipay-live/recheck.mjs';
const shop='12345678',id=crypto.randomUUID(),orderId='pec-'+id.replaceAll('-','');
const row={id,shop,checked:new Date().toISOString()};
const ok={status:'SUCCESS',answer:{shopId:shop,orderId,transactions:[]}};
test('Only explicit empty transactions for this shop and reference release the form',()=>{
 assert.equal(classify(ok,shop,orderId),'empty');
 for(const patch of [{shopId:'different'},{orderId:'other'},{transactions:null},{transactions:[{status:'PAID'}]},{transactions:[{status:'PENDING'}]}]){
  assert.notEqual(classify({...ok,answer:{...ok.answer,...patch}},shop,orderId),'empty');
 }
 assert.notEqual(classify({...ok,status:'ERROR'},shop,orderId),'empty');
});
test('No provider call if too early, wrong owner, already paid or throttled',async()=>{
 let sent=false;
 await recheck({shop,rpc:async()=>null,send:()=>{sent=true}});
 assert.equal(sent,false);
});
test('Order lookup only, network failure remains blocked',async()=>{
 for(const offline of [true,false]){
  const rpc=async(name,v)=>name==='pe_card_recheck'?row:v.p_result;
  const send=async(url,init)=>{
   assert.ok(url.endsWith('/V4/Order/Get'));
   assert.deepEqual(JSON.parse(init.body),{orderId});
   if(offline)throw Error();
   return Response.json(ok);
  };
  assert.equal(await recheck({shop,rpc,send}),offline?'unavailable':'empty');
 }
});
test('A closed attempt clears only its owner, a pending attempt stays blocked',async()=>{
 const values=new Map([['pe.card.live.A','one'],['pe.card.live.B','two']]);
 const window={PECheckout:{busy:()=>false},PEOrders:{clearAttempt(){}}};
 const invoke=async(_,{body})=>({data:{request:body.request,state:body.account==='A'?'declined':'pending'}});
 vm.runInNewContext(readFileSync('preview/assets/js/pe-card-live.js','utf8'),{window,
  document:{getElementById:()=>({})},PEBackend:{client:()=>({functions:{invoke}})},
  localStorage:{getItem:k=>values.get(k),removeItem:k=>values.delete(k)}});
 assert.equal((await window.PECheckout.recover('A')).state,'expired');
 assert.equal(values.has('pe.card.live.A'),false);
 assert.equal((await window.PECheckout.recover('B')).state,'pending');
 assert.equal(values.get('pe.card.live.B'),'two');
});
test('Other users cannot inherit an open attempt, and an expired one allows a fresh choice',async()=>{
 const storage=new Map(),events=[];
 const window={PECheckout:{busy:()=>false,pay:async(cart,user)=>events.push(user)},PEOrders:{clearAttempt(){}}};
 let state='pending';
 const invoke=async(_,{body})=>({data:body.action==='config'?{enabled:false,open:body.account==='A'?'one':null}:{request:body.request,state}});
 vm.runInNewContext(readFileSync('preview/assets/js/pe-card-live.js','utf8'),{window,crypto,
  document:{getElementById:()=>({})},PEBackend:{client:()=>({functions:{invoke}})},
  localStorage:{getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v),removeItem:k=>storage.delete(k)}});
 await assert.rejects(window.PECheckout.pay({p_request:'one'},'A'),/verificar/);
 await window.PECheckout.pay({p_request:'two'},'B');
 assert.deepEqual(events,['B']);
 state='declined';
 await window.PECheckout.pay({p_request:'one'},'A');
 assert.deepEqual(events,['B','A']);
});
test('PSP_010 requires previous negative and matching paid control',async()=>{
 const control={id:crypto.randomUUID(),tx:'fixture',cents:300};
 for(const scenario of ['first','wrong','verified']){
  const rpc=async(name,v)=>name==='pe_card_recheck'?row:name==='pe_card_control'?(scenario==='first'?null:control):v.p_result;
  const send=async(url,init)=>{
   const ref=JSON.parse(init.body).orderId;
   return Response.json(ref===orderId?{status:'ERROR',answer:{errorCode:'PSP_010',errorMessage:'Transaction not found'}}:
    {status:'SUCCESS',answer:{orderId:ref,shopId:shop,transactions:[{status:'PAID',amount:300,currency:'PEN',uuid:scenario==='wrong'?'other':'fixture'}]}});
  };
  assert.equal((await recheck({shop,rpc,send}))==='empty',scenario==='verified');
 }
});
