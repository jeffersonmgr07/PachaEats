const test=require('node:test'),assert=require('node:assert/strict');
const lib=import('../supabase/functions/pe-payments-qa/payments.mjs');
const id='10000000-0000-4000-8000-000000000001',uid='20000000-0000-4000-8000-000000000001';
const order={id,total_cents:2950,delivery_cents:600,subtotal_cents:2350,status:'pending_restaurant'};
const env={PE_MP_QA_ACCESS_TOKEN:'TEST-fake',PE_MP_QA_COLLECTOR_ID:'123',PE_MP_QA_CUSTOMER_ID:uid,SUPABASE_URL:'https://example.test'};
const payment={id:1234,collector_id:123,external_reference:'pe-qa-'+id,status:'approved',live_mode:false,transaction_amount:29.5,transaction_amount_refunded:0,currency_id:'PEN'};
async function run(opts={}){
 const {handle}=await lib;
 const req=new Request('https://example.test',{method:'POST',headers:{Authorization:'Bearer dummy'},body:JSON.stringify({action:'checkout',orderId:id,total_cents:1,...opts.body})});
 const res=await handle(req,k=>({...env,...opts.env})[k],async(url,args)=>{
  if(url.endsWith('/user'))return Response.json({id:opts.uid||uid});
  if(url.endsWith('/pe_list_orders_qa'))return Response.json(opts.orders||[order]);
  if(url.endsWith('/v1/payments/1234'))return Response.json({...payment,...opts.payment});
  if(!url.endsWith('/checkout/preferences')||JSON.parse(args.body).items[0].unit_price!==29.5)throw Error();
  return Response.json({...payment,sandbox_init_point:opts.url||'https://sandbox.mercadopago.com.pe/checkout'});
 });
 return (await res.json()).state;
}
test('MP QA checks ownership and server pricing',async()=>{
 assert.equal(await run(),'sandbox_ready');
 assert.equal(await run({uid:id}),'test_account_required');
 assert.equal(await run({orders:[]}),'order_unavailable');
 assert.equal(await run({orders:[{...order,status:'cancelled'}]}),'ineligible_order');
});
test('MP QA refuses live credentials and live checkout URLs',async()=>{
 assert.equal(await run({env:{PE_MP_QA_ACCESS_TOKEN:'APP_USR-example'}}),'sandbox_disabled');
 assert.equal(await run({url:'https://www.mercadopago.com.pe/'}),'sandbox_mismatch');
});
test('MP verifies payment by ID and rejects wrong amount, receiver, order, refunds or real money',async()=>{
 const body={action:'verify',paymentId:'1234'};
 assert.equal(await run({body}),'sandbox_approved');
 for(const p of [{id:5},{currency_id:'USD'},{collector_id:321},{transaction_amount:20},{external_reference:'other'},{transaction_amount_refunded:1},{live_mode:true},{status:'pending'}])
  assert.equal(await run({body,payment:p}),'unconfirmed');
});
test('QR hints never settle an order',async()=>{
 const {walletHint}=await lib;
 for(const provider of ['plin','yape']){
  const claim={orderId:id,provider,account:'merchant',code:'001234',cents:2950};
  assert.deepEqual(walletHint(claim,{...claim,currency:'PEN'}),{state:'review_required',paid:false});
  assert.equal(walletHint(claim,{...claim,currency:'PEN',account:'other'}).state,'unmatched');
  assert.throws(()=>walletHint({...claim,code:''}));
 }
});
