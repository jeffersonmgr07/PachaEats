// Sandbox only. No operational order transitions, financial writes or privileged DB key.
const api='https://api.mercadopago.com';
const uuid=/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/;
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS','Cache-Control':'no-store'};
const reply=(status,state,extra={})=>Response.json({state,qa_only:true,...extra},{status,headers:cors});
const reference=o=>'pe-qa-'+o.id;
export function validPayment(p,order,id,collector){
  return p.live_mode===false && p.status==='approved' && p.currency_id==='PEN' &&
    String(p.id)===id && String(p.collector_id)===collector && p.external_reference===reference(order) &&
    typeof p.transaction_amount==='number' && p.transaction_amount===order.total_cents/100 &&
    p.transaction_amount_refunded===0 && !p.refunds?.length;
}
// Merchant-side notification adapter receives only normalized fields, never raw notifications.
// The caller must authenticate the receiving merchant/device before using this hint.
export function walletHint(claim,notice){
  if(!['yape','plin'].includes(claim.provider)||typeof claim.code!=='string'||
     !/^[A-Z0-9]{4,32}$/.test(claim.code)||!uuid.test(claim.orderId)||
     !Number.isSafeInteger(claim.cents)||claim.cents<1||!claim.account)throw Error('invalid claim');
  const matches=notice?.provider===claim.provider && notice.account===claim.account &&
    notice.code===claim.code && notice.currency==='PEN' && notice.cents===claim.cents;
  return {state:matches?'review_required':'unmatched',paid:false};
}
export async function handle(req,env,send=fetch){
  if(req.method==='OPTIONS')return new Response(null,{headers:cors});
  if(req.method!=='POST')return reply(405,'post_required');
  const auth=req.headers.get('authorization');
  if(!auth?.startsWith('Bearer '))return reply(401,'login_required');
  const token=env('PE_MP_QA_ACCESS_TOKEN'), collector=env('PE_MP_QA_COLLECTOR_ID'), tester=env('PE_MP_QA_CUSTOMER_ID');
  if(!token?.startsWith('TEST-')||!/^\d+$/.test(collector)||!uuid.test(tester))return reply(503,'sandbox_disabled');
  const body=await req.json().catch(()=>null);
  if(!uuid.test(body?.orderId)||!['checkout','verify'].includes(body?.action))return reply(400,'invalid_request');
  if(body.action==='verify' && (typeof body.paymentId!=='string'||!/^\d{1,20}$/.test(body.paymentId)))return reply(400,'invalid_payment');
  const request=(url,options)=>send(url,{...options,redirect:'error',signal:AbortSignal.timeout(8000)});
  const headers={apikey:env('SUPABASE_ANON_KEY'),Authorization:auth,'Content-Type':'application/json'};
  const base=env('SUPABASE_URL');
  try{
    const user=await request(base+'/auth/v1/user',{headers});
    if(!user.ok||(await user.json()).id!==tester)return reply(403,'test_account_required');
    const list=await request(base+'/rest/v1/rpc/pe_list_orders_qa',{method:'POST',headers,body:'{"p_business":null}'});
    if(!list.ok)return reply(403,'orders_unavailable');
    const order=(await list.json()).find(x=>x.id===body.orderId);
    if(!order)return reply(404,'order_unavailable');
    if(order.status!=='pending_restaurant'||!Number.isSafeInteger(order.total_cents)||order.total_cents<1||
       order.total_cents!==order.subtotal_cents+order.delivery_cents)return reply(409,'ineligible_order');
    const mp={Authorization:'Bearer '+token,'Content-Type':'application/json'};
    if(body.action==='verify'){
      const result=await request(api+'/v1/payments/'+body.paymentId,{headers:mp});
      if(!result.ok)return reply(502,'verification_unavailable');
      return reply(200,validPayment(await result.json(),order,body.paymentId,collector)?'sandbox_approved':'unconfirmed');
    }
    const result=await request(api+'/checkout/preferences',{method:'POST',headers:mp,body:JSON.stringify({
      external_reference:reference(order),
      items:[{id:order.id,title:'Pacha Eats · Pedido de prueba',quantity:1,currency_id:'PEN',unit_price:order.total_cents/100}],
      expires:true,expiration_date_to:new Date(Date.now()+900000).toISOString()
    })});
    if(!result.ok)return reply(502,'preference_failed');
    const pref=await result.json();
    const url=new URL(pref.sandbox_init_point);
    if(url.origin!=='https://sandbox.mercadopago.com.pe'||url.username||url.password||
       String(pref.collector_id)!==collector||pref.external_reference!==reference(order))return reply(502,'sandbox_mismatch');
    return reply(200,'sandbox_ready',{url:url.href,total_cents:order.total_cents});
  }catch{return reply(502,'sandbox_unavailable');}
}
