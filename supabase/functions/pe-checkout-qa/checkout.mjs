// Test-only Orders API. The webhook checks HMAC, the checkout endpoint checks the user via Auth.
const provider=/^ORDTST[A-Z0-9]{10,58}$/;
const uuid=/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/;
const headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, apikey, x-client-info, content-type','Access-Control-Allow-Methods':'OPTIONS, POST','Cache-Control':'no-store'};
const reply=(status,state,data={})=>Response.json({qa_only:true,state,...data},{status,headers});
const enc=new TextEncoder();
export async function signedOrder(req,secret,now=Date.now()){
 const query=new URL(req.url).searchParams,ids=query.getAll('data.id');
 const requestId=req.headers.get('x-request-id')||'';
 if(!secret||ids.length!==1||!provider.test(ids[0].toUpperCase())||!/^[-A-Za-z0-9]{1,128}$/.test(requestId))return null;
 const parts=(req.headers.get('x-signature')||'').split(',').map(p=>p.trim().split('='));
 if(parts.length!==2||parts.some(p=>p.length!==2))return null;
 const {ts,v1}=Object.fromEntries(parts);
 if(!/^\d{10}(?:\d{3})?$/.test(ts||'')||!/^\w{64}$/.test(v1||'')||/[^a-f0-9]/i.test(v1)||Math.abs(now-Number(ts)*(ts.length===10?1000:1))>300000)return null;
 const key=await crypto.subtle.importKey('raw',enc.encode(secret),{name:'HMAC',hash:'SHA-256'},false,['verify']);
 const suffix=';request-id:'+requestId+';ts:'+ts+';';
 const signature=Uint8Array.from(v1.match(/../g),v=>parseInt(v,16));
 for(const id of new Set([ids[0].toLowerCase(),ids[0]])){
  if(await crypto.subtle.verify('HMAC',key,signature,enc.encode('id:'+id+suffix))){
   console.info('pe-qa-hook verified '+(id===ids[0]?'original':'lower'));
   return ids[0].toUpperCase();
  }
 }
 return null;
}
// Sandbox responses can include a ten-character alphanumeric reference.
function validPaymentRef(ref){
 if(typeof ref!=='string'&&!Number.isSafeInteger(ref))return false;
 return /^[1-9]\d*$/.test(ref)||(/^[A-Za-z0-9]{10}$/.test(ref)&&/[a-zA-Z]/.test(ref));
}
export function validOrder(o,r,seller){
 return provider.test(o.id)&&o.id===r.provider_id&&o.external_reference==='pe-qa-'+r.id&&
 String(o.user_id)===seller&&o.type==='online'&&o.processing_mode==='manual'&&o.live_mode!==true&&
 o.country_code==='PER'&&o.currency==='PEN'&&o.total_amount===(r.total_cents/100).toFixed(2);
}
export async function handle(req,env,send=fetch){
 if(req.method==='OPTIONS')return new Response(null,{headers});
 if(req.method!=='POST')return reply(405,'post_only');
 const hook=new URL(req.url).pathname.endsWith('/webhook');
 const seller=env('PE_MP_QA_COLLECTOR_ID'),tester=env('PE_MP_QA_CUSTOMER_ID'),token=env('PE_MP_QA_ACCESS_TOKEN');
 const base=env('SUPABASE_URL'),service=env('SUPABASE_SERVICE_ROLE_KEY'),anon=env('SUPABASE_ANON_KEY');
 const auth=req.headers.get('authorization');
 const fetcher=(url,opts)=>send(url,{...opts,redirect:'error',signal:AbortSignal.timeout(9000)});
 const mp=(path,opts={})=>fetcher('https://api.mercadopago.com'+path,{...opts,headers:{Authorization:'Bearer '+token,'Content-Type':'application/json',...opts.headers}});
 const rpc=async(name,args,asUser=false)=>{
  const res=await fetcher(base+'/rest/v1/rpc/pe_checkout_qa_'+name,{method:'POST',headers:{'Content-Type':'application/json',
    apikey:asUser?anon:service,Authorization:asUser?auth:'Bearer '+service},body:JSON.stringify(args)});
  if(!res.ok){
   // Signed test orders created outside the cart have no reservation.
   // Acknowledge only a definitive no-row result. Retry actual database errors.
   if(hook&&name==='lookup'&&(await res.json().catch(()=>null))?.code==='P0002')return null;
   throw Error(name);
  }
  return res.json();
 };
 try{
  if(!token||!service||!uuid.test(tester)||!/^\d+$/.test(seller))return reply(503,'disabled');
  let customer=null,rid=null,pid=null,action='verify',nativeCard=false,yape=false;
  if(hook){
   pid=await signedOrder(req,env('PE_MP_QA_WEBHOOK_SECRET'));
   if(!pid){
    const sig=req.headers.get('x-signature')||'',stamp=sig.match(/ts=(\d+)/)?.[1];
    console.info('pe-qa-hook rejected '+JSON.stringify({configured:!!env('PE_MP_QA_WEBHOOK_SECRET'),size:sig.length,requestLength:req.headers.get('x-request-id')?.length||0,age:stamp?Math.round((Date.now()-Number(stamp)*(stamp.length===10?1000:1))/1000):null}));
    return reply(401,'signature_required');
   }
  }else{
   if(!auth?.startsWith('Bearer '))return reply(401,'login_required');
   const user=await fetcher(base+'/auth/v1/user',{headers:{apikey:anon,Authorization:auth}});
   if(!user.ok||!uuid.test(customer=(await user.json()).id))return reply(403,'tester_required');
   const body=await req.json().catch(()=>null);
   action=body?.action;
   if(action==='checkout'){
    nativeCard=body.native_card===true;
    yape=nativeCard&&body.yape_test===true;
    if(nativeCard && customer!==tester)return reply(403,'tester_required');
    if(nativeCard && (env('PE_MP_NATIVE_QA')!=='1'||!/^(TEST-|APP_USR-)[a-zA-Z0-9-]{20,100}$/.test(env('PE_MP_QA_PUBLIC_KEY')||'')))return reply(503,'native_disabled');
    const {p_business,p_address,p_request,p_expected,p_lines}=body;
    if(![p_business,p_address,p_request].every(x=>uuid.test(x))||!Number.isSafeInteger(p_expected)||!Array.isArray(p_lines)||p_lines.length>50)return reply(400,'cart_invalid');
    rid=await rpc('reserve',{p_business,p_address,p_request,p_expected,p_lines},true);
   }else if(action==='resume'){
    if(customer!==tester)return reply(403,'tester_required');
    rid=await rpc('resume',{p_owner:customer});
    if(!rid)return reply(200,'none');
    action='verify';
   }else if(action==='verify'&&uuid.test(body.reservation))rid=body.reservation;
   else return reply(400,'invalid_request');
  }
  const lookup=(p_provider)=>rpc('lookup',{p_id:rid,p_owner:hook?null:customer,p_provider,p_seller:seller});
  const r=await lookup(pid);
  if(hook&&r===null)return reply(200,'unlinked_test_order');
  if(!uuid.test(r.owner)||(!hook&&r.owner!==customer)||!uuid.test(r.id))return reply(403,'owner_mismatch');
  if(r.order_id)return reply(200,'confirmed',{order_id:r.order_id});
  const me=await mp('/users/me');
  if(!me.ok)return reply(503,'seller_unavailable');
  const profile=await me.json();
  if(String(profile.id)!==seller||!profile.tags?.includes('test_user')||profile.site_id!=='MPE')return reply(503,'test_seller_required');
  if(!r.provider_id&&r.expired)return reply(409,'expired');
  if(!r.provider_id&&action!=='checkout')return reply(409,'not_bound');
  const amount=(r.total_cents/100).toFixed(2);
  // QA only: official test fixtures, no user phone, OTP or card data.
  let extra={},payer={email:'comprador.pachaeats.'+r.id.slice(0,8)+'@example.com'};
  if(yape&&!r.provider_id){
   const phoneNumber='111111111';
   const tokenResponse=await fetcher('https://api.mercadopago.com/platforms/pci/yape/v1/payment?public_key='+encodeURIComponent(env('PE_MP_QA_PUBLIC_KEY')),{
    method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({phoneNumber,otp:'123456',requestId:crypto.randomUUID()})
   });
   if(!tokenResponse.ok)return reply(502,'yape_unavailable');
   const data=await tokenResponse.json();
   if(typeof data.id!=='string'||!data.id||data.live_mode===true)return reply(502,'yape_unavailable');
   payer={...payer,entity_type:'individual',identification:{type:'DNI',number:'12345678'},phone:{area_code:'51',number:phoneNumber}};
   extra={config:{location:{state_id:'PE-LIM'}},transactions:{payments:[{amount,payment_method:{id:'yape',type:'debit_card',token:data.id}}]}};
  }
  const response=r.provider_id?await mp('/v1/orders/'+r.provider_id):await mp('/v1/orders',{method:'POST',
   headers:{'X-Idempotency-Key':r.id},body:JSON.stringify({type:'online',processing_mode:'manual',total_amount:amount,
   external_reference:'pe-qa-'+r.id,payer,...extra,expiration_time:'PT30M',
   items:[{title:'Pacha Eats · Simulación',unit_price:amount,quantity:1}]})});
  if(!response.ok)return reply(502,'provider_unavailable');
  let o=await response.json();
  if(!validOrder(o,{...r,provider_id:r.provider_id||o.id},seller))return reply(409,'order_mismatch');
  if(!r.provider_id)await lookup(o.id);
  if(yape&&o.status==='created'&&!r.expired){
   const payments=o.transactions?.payments;
   if(payments?.length!==1||payments[0].payment_method?.id!=='yape'||Number(payments[0].amount)!==Number(amount))
    return reply(409,'yape_unavailable');
   const process=await mp('/v1/orders/'+o.id+'/process',{method:'POST',headers:{'X-Idempotency-Key':'pay-'+r.id}});
   if(!process.ok)return reply(200,'review',{reservation:r.id});
   const latest=await mp('/v1/orders/'+o.id);
   if(!latest.ok)return reply(200,'review',{reservation:r.id});
   const updated=await latest.json();
   if(!validOrder(updated,{...r,provider_id:o.id},seller))return reply(409,'order_mismatch');
   o=updated;
  }
  if(o.status==='processed'&&o.status_detail==='accredited'){
   const payment=o.transactions?.payments?.[0];
   if(r.expired)return reply(200,'review',{reservation:r.id,reason:'late_credit'});
   if(o.total_paid_amount!==amount||o.transactions?.payments?.length!==1||
      payment.status!=='processed'||payment.status_detail!=='accredited'||Number(payment.amount)!==Number(amount)||
      !validPaymentRef(payment.reference_id)||Number(o.total_refunded_amount??0)!==0||o.refunds?.length||o.transactions?.refunds?.length)return reply(409,'review');
   const order_id=await rpc('settle',{p_id:r.id,p_payment:o});
   return reply(200,'confirmed',{order_id});
  }
  const result={reservation:r.id,total_cents:r.total_cents};
  const payments=o.transactions?.payments??[];
  const paid=Number(o.total_paid_amount??0)>0||payments.some(p=>p.status==='processed'||p.status_detail==='accredited');
  if(paid)return reply(200,'review',result);
  if(['failed','canceled','cancelled','expired'].includes(o.status)&&
     payments.every(p=>['failed','canceled','cancelled','expired'].includes(p.status))){
   const state=o.status_detail==='expired'||o.status==='expired'?'expired':o.status==='failed'?'declined':'cancelled';
   if(state==='declined'&&payments.some(p=>p.status_detail==='high_risk'))return reply(200,state,{...result,reason:'high_risk'});
   return reply(200,state,result);
  }
  if(o.status==='created'&&!payments.length){
   if(r.expired)return reply(200,'expired',result);
   if(action==='verify')return reply(200,'unpaid',result);
  }
  if(o.status==='processing'||o.status==='action_required'||payments.length||r.expired)
   return reply(200,'review',{...result,reason:r.expired?'expired_pending':o.status==='processing'?'processing':'unconfirmed'});
  if(action==='checkout'&&o.status==='created'){
   if(nativeCard && typeof o.client_token==='string' && o.client_token.trim()){
    return reply(200,'card_ready',{reservation:r.id,provider_id:o.id,client_token:o.client_token,public_key:env("PE_MP_QA_PUBLIC_KEY"),total_cents:r.total_cents});
   }
   if(nativeCard)return reply(200,'card_unavailable',{reservation:r.id});
   const u=new URL(o.checkout_url);
   if(u.origin!=='https://www.mercadopago.com.pe'||u.pathname!=='/checkout/v1/redirect'||u.username||u.password||
      u.searchParams.getAll('order_id').length!==1||u.searchParams.get('order_id')!==o.id||!u.searchParams.get('pref_id'))return reply(502,'invalid_redirect');
   return reply(200,'ready',{reservation:r.id,url:u.href});
  }
  return reply(200,'pending',{reservation:r.id});
 }catch(e){return reply(e.message==='reserve'?409:503,e.message==='reserve'?'requote':'retry');}
}


