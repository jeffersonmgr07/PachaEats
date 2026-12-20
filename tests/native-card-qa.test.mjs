import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {readFileSync} from 'node:fs';
import {handle} from '../supabase/functions/pe-checkout-qa/checkout.mjs';
const id='12345678-1234-1234-1234-123456789012',pid='ORDTST123456789012';
const payload={p_business:id,p_address:id,p_request:id,p_expected:3190,p_lines:[{}]};
async function run({details={},expired=false,status='created',yape=false,native=true,fresh=false,enabled='1',owner=id,amount='31.90',live=false,action='checkout',clientToken='temporary'}={}){
 const env={PE_MP_QA_PUBLIC_KEY:'TEST-only-for-simulated-orders',PE_MP_QA_CUSTOMER_ID:id,PE_MP_QA_COLLECTOR_ID:'42',PE_MP_QA_ACCESS_TOKEN:'mock',SUPABASE_SERVICE_ROLE_KEY:'mock',PE_MP_NATIVE_QA:enabled};
 const req=new Request('https://example.org/pe-checkout-qa',{method:'POST',headers:{authorization:'Bearer mock'},body:JSON.stringify({...payload,action,reservation:id,native_card:native,yape_test:yape})});
 let linked=!fresh,posts=0,processed=0;
 const res=await handle(req,k=>env[k],async (url,opts)=>{
  if(url.endsWith('/user'))return Response.json({id});
  if(url.endsWith('resume')){assert.equal(JSON.parse(opts.body).p_owner,id);return Response.json(id);}
  if(url.endsWith('reserve'))return Response.json(id);
  if(url.endsWith('lookup')){
   if(JSON.parse(opts.body).p_provider===pid)linked=true;
   return Response.json({id,owner,expired,total_cents:3190,provider_id:linked?pid:null});
  }
  if(url.includes('/platforms/pci/yape/')){
    assert.equal(opts.headers.Authorization,undefined);
    assert.equal(JSON.parse(opts.body).phoneNumber,'111111111');
    return Response.json({id:'fixture',live_mode:false});
  }
  if(url.endsWith('/process')){
    assert.ok(linked);processed++;return Response.json({});
  }
  if(url.endsWith('/v1/orders')){
   posts++;
   assert.equal(opts.headers['X-Idempotency-Key'],id);
   const order=JSON.parse(opts.body);
   assert.equal(order.total_amount,'31.90');
   assert.equal(order.processing_mode,'manual');
   if(!yape)assert.equal(order.transactions,undefined);else assert.equal(order.transactions.payments[0].payment_method.id,'yape');
   return Response.json({...order,id:pid,user_id:42,country_code:'PER',currency:'PEN',status:'created',client_token:clientToken});
  }
  if(url.endsWith('settle'))return Response.json(id);
  if(url.endsWith('/me'))return Response.json({id:42,tags:['test_user'],site_id:'MPE'});
  if(url.endsWith(pid))return Response.json({id:pid,user_id:42,type:'online',processing_mode:'manual',external_reference:'pe-qa-'+id,live_mode:live,country_code:'PER',currency:'PEN',total_amount:amount,status,...details,client_token:clientToken,checkout_url:'https://www.mercadopago.com.pe/checkout/v1/redirect?order_id='+pid+'&pref_id=x'});
  throw Error('unexpected request');
 });
 assert.equal(processed,yape&&fresh?1:0);assert.equal(posts,fresh?1:0);assert.ok(linked);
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

for(const [status,state] of Object.entries({processing:'review',action_required:'review',canceled:'cancelled',failed:'declined',expired:'expired',created:'unpaid'})){
 test('restore '+status,async()=>{
 const data=await run({action:'resume',status});
 assert.equal(data.state,state);assert.equal(data.reservation,id);assert.equal(data.client_token,undefined);
 });
}
test('review → automatic check → confirmed without another checkout',async()=>{
 const nodes={},events={},storage=new Map(),states=['review','review','confirmed'];
 let redirected='',timer,requests=0;
 const PE={cart:[1]},document={querySelector:()=>true,getElementById:k=>nodes[k]??={style:{}},addEventListener(){}};
 const window={addEventListener:(e,fn)=>events[e]=fn,clearTimeout(){},setTimeout(fn){timer=fn},PEBackend:{client:()=>({functions:{invoke:async(_,opts)=>{
 assert.equal(opts.body.action,requests++?'verify':'resume');return {data:{qa_only:true,state:states.shift(),reservation:id,order_id:states.length?null:id}};
 }}})}};
 vm.runInNewContext(readFileSync(new URL('../assets/js/pe-checkout.js',import.meta.url),'utf8'),{window,PE,document,location:{assign:u=>redirected=u},PEOrders:{clearAttempt(){}},PEAddresses:{user:async()=>({id})},localStorage:{getItem:k=>storage.get(k),setItem:(k,v)=>storage.set(k,v),removeItem:k=>storage.delete(k)}});
 await window.PECheckout.verify(true);
 assert.equal(nodes['mp-payment'].hidden,true);assert.equal(nodes['confirm-order'].style.display,'none');
 await window.PECheckout.pay(payload,id);assert.equal(requests,1);
 await timer();assert.equal(redirected,'');await timer();
 assert.equal(redirected,'seguimiento-pedido.html?order='+id);assert.equal(storage.size,0);
});

test('QA Yape processes one bound order and never settles on a pending response',async()=>{
 const r=await run({yape:true,fresh:true,status:'processing'});
 assert.equal(r.state,'review');assert.equal(r.client_token,undefined);
});
test('Jijunas checkout: high_risk is terminal even after reservation expiry',async()=>{
 const details={status_detail:'failed',total_paid_amount:'0.00',transactions:{payments:[{amount:'31.90',reference_id:'123AB4CDE5',status:'failed',status_detail:'high_risk'}]}};
 const result=await run({action:'verify',status:'failed',expired:true,details});
 assert.equal(result.state,'declined');assert.equal(result.reason,'high_risk');assert.equal(result.order_id,undefined);
});
test('settle only matching, fully accredited, unexpired payments',async()=>{
 for(const [ref,paid,expired,state] of [['123AB4CDE5','31.90',false,'confirmed'],['12345','31.90',false,'confirmed'],['123AB4CDE5','31.90',true,'review'],['123AB4CDE5','0.00',false,'review'],['bad','31.90',false,'review']]){
  const details={status_detail:'accredited',total_paid_amount:paid,transactions:{payments:[{amount:'31.90',reference_id:ref,status:'processed',status_detail:'accredited'}]}};
  const result=await run({action:'verify',status:'processed',expired,details});
  assert.equal(result.state,state);assert.equal(!!result.order_id,state==='confirmed');
 }
});
