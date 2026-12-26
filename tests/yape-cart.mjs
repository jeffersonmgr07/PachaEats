import {test} from 'node:test';
import assert from 'node:assert/strict';
import {handle} from '../supabase/functions/pe-yape-cart/orders.mjs';
const uuid='11111111-1111-4111-8111-111111111111',provider='ORDPEABCDEFGHIJKLM';
const env=k=>({SUPABASE_URL:'https://example.invalid',PE_MP_PROD_ACCESS_TOKEN:'APP_USR-mock',PE_MP_PROD_COLLECTOR_ID:'42',PE_MP_PROD_PUBLIC_KEY:'APP_USR-mock',PE_MP_PROD_WEBHOOK_SECRET:'mock',SUPABASE_SERVICE_ROLE_KEY:'server'})[k];
async function run(change={},cents=2940,cart={},expected=2940){
 const amount=(expected/100).toFixed(2);
 const calls=[],posts=[];
 const send=async(url,opts)=>{
  const body=opts.body&&JSON.parse(opts.body),key=url.split('/').pop();
  calls.push(key);
  if(key==='user')return Response.json({email:'example@example.invalid',email_confirmed_at:'now',id:uuid});
  if(key==='pe_cart_quote'){
   assert.equal(opts.headers.Authorization,'Bearer customer');
   assert.equal(body.p_expected,expected);return Response.json(uuid);
  }
  if(key==='pe_claim_yape_cart')return Response.json({start:true,id:uuid,request:uuid,cents});
  if(key==='pe_live_mp_observe'){posts.push(body);return new Response(null,{status:204});}
  if(key==='pe_yape_result')return new Response(null,{status:204});
  if(key==='orders'||key===provider){
   if(key==='orders'){assert.equal(opts.headers['X-Idempotency-Key'],uuid);assert.equal(body.total_amount,amount);assert.equal(body.transactions.payments[0].amount,amount);}
   const p={id:'PAY0123',payment_method:{id:'yape'},status:'processed',status_detail:'accredited',amount:amount,paid_amount:amount};
   return Response.json({id:provider,live_mode:true,type:'online',currency:'PEN',user_id:42,processing_mode:'automatic',external_reference:uuid,total_amount:amount,total_paid_amount:amount,status:'processed',status_detail:'accredited',transactions:{payments:[p]},...change});
  }
  throw Error('unexpected endpoint');
 };
 const req=new Request('https://example.invalid',{method:'POST',headers:{authorization:'Bearer customer'},body:JSON.stringify({action:'pay',request:uuid,token:'temporary',phone:'900000000',cart:{p_business:uuid,p_address:uuid,p_expected:2940,p_lines:[{}],...cart}})});
 const result=await (await handle(req,env,send)).json();return {result,calls,posts};
}
test('importe del servidor, idempotencia y evidencia válida',async()=>{
 const {result,posts,calls}=await run();assert.equal(result.state,'check');assert.equal(posts[0].p_cents,2940);assert(posts[0].p_credited);assert.equal(calls.filter(x=>x==='orders').length,1);
});
test('sin cobro si el importe reservado cambió',async()=>{
 const {result,calls}=await run({},3000);assert.equal(result.state,'review');assert(!calls.includes('orders'));
});
test('rechaza otro receptor, moneda o entorno',async()=>{
 for(const bad of [{user_id:10},{currency:'USD'},{live_mode:false}]){
  const {posts,calls}=await run(bad);assert(calls.includes(provider));assert.equal(posts.length,0);
 }
});
test('abono parcial queda sin crédito',async()=>{
 const {posts}=await run({total_paid_amount:'25.00'});assert.equal(posts[0].p_credited,false);
});

test('solo permite cotizar importes menores para los artículos habilitados',async()=>{
 for(const id of ['ea919001-deb3-4c9f-9aca-610de887f9b3','61794f0c-97a0-4c1f-895f-96bddf3500ae']){
  for(const cents of [300,490]){
   const cart={p_expected:cents,p_lines:[{id,qty:1,extraIds:[]}],p_address:cents===300?'00000000-0000-4000-8000-000000000000':uuid};
   const {posts}=await run({},cents,cart,cents);assert.equal(posts[0].p_cents,cents);
   for(const bad of [{p_expected:cents-1},{p_lines:[{id:uuid,qty:1}]}])assert(!(await run({},cents,{...cart,...bad},cents)).calls.includes('pe_cart_quote'));
  }
 }
});
