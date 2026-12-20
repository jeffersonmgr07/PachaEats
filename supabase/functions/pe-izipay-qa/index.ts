import { AMOUNT, CURRENCY, ORDER_RE, config, parseNotification, paidTransaction } from './izipay.mjs';
const allowed = new Set(['https://www.pachaeats.com','https://pachaeats.com','https://jeffersonmgr07.github.io']);
const project = Deno.env.get('SUPABASE_URL') || '';
const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') || '';
const anon = Deno.env.get('SUPABASE_ANON_KEY') || '';
const table = project + '/rest/v1/pe_izipay_qa_attempts';
function response(req: Request, status: number, data: unknown) {
  const h: Record<string,string> = {'Content-Type':'application/json','Cache-Control':'no-store','Vary':'Origin'};
  const origin=req.headers.get('origin')||'';
  if(allowed.has(origin)) Object.assign(h,{'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS'});
  return new Response(JSON.stringify(data),{status,headers:h});
}
const fail=(req:Request,status:number)=>response(req,status,{qa_only:true,error:'Prueba no disponible'});
async function db(path='', init:RequestInit={}) {
  const headers = new Headers(init.headers);
  headers.set('apikey',service);headers.set('Authorization','Bearer '+service);
  headers.set('Content-Type','application/json');headers.set('Prefer','return=representation');
  const r=await fetch(table+path,{...init,headers,signal:AbortSignal.timeout(10000)});
  if(!r.ok) throw new Error('database');
  return await r.json();
}
async function authenticate(req: Request, tester: string) {
  const authorization=req.headers.get('authorization')||'';
  if(!authorization.startsWith('Bearer ') || authorization.length>8192) return false;
  const r=await fetch(project+'/auth/v1/user',{headers:{apikey:anon,authorization},signal:AbortSignal.timeout(10000)});
  if(!r.ok)return false;
  const user=await r.json();
  return user?.id===tester;
}
Deno.serve(async (req:Request)=>{
  if(req.method==='OPTIONS') return response(req,allowed.has(req.headers.get('origin')||'')?200:403,{});
  if(req.method!=='POST') return fail(req,405);
  const cfg=config((k:string)=>Deno.env.get(k));
  if(!cfg || !project || !service || !anon) return fail(req,503);
  try{
    if(new URL(req.url).pathname.endsWith('/webhook')){
      if(!req.headers.get('content-type')?.startsWith('application/x-www-form-urlencoded')) return fail(req,415);
      const raw=await req.text();
      if(raw.length>200000) return fail(req,413);
      const payment=await parseNotification(raw,cfg.password);
      if(!payment) return fail(req,401);
      // Only a fully paid, single-transaction TEST payment is persisted. Never affects orders.
      const paid=paidTransaction(payment,cfg.shop);
      if(!paid) return response(req,200,{qa_only:true,accepted:true,confirmed:false});
      const rows=await db('?order_id=eq.'+paid.orderId+'&owner_id=eq.'+cfg.tester+'&status=eq.pending&amount_cents=eq.'+AMOUNT+'&currency=eq.'+CURRENCY,{
        method:'PATCH',body:JSON.stringify({status:'paid',provider_transaction_id:paid.transactionId,payment_method:paid.method,confirmed_at:new Date().toISOString()})
      });
      return response(req,200,{qa_only:true,accepted:true,confirmed:rows.length===1});
    }
    if(req.headers.has('origin')&&!allowed.has(req.headers.get('origin')||''))return fail(req,403);
    if(!await authenticate(req,cfg.tester)) return fail(req,403);
    const body=await req.json();
    if(body?.action==='status' && ORDER_RE.test(body.orderId)){
      const rows=await db('?select=order_id,status,payment_method,confirmed_at&owner_id=eq.'+cfg.tester+'&order_id=eq.'+body.orderId);
      if(rows.length!==1)return fail(req,404);
      return response(req,200,{qa_only:true,...rows[0]});
    }
    if(body?.action!=='create')return fail(req,400);
    const orderId='pe-izi-qa-'+crypto.randomUUID().replaceAll('-','');
    await db('',{method:'POST',body:JSON.stringify({order_id:orderId,owner_id:cfg.tester,amount_cents:AMOUNT,currency:CURRENCY})});
    const r=await fetch('https://api.micuentaweb.pe/api-payment/V4/Charge/CreatePayment',{
      method:'POST',headers:{Authorization:'Basic '+btoa(cfg.shop+':'+cfg.password),'Content-Type':'application/json'},
      body:JSON.stringify({amount:AMOUNT,currency:CURRENCY,orderId,customer:{email:'qa@example.com'}}),
      signal:AbortSignal.timeout(15000)
    });
    const result=await r.json();
    const token=result?.answer?.formToken??result?.answer?.formtoken;
    if(!r.ok || result.status!=='SUCCESS' || typeof token!=='string' || !token || token.length>100000) {
      await db('?order_id=eq.'+orderId+'&status=eq.pending',{method:'PATCH',body:JSON.stringify({status:'failed'})});
      return fail(req,502);
    }
    return response(req,200,{qa_only:true,orderId,amount:AMOUNT,currency:CURRENCY,formToken:token,publicKey:cfg.publicKey});
  }catch{return fail(req,502);}
});
