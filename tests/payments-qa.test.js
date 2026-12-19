const test=require('node:test'),assert=require('node:assert/strict');
const lib=import('../supabase/functions/pe-payments-qa/payments.mjs');
const id='10000000-0000-4000-8000-000000000001',uid='20000000-0000-4000-8000-000000000001';
const order={id,total_cents:2950,delivery_cents:600,subtotal_cents:2350,status:'pending_restaurant'};
const env={PE_MP_QA_ACCESS_TOKEN:'TEST-fake',PE_MP_QA_COLLECTOR_ID:'123',PE_MP_QA_CUSTOMER_ID:uid,SUPABASE_URL:'https://example.test'};
const oid='ORDTST01KS5AJ6HTK2HRQ3XJ3C2JCKP9';
const payment={id:oid,user_id:'123',external_reference:'pe-qa-'+id,status:'processed',status_detail:'accredited',
 type:'online',processing_mode:'manual',country_code:'PER',currency:'PEN',total_amount:'29.50',total_paid_amount:'29.50'};
async function run(opts={}){
 const {handle}=await lib;
 const req=new Request('https://example.test',{method:'POST',headers:{Authorization:'Bearer dummy'},body:JSON.stringify({action:'checkout',orderId:id,total_cents:1,...opts.body})});
 const res=await handle(req,k=>({...env,...opts.env})[k],async(url,args)=>{
  if(url.endsWith('/user'))return Response.json({id:opts.uid||uid});
  if(url.endsWith('/pe_list_orders_qa'))return Response.json(opts.orders||[order]);
  if(url.endsWith('/users/me'))return Response.json({id:123,tags:opts.tags||['test_user']});
  if(url.endsWith('/v1/orders/'+oid))return Response.json({...payment,...opts.payment});
  const body=JSON.parse(args.body);
  if(!url.endsWith('/v1/orders')||body.items[0].unit_price!=='29.50'||body.total_amount!=='29.50'||body.processing_mode!=='manual')throw Error();
  opts.requests?.push([args.headers['X-Idempotency-Key'],body.external_reference]);
  return Response.json({...payment,status:'created',checkout_url:opts.url||'https://www.mercadopago.com.pe/checkout/v1/redirect?order_id='+oid});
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
 assert.equal(await run({env:{PE_MP_QA_ACCESS_TOKEN:'APP_USR-example'},tags:[]}),'sandbox_disabled');
 assert.equal(await run({url:'https://www.mercadopago.com.pe/'}),'sandbox_mismatch');
});
test('MP verifies payment by ID and rejects wrong amount, receiver, order, refunds or real money',async()=>{
 const body={action:'verify',paymentId:oid};
 assert.equal(await run({body}),'sandbox_approved');
 for(const p of [{id:5},{currency:'USD'},{user_id:321},{total_amount:'20.00'},{external_reference:'other'},{total_refunded_amount:'1.00'},{live_mode:true},{status:'pending'},{status_detail:'in_process'},{total_paid_amount:'0.00'}])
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

test('Orders retry uses one idempotency key and reference per QA order',async()=>{
 const requests=[];
 for(let i=0;i<2;i++)assert.equal(await run({requests}),'sandbox_ready');
 assert.deepEqual(requests,[[id,'pe-qa-'+id],[id,'pe-qa-'+id]]);
 assert.equal(await run({body:{action:'verify',paymentId:'ORDLIVE1234567890'}}),'invalid_payment');
 assert.equal(await run({url:'https://www.mercadopago.com.pe/checkout/v1/redirect?order_id=other'}),'sandbox_mismatch');
});
