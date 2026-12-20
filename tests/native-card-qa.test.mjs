import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {readFileSync} from 'node:fs';
import {handle} from '../supabase/functions/pe-checkout-qa/checkout.mjs';
const id='12345678-1234-1234-1234-123456789012',pid='ORDTST123456789012';
const payload={p_business:id,p_address:id,p_request:id,p_expected:3190,p_lines:[{}]};
async function run({native=true,fresh=false,enabled='1',owner=id,amount='31.90',live=false,action='checkout',clientToken='temporary'}={}){
 const env={PE_MP_QA_PUBLIC_KEY:'TEST-only-for-simulated-orders',PE_MP_QA_CUSTOMER_ID:id,PE_MP_QA_COLLECTOR_ID:'42',PE_MP_QA_ACCESS_TOKEN:'mock',SUPABASE_SERVICE_ROLE_KEY:'mock',PE_MP_NATIVE_QA:enabled};
 const req=new Request('https://example.org/pe-checkout-qa',{method:'POST',headers:{authorization:'Bearer mock'},body:JSON.stringify({...payload,action,reservation:id,native_card:native})});
 let linked=!fresh,posts=0;
 const res=await handle(req,k=>env[k],async (url,opts)=>{
  if(url.endsWith('/user'))return Response.json({id});
  if(url.endsWith('reserve'))return Response.json(id);
  if(url.endsWith('lookup')){
   if(JSON.parse(opts.body).p_provider===pid)linked=true;
   return Response.json({id,owner,total_cents:3190,provider_id:linked?pid:null});
  }
  if(url.endsWith('/v1/orders')){
   posts++;
   assert.equal(opts.headers['X-Idempotency-Key'],id);
   const order=JSON.parse(opts.body);
   assert.equal(order.total_amount,'31.90');
   assert.equal(order.processing_mode,'manual');
   assert.equal(order.transactions,undefined);
   return Response.json({...order,id:pid,user_id:42,country_code:'PER',currency:'PEN',status:'created',client_token:clientToken});
  }
  if(url.endsWith('/me'))return Response.json({id:42,tags:['test_user'],site_id:'MPE'});
  if(url.endsWith(pid))return Response.json({id:pid,user_id:42,type:'online',processing_mode:'manual',external_reference:'pe-qa-'+id,live_mode:live,country_code:'PER',currency:'PEN',total_amount:amount,status:'created',client_token:clientToken,checkout_url:'https://www.mercadopago.com.pe/checkout/v1/redirect?order_id='+pid+'&pref_id=x'});
  throw Error('unexpected request');
 });
 assert.equal(posts,fresh?1:0);assert.ok(linked);
 return res.json();
}
test('only matching QA checkout receives the SDK token',async()=>{
 assert.equal((await run()).state,'card_ready');
 for(const [args,state] of [[{enabled:'0'},'native_disabled'],[{native:false},'ready'],[{action:'verify'},'unpaid'],[{owner:'bad'},'owner_mismatch'],[{amount:'1.00'},'order_mismatch'],[{live:true},'order_mismatch'],[{clientToken:null},'card_unavailable']]){
  const r=await run(args);assert.equal(r.state,state);assert.equal(r.client_token,undefined);
 }
});
for(const state of ['verify','cancelled','error'])test('SDK '+state+' cannot settle or clear cart',async()=>{
 let stored='',verified=0;
 const panel={},PE={cart:[1]};
 const cap={getPlatform:()=>'android',isPluginAvailable:()=>true,Plugins:{PachaCard:{pay:async()=>({state})}}};
 const window={Capacitor:cap,addEventListener(){},PEBackend:{client:()=>({functions:{invoke:async(_,opts)=>{
  if(opts.body.action==='verify'){verified++;return {data:{qa_only:true,state:'pending'}}}
  assert.equal(opts.body.native_card,true);return {data:await run()};
 }}})}};
 vm.runInNewContext(readFileSync(new URL('../assets/js/pe-checkout.js',import.meta.url),'utf8'),{window,PE,PEAddresses:{user:async()=>({id})},document:{getElementById:()=>panel,addEventListener(){}},localStorage:{getItem:()=>stored,setItem:(_,v)=>stored=v}});
 await window.PECheckout.pay(payload,id);
 assert.equal(verified,1);assert.deepEqual(PE.cart,[1]);assert.ok(stored&&!stored.includes('temporary'));
});

test('new QA checkout binds one manual order with the reserved amount',async()=>{
 const response=await run({fresh:true});
 assert.equal(response.provider_id,pid);assert.equal(response.total_cents,3190);
 assert.deepEqual(Object.keys(response).sort(),['client_token','provider_id','public_key','qa_only','reservation','state','total_cents']);
});
test('unauthenticated request never reaches provider',async()=>{
 const req=new Request('https://example.org/pe-checkout-qa',{method:'POST'});
 const res=await handle(req,k=>({PE_MP_QA_CUSTOMER_ID:id,PE_MP_QA_COLLECTOR_ID:'42',PE_MP_QA_ACCESS_TOKEN:'mock',SUPABASE_SERVICE_ROLE_KEY:'mock'})[k],async()=>assert.fail());
 assert.equal(res.status,401);
});

for(const installed of [true,false])test('Checkout Pro redirect only for legacy builds, plugin='+installed,async()=>{
 let opened=0;
 const panel={},PE={cart:[1]};
 const cap={getPlatform:()=>'android',isNativePlatform:()=>true,isPluginAvailable:()=>installed,Plugins:{SocialAuth:{openCheckout:async()=>{opened++}}}};
 const window={Capacitor:cap,addEventListener(){},PEBackend:{client:()=>({functions:{invoke:async()=>({data:await run({native:false})})}})}};
 vm.runInNewContext(readFileSync(new URL('../assets/js/pe-checkout.js',import.meta.url),'utf8'),{window,URL,PE,document:{getElementById:()=>panel,addEventListener(){}},localStorage:{getItem:()=>null,setItem(){}}});
 await window.PECheckout.pay(payload,id);
 assert.equal(opened,installed?0:1);
 assert.deepEqual(PE.cart,[1]);
});

