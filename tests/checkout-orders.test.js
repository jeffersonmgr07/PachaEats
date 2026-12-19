const {test}=require('node:test'),assert=require('node:assert/strict');
const mod=import('../supabase/functions/pe-checkout-qa/checkout.mjs');
const id='c80a0494-925a-4b5c-852d-6659e51b6d2e',provider='ORDTST01234567890123456789012345';
const env={SUPABASE_URL:'https://api.example.org',SUPABASE_SERVICE_ROLE_KEY:'mock-server',SUPABASE_ANON_KEY:'anon',PE_MP_QA_CUSTOMER_ID:id,PE_MP_QA_COLLECTOR_ID:'123',PE_MP_QA_ACCESS_TOKEN:'fake',PE_MP_QA_WEBHOOK_SECRET:'synthetic'};
const url='https://www.mercadopago.com.pe/checkout/v1/redirect?order_id='+provider+'&pref_id=keep-this';
const order={id:provider,user_id:'123',type:'online',currency:'PEN',country_code:'PER',processing_mode:'manual',total_amount:'26.00',external_reference:'pe-qa-'+id,status:'processed',status_detail:'accredited',total_paid_amount:'26.00',transactions:{payments:[{status:'processed',status_detail:'accredited',amount:'26',reference_id:'12345'}]}};
function hook(ts,secret='synthetic',signedId=provider.toLowerCase()){
 const sig=require('node:crypto').createHmac('sha256',secret).update('id:'+signedId+';request-id:request;ts:'+ts+';').digest('hex');
 return new Request('https://example.org/webhook?data.id='+provider,{method:'POST',headers:{'x-request-id':'request','x-signature':'ts='+ts+',v1='+sig},body:'{"status":"approved"}'});
}
async function flow({event,lookupError,change={},create=false,wrongUser=false}={}){
 const {handle}=await mod;
 let settled=0,bind=0;
 const req=event||new Request('https://example.org/pay',{method:'POST',headers:{Authorization:'Bearer test'},body:JSON.stringify(create?{action:'checkout',p_business:id,p_address:id,p_request:id,p_expected:2600,p_lines:[]}:{action:'verify',reservation:id})});
 const send=async(path,opt)=>{
  const result=v=>Response.json(v);
  if(path.endsWith('/user'))return result({id:wrongUser?'other':id});
  if(path.endsWith('/users/me'))return result({tags:['test_user'],id:123,site_id:'MPE'});
  if(path.endsWith('_reserve')){assert.equal(opt.headers.Authorization,'Bearer test');return result(id);}
  if(path.endsWith('_lookup')){
   if(lookupError)return Response.json({code:lookupError},{status:400});
   if(JSON.parse(opt.body).p_provider)bind++;
   return result({id,provider_id:create?null:provider,owner:id,total_cents:2600});
  }
  if(path.endsWith('/v1/orders')){
   assert.equal(opt.headers['X-Idempotency-Key'],id);
   return result({...order,status:'created',checkout_url:url,...change});
  }
  if(path.endsWith('/v1/orders/'+provider))return result({...order,...change});
  if(path.endsWith('_settle')){settled++;return result('internal-order');}
  throw Error('unexpected');
 };
 const res=await handle(req,k=>env[k],send);
 return {...await res.json(),settled,bind};
}
test('Checkout retains full redirect and does not dispatch on creation',async()=>{
 const r=await flow({create:true});
 assert.equal(r.url,url);assert.equal(r.bind,1);assert.equal(r.settled,0);
 assert.equal((await flow({create:true,change:{checkout_url:url.split('&')[0]}})).state,'invalid_redirect');
});
test('Manual check requires credited provider data',async()=>{
 assert.equal((await flow()).settled,1);
 for(const change of [{status:'pending'},{status_detail:'review'},{total_amount:'1.00'},{transactions:{payments:[]}},{total_refunded_amount:'1.00'},{user_id:'321'},{live_mode:true}])assert.equal((await flow({change})).settled,0);
 assert.equal((await flow({wrongUser:true})).settled,0);
});
test('Webhook checks signature and age and fetches order regardless of body',async()=>{
 const ts=Math.floor(Date.now()/1000);
 assert.equal((await flow({event:hook(ts)})).settled,1);
 assert.equal((await flow({event:hook(ts,'synthetic',provider)})).settled,1);
 assert.equal((await flow({event:hook(ts,'synthetic',provider+'1')})).state,'signature_required');
 assert.equal((await flow({event:hook(ts-800)})).state,'signature_required');
 assert.equal((await flow({event:hook(ts,'wrong')})).state,'signature_required');
 assert.equal((await flow({event:hook(ts),change:{status:'pending'}})).settled,0);
});
function cartFixture(){
 const vm=require('node:vm'),fs=require('node:fs');
 const saved=new Map(),nodes={},queue=[],navigated=[],requests=[];
 const ctx={URL,window:{addEventListener(){}},location:{assign:v=>navigated.push(v)},
  document:{getElementById:k=>nodes[k]??={},addEventListener(){}},
  PE:{cart:[{id:'meal'}],saveCart(){}},PEAddresses:{user:async()=>({id})},PEOrders:{clearAttempt(){}},
  localStorage:{getItem:k=>saved.get(k),setItem:(k,v)=>saved.set(k,v),removeItem:k=>saved.delete(k)}};
 ctx.window.PEBackend={client:()=>({functions:{invoke:async(name,{body})=>{
  requests.push(body);const data=queue.shift();if(!data)throw Error('offline');return {data:{qa_only:true,...data}};
 }}})};
 vm.runInNewContext(fs.readFileSync('assets/js/pe-checkout.js','utf8'),ctx);
 return {ctx,navigated,requests,queue,saved,checkout:ctx.window.PECheckout};
}
test('Resume after browser redirect and connection loss keeps the basket until server confirmation',async()=>{
 const {checkout,queue,ctx,saved,navigated}=cartFixture();
 queue.push({state:'ready',reservation:id,url});
 await checkout.pay({p_request:id},id);
 assert.equal(navigated[0],url);
 await checkout.verify();
 assert.equal(ctx.PE.cart.length,1);assert.equal(saved.size,1);
 queue.push({state:'pending'},{state:'confirmed',order_id:'internal-order'});
 await checkout.verify();assert.equal(ctx.PE.cart.length,1);
 await checkout.verify();assert.equal(ctx.PE.cart.length,0);
 assert.equal(navigated[1],'seguimiento-pedido.html?order=internal-order');assert.equal(saved.size,0);
});
test('Retry reuses the original request and confirmation preserves a different basket',async()=>{
 const {checkout,queue,ctx,requests}=cartFixture();
 queue.push({state:'ready',reservation:id,url},{state:'ready',reservation:id,url});
 await checkout.pay({p_request:id},id);await checkout.pay({p_request:'new'},id);
 assert.equal(requests[1].p_request,id);
 ctx.PE.cart=[{id:'new'}];
 await assert.rejects(checkout.pay({},id),/anterior/);
 queue.push({state:'confirmed',order_id:'internal-order'});
 await checkout.verify();assert.equal(ctx.PE.cart[0].id,'new');
});
test('Authenticated external simulations never dispatch. Transient lookup failures stay retryable',async()=>{
 const ts=Math.floor(Date.now()/1000);
 const outside=await flow({event:hook(ts),lookupError:'P0002'});
 assert.equal(outside.state,'unlinked_test_order');assert.equal(outside.settled,0);
 assert.equal((await flow({event:hook(ts),lookupError:'08006'})).state,'retry');
 assert.equal((await flow({event:hook(ts,'bad'),lookupError:'P0002'})).state,'signature_required');
});
test('Pilot refuses a new destination during payment and removes pending state on confirmed retry',async()=>{
 const {checkout,queue,saved,requests}=cartFixture();
 queue.push({state:'ready',reservation:id,url},{state:'confirmed',order_id:'order'});
 await checkout.pay({p_request:id,p_address:'first'},id);
 await assert.rejects(checkout.pay({p_request:id,p_address:'second'},id),/anterior/);
 assert.equal(requests.length,1);
 assert.equal(await checkout.pay({p_request:id,p_address:'first'},id),'order');
 assert.equal(saved.size,0);
});
test('Android opens the exact test link in the external browser and forbids ambiguous identifiers',async()=>{
 const {checkout,ctx,queue,navigated}=cartFixture();
 ctx.window.Capacitor={isNativePlatform:()=>true,Plugins:{SocialAuth:{openCheckout:({url})=>navigated.push(url)}}};
 queue.push({state:'ready',reservation:id,url},{state:'ready',reservation:id,url:url+'&order_id=x'});
 await checkout.pay({p_request:id},id);
 await assert.rejects(checkout.pay({p_request:id},id),/inválido/);
 assert.deepEqual(navigated,[url]);
});
