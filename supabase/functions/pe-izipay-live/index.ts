import {recheck} from './recheck.mjs';
import {receive,reference} from './notification.mjs';
const env=(name:string)=>Deno.env.get(name)||'';
const url=env('SUPABASE_URL'),service=env('SUPABASE_SERVICE_ROLE_KEY'),anon=env('SUPABASE_ANON_KEY');
const shop='81115989',password=env('PE_IZI_LIVE_API_PASSWORD'),publicKey=env('PE_IZI_LIVE_PUBLIC_KEY');
const tester=env('PE_MP_QA_CUSTOMER_ID');
const valid=password.length>=16&&!/^test/i.test(password)&&!/[\s:]/.test(password);
const ready=valid&&publicKey.startsWith(shop+':')&&!publicKey.startsWith(shop+':test')&&publicKey.length>25&&!!tester;
const origins=['https://pachaeats.com','https://www.pachaeats.com'];
async function rpc(name:string,body:unknown,auth?:string){
 const r=await fetch(url+'/rest/v1/rpc/'+name,{method:'POST',signal:AbortSignal.timeout(9000),
 headers:{apikey:auth?anon:service,Authorization:auth||'Bearer '+service,'Content-Type':'application/json'},body:JSON.stringify(body)});
 if(!r.ok)throw Error('database');
 return r.json();
}
const db=(op:string,v:unknown)=>rpc('pe_card_server',{op,v});
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get('origin')||'',path=new URL(req.url).pathname;
 const headers=new Headers({'Cache-Control':'no-store','Vary':'Origin','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'});
 if(origins.includes(origin))headers.set('Access-Control-Allow-Origin',origin);
 const reply=(code:number,data:unknown={ok:false})=>Response.json(data,{status:code,headers});
 try{
  if(req.method==='GET'&&path.endsWith('/health'))return reply(200,{ready});
  if(req.method==='OPTIONS')return new Response(null,{status:204,headers});
  if(req.method!=='POST')return reply(405);
  if(Number(req.headers.get('content-length'))>200000)return reply(413);
  if(path.endsWith('/webhook')){
   if(!valid)return reply(503);
   const result=await receive(await req.text(),{password,
    lookup:(ref:string)=>db('lookup',{id:ref.slice(4)}),
    review:(id:string)=>db('review',{id}),
    record:async(id:string,shop:string,amount:number,currency:string,method:string,env:string,tx:string)=>
     (await db('credit',{id,shop,amount,currency,method,env,tx})).state});
   if(result==='invalid'||result==='unmatched')return reply(400);
   return reply(200,{accepted:true,confirmed:result==='confirmed'});
  }
  // Single-use, short-lived server ticket, issued only from private SQL for support.
  if(path.endsWith('/recheck')){
   const ticket=req.headers.get('x-check-ticket');
   if(!valid||!ticket||!/^[a-f0-9-]{36}$/.test(ticket))return reply(403);
   await recheck({rpc,shop,password,query:{p_user:null,p_request:null,p_ticket:ticket}});
   return reply(200,{ok:true});
  }
  const auth=req.headers.get('authorization')||'';
  if(!auth.startsWith('Bearer ')||(origin&&!origins.includes(origin)))return reply(403);
  const r=await fetch(url+'/auth/v1/user',{headers:{apikey:anon,Authorization:auth},signal:AbortSignal.timeout(6000)});
  if(!r.ok)return reply(401);
  const {id:buyer,email}=await r.json();
  if(!buyer||!email)return reply(200,{enabled:false});
  const {action,request,cart,product,account}=await req.json();
  if(account!==undefined&&account!==buyer)return reply(409);
  if(action==='config'){
   const cfg=await db('config',{buyer,product});
   return reply(200,{enabled:ready&&cfg.enabled,open:cfg.open});
  }
  if(action==='status'&&request){
   let info=await db('status',{buyer,request});
   if(valid&&info?.state==='pending'){
    await recheck({rpc,shop,password,query:{p_user:buyer,p_request:request,p_ticket:null}});
    info=await db('status',{buyer,request});
   }
   return reply(200,info);
  }
  if(action!=='reserve'||!ready||!email||!request||request!==cart?.p_request)return reply(400);
  const regular=cart.p_business==='eaf03000-0000-4000-8000-000000000001'&&cart.p_address==='00000000-0000-4000-8000-000000000000'&&Number.isSafeInteger(cart.p_expected)&&cart.p_expected>=2000&&cart.p_expected<=1000000;
  if(buyer!==tester&&!regular&&(cart.p_business!=='eaf03000-0000-4000-8000-000000000001'||cart.p_expected!==200||cart.p_address!=='00000000-0000-4000-8000-000000000000'||cart.p_lines?.length!==1||cart.p_lines[0]?.id!=='1d59cce1-5fb7-415d-ad92-adaa81aa5326'||cart.p_lines[0].qty!==1))return reply(200,{state:'blocked'});
  let nonce;
  try{nonce=await rpc('pe_cart_quote',cart,auth)}catch{return reply(200,{state:'unavailable'})}
  const a=await db('reserve',{buyer,request,nonce,shop,product:cart.p_lines?.[0]?.id});
  if(!a.start)return reply(200,a);
  const res=await fetch('https://api.micuentaweb.pe/api-payment/V4/Charge/CreatePayment',{
   method:'POST',headers:{Authorization:'Basic '+btoa(shop+':'+password),'Content-Type':'application/json'},
   body:JSON.stringify({amount:a.amount,currency:'PEN',orderId:reference(a.id),customer:{email}}),signal:AbortSignal.timeout(12000)});
  const data=await res.json(),formToken=data?.answer?.formToken??data?.answer?.formtoken;
  if(!res.ok||data.status!=='SUCCESS'||typeof formToken!=='string'||!formToken){
   await db('review',{id:a.id});return reply(200,{state:'review'});
  }
  return reply(200,{state:'pending',request,publicKey,formToken,amount:a.amount});
 }catch{return reply(503)}
});
