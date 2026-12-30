import {evidence,provider} from './events.mjs';
const uuid=/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/;
const headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization,apikey,x-client-info,content-type','Access-Control-Allow-Methods':'POST,OPTIONS','Cache-Control':'no-store'};
const reply=(state,rest={})=>Response.json({state,...rest},{headers});
function smallCart(cart){
 const [line]=cart.p_lines;
 if(cart.p_expected===200)return cart.p_business==='eaf03000-0000-4000-8000-000000000001'&&cart.p_address==='00000000-0000-4000-8000-000000000000'&&cart.p_lines.length===1&&line?.id==='1d59cce1-5fb7-415d-ad92-adaa81aa5326'&&line.qty===1&&Array.isArray(line.extraIds)&&!line.extraIds.length;
 return cart.p_lines.length===1&&['ea919001-deb3-4c9f-9aca-610de887f9b3','61794f0c-97a0-4c1f-895f-96bddf3500ae'].includes(line?.id)&&
  Number.isInteger(line.qty)&&line.qty>=1&&!line.extraIds?.length&&
  cart.p_expected===300*line.qty+(cart.p_address==='00000000-0000-4000-8000-000000000000'?0:190);
}
export async function handle(req,env,send=fetch){
 if(req.method==='OPTIONS')return new Response(null,{headers});
 const auth=req.headers.get('authorization');
 if(req.method!=='POST'||!auth?.startsWith('Bearer '))return new Response(null,{status:401,headers});
 const url=env('SUPABASE_URL'),key=env('SUPABASE_SERVICE_ROLE_KEY');
 const secret=env('PE_MP_PROD_ACCESS_TOKEN'),seller=env('PE_MP_PROD_COLLECTOR_ID'),pk=env('PE_MP_PROD_PUBLIC_KEY');
 const rpc=async(name,args,bearer='Bearer '+key)=>{
   const r=await send(url+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:key,Authorization:bearer,'Content-Type':'application/json'},body:JSON.stringify(args),signal:AbortSignal.timeout(6500)});
   if(!r.ok)throw Error('database');
   const raw=await r.text();return raw?JSON.parse(raw):null;
 };
 const mp=(path,opts={})=>send('https://api.mercadopago.com/v1/orders'+path,{...opts,headers:{Authorization:'Bearer '+secret,'Content-Type':'application/json',...opts.headers},signal:AbortSignal.timeout(12000)});
 let started=false;
 try{
  const u=await send(url+'/auth/v1/user',{headers:{apikey:key,Authorization:auth},signal:AbortSignal.timeout(6000)});
  if(!u.ok)return new Response(null,{status:401,headers});
  const user=await u.json();
  if(!uuid.test(user.id)||!user.email||!user.email_confirmed_at)return reply('unavailable');
  const body=await req.json(),{action,request,token,phone}=body;
  if(!['config','pay','status'].includes(action)||action!=='config'&&!uuid.test(request))return reply('unavailable');
  const pickup=a=>rpc('pe_yape_pickup',{p_user:user.id,p_request:request||null,p_action:a});
  const observe=async id=>{
    if(!provider.test(id))return;
    const r=await mp('/'+id);
    if(!r.ok)return;
    const result=evidence(await r.json(),id,seller);
    if(result)await rpc('pe_live_mp_observe',result);
  };
  if(action==='status'){
    let row=await pickup('status');
    if(row.state==='pending'&&row.provider){await observe(row.provider);row=await pickup('status')}
    return reply(row.state,{order:row.order});
  }
  if(!secret?.startsWith('APP_USR-')||!pk?.startsWith('APP_USR-')||!/^\d+$/.test(seller||'')||!env('PE_MP_PROD_WEBHOOK_SECRET'))return reply('unavailable');
  const cart=body.cart;
  if(!cart||!uuid.test(cart.p_business)||!uuid.test(cart.p_address)||!uuid.test(request)||
   !Array.isArray(cart.p_lines)||cart.p_lines.length<1||cart.p_lines.length>50||
   !Number.isSafeInteger(cart.p_expected)||(cart.p_expected<2000&&!smallCart(cart))||cart.p_expected>1000000)return reply('unavailable');
  const nonce=await rpc('pe_cart_quote',{p_business:cart.p_business,p_address:cart.p_address,p_request:request,
    p_lines:cart.p_lines,p_expected:cart.p_expected,p_phone:cart.p_phone||null},auth);
  if(!uuid.test(nonce))return reply('unavailable');
  if(action==='config')return reply('ready',{publicKey:pk,cents:cart.p_expected});
  if(!/^9\d{8}$/.test(phone)||typeof phone!=='string'||typeof token!=='string'||!/^[-a-zA-Z0-9_]{8,256}$/.test(token))return reply('unavailable');
  const claim=await rpc('pe_claim_yape_cart',{p_user:user.id,p_request:request,p_nonce:nonce});
  if(!claim.start)return reply(claim.state,{request:claim.request});
  started=true;
  if(!uuid.test(claim.id)||claim.request!==request||claim.cents!==cart.p_expected)return reply('review');
  const amount=(claim.cents/100).toFixed(2);
  const r=await mp('',{method:'POST',headers:{'X-Idempotency-Key':claim.id},body:JSON.stringify({
    type:'online',processing_mode:'automatic',external_reference:claim.id,total_amount:amount,
    payer:{email:user.email,phone:{area_code:'51',number:phone}},
    transactions:{payments:[{amount,payment_method:{id:'yape',type:'debit_card',token}}]}
  })});
  const result=await r.json();
  const id=provider.test(result.id||'')?result.id:null;
  const rejected=!id&&[400,422].includes(r.status)&&Array.isArray(result.errors)&&result.errors.length>0;
  await rpc('pe_yape_result',{p_attempt:claim.id,p_provider:id,p_rejected:rejected});
  if(id){
    const evidenceNow=evidence(result,id,seller);
    if(evidenceNow?.p_credited&&evidenceNow.p_ref===claim.id&&evidenceNow.p_cents===claim.cents){
      await rpc('pe_live_mp_observe',evidenceNow);
    }else await observe(id);
  }
  return reply('check',{request});
 }catch{return reply(started?'pending':'unavailable')}
}

