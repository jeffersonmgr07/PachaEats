export const provider=/^ORD(PE[A-Z0-9]{10,58}|[0-9][A-Z0-9]{25})$/;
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

   return ids[0].toUpperCase();
  }
 }
 return null;
}

export function evidence(o,id,seller){
 if (!provider.test(id)||o?.id!==id||!(o.live_mode===true||(o.live_mode===undefined&&o.country_code==='PER'&&String(o.integration_data?.application_id)==='1773989468549174'))||o.type!=='online'||o.currency!=='PEN'||
     String(o.user_id)!==seller||o.processing_mode!=='automatic'||
     !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(o.external_reference)||
     !/^\d{1,8}\.\d{2}$/.test(o.total_amount))return null;
 const p=o.transactions?.payments,t=p?.[0];
 if(p?.length!==1||t?.payment_method?.id!=='yape'||!/^PAY[A-Z0-9]+$/i.test(t.id||''))return null;
 return {p_id:id,p_seller:seller,p_ref:o.external_reference,p_cents:Number(o.total_amount.replace('.','')),
   p_payment:t.id,p_state:o.status,p_credited:o.status==='processed'&&o.status_detail==='accredited'&&
   t.status==='processed'&&t.status_detail==='accredited'&&t.amount===o.total_amount&&
   t.paid_amount===o.total_amount&&o.total_paid_amount===o.total_amount};
}
export async function receive(req,env,send=fetch){
 if(req.method!=='POST')return new Response(null,{status:405});
 const id=await signedOrder(req,env('PE_MP_PROD_WEBHOOK_SECRET'));
 if(!id)return new Response(null,{status:401});
 const token=env('PE_MP_PROD_ACCESS_TOKEN'), seller=env('PE_MP_PROD_COLLECTOR_ID');
 if(!token?.startsWith('APP_USR-')||!/^\d+$/.test(seller||''))return new Response(null,{status:503});
 try{
  const res=await send('https://api.mercadopago.com/v1/orders/'+id,{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(6500)});
  if(!res.ok)throw Error();
  const record=evidence(await res.json(),id,seller);
  if(!record)return new Response(null,{status:422});
  const key=env('SUPABASE_SERVICE_ROLE_KEY');
  const write=await send(env('SUPABASE_URL')+'/rest/v1/rpc/pe_live_mp_observe',{method:'POST',
    headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},
    body:JSON.stringify(record),signal:AbortSignal.timeout(3500)});
  return new Response(null,{status:write.ok?200:503});
 }catch{return new Response(null,{status:503})}
}

