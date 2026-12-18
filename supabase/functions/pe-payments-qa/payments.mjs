// Sandbox only. No operational order transitions, financial writes or privileged DB key.
const api='https://api.mercadopago.com';
const uuid=/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/;
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS','Cache-Control':'no-store'};
const reply=(status,state,extra={})=>Response.json({state,qa_only:true,...extra},{status,headers:cors});
const reference=o=>'pe-qa-'+o.id;
const testId=/^ORDTST[A-Z0-9]{10,58}$/;
const amount=o=>(o.total_cents/100).toFixed(2);
function matches(p,order,id,collector){
  return typeof id==='string' && testId.test(id) && p.id===id && p.type==='online' &&
    p.processing_mode==='manual' && p.country_code==='PER' && p.currency==='PEN' &&
    String(p.user_id)===collector && p.external_reference===reference(order) &&
    p.total_amount===amount(order) && p.live_mode!==true;
}
export function validPayment(p,order,id,collector){
  return matches(p,order,id,collector) && p.status==='processed' && p.status_detail==='accredited' &&
    p.total_paid_amount===amount(order) && (p.total_refunded_amount??'0.00')==='0.00' &&
    !(p.transactions?.refunds?.length||p.refunds?.length);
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
  if(!token || !/^(TEST-|APP_USR-)/.test(token)||!/^\d+$/.test(collector)||!uuid.test(tester))return reply(503,'sandbox_disabled');
  const body=await req.json().catch(()=>null);
  if(!uuid.test(body?.orderId)||!['checkout','verify'].includes(body?.action))return reply(400,'invalid_request');
  if(body.action==='verify' && (typeof body.paymentId!=='string'||!testId.test(body.paymentId)))return reply(400,'invalid_payment');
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
    // Test sellers can have the same token prefix as live accounts. Check the seller first.
    const me=await request(api+'/users/me',{headers:mp});
    if(!me.ok)return reply(503,'sandbox_disabled');
    const seller=await me.json();
    if(String(seller.id)!==collector||!Array.isArray(seller.tags)||!seller.tags.includes('test_user'))
      return reply(503,'sandbox_disabled');
    if(body.action==='verify'){
      const result=await request(api+'/v1/orders/'+body.paymentId,{headers:mp});
      if(!result.ok)return reply(502,'verification_unavailable');
      return reply(200,validPayment(await result.json(),order,body.paymentId,collector)?'sandbox_approved':'unconfirmed');
    }
    const result=await request(api+'/v1/orders',{method:'POST',
      headers:{...mp,'X-Idempotency-Key':order.id},body:JSON.stringify({
        type:'online',processing_mode:'manual',total_amount:amount(order),
        external_reference:reference(order),expiration_time:'PT15M',
        items:[{title:'Pacha Eats · Pedido de prueba',quantity:1,unit_price:amount(order)}]
      })});
    if(!result.ok)return reply(502,'order_failed');
    const created=await result.json();
    const url=new URL(created.checkout_url);
    if(!matches(created,order,created.id,collector)||created.status!=='created'||
       url.origin!=='https://www.mercadopago.com.pe'||url.username||url.password||
       url.pathname!=='/checkout/v1/redirect'||url.searchParams.getAll('order_id').length!==1||
       url.searchParams.get('order_id')!==created.id)return reply(502,'sandbox_mismatch');
    return reply(200,'sandbox_ready',{url:url.href,provider_order_id:created.id,total_cents:order.total_cents});
  }catch{return reply(502,'sandbox_unavailable');}
}
