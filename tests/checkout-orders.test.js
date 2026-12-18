const {test}=require('node:test'),assert=require('node:assert/strict');
const mod=import('../supabase/functions/pe-checkout-qa/checkout.mjs');
const id='c80a0494-925a-4b5c-852d-6659e51b6d2e',provider='ORDTST01234567890123456789012345';
const env={SUPABASE_URL:'https://api.example.org',SUPABASE_SERVICE_ROLE_KEY:'mock-server',SUPABASE_ANON_KEY:'anon',PE_MP_QA_CUSTOMER_ID:id,PE_MP_QA_COLLECTOR_ID:'123',PE_MP_QA_ACCESS_TOKEN:'fake',PE_MP_QA_WEBHOOK_SECRET:'synthetic'};
const url='https://www.mercadopago.com.pe/checkout/v1/redirect?order_id='+provider+'&pref_id=keep-this';
const order={id:provider,user_id:'123',type:'online',currency:'PEN',country_code:'PER',processing_mode:'manual',total_amount:'26.00',external_reference:'pe-qa-'+id,status:'processed',status_detail:'accredited',total_paid_amount:'26.00',transactions:{payments:[{status:'processed',status_detail:'accredited',amount:'26',reference_id:'12345'}]}};
function hook(ts,secret='synthetic'){
 const sig=require('node:crypto').createHmac('sha256',secret).update('id:'+provider.toLowerCase()+';request-id:request;ts:'+ts+';').digest('hex');
 return new Request('https://example.org/webhook?data.id='+provider,{method:'POST',headers:{'x-request-id':'request','x-signature':'ts='+ts+',v1='+sig},body:'{"status":"approved"}'});
}
async function flow({event,change={},create=false,wrongUser=false}={}){
 const {handle}=await mod;
 let settled=0,bind=0;
 const req=event||new Request('https://example.org/pay',{method:'POST',headers:{Authorization:'Bearer test'},body:JSON.stringify(create?{action:'checkout',p_business:id,p_address:id,p_request:id,p_expected:2600,p_lines:[]}:{action:'verify',reservation:id})});
 const send=async(path,opt)=>{
  const result=v=>Response.json(v);
  if(path.endsWith('/user'))return result({id:wrongUser?'other':id});
  if(path.endsWith('/users/me'))return result({tags:['test_user'],id:123,site_id:'MPE'});
  if(path.endsWith('_reserve')){assert.equal(opt.headers.Authorization,'Bearer test');return result(id);}
  if(path.endsWith('_lookup')){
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
 assert.equal((await flow({event:hook(ts-800)})).state,'signature_required');
 assert.equal((await flow({event:hook(ts,'wrong')})).state,'signature_required');
 assert.equal((await flow({event:hook(ts),change:{status:'pending'}})).settled,0);
});
