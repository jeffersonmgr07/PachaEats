import { AMOUNT, CURRENCY, ORDER_RE, CART_RE, UUID_RE, config, parseNotification, paidTransaction } from './izipay.mjs';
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
async function rpc(name:string,args:Record<string,unknown>,authorization='Bearer '+service){
  const key=authorization==='Bearer '+service?service:anon;
  const r=await fetch(project+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:key,authorization,'Content-Type':'application/json'},body:JSON.stringify(args),signal:AbortSignal.timeout(10000)});
  if(!r.ok) throw new Error('rpc');
  return await r.json();
}
const cartOn=()=>Deno.env.get('PE_IZI_CART_QA_ENABLED')==='1';
function cartUuid(orderId:string){const s=orderId.slice('pe-izi-cart-'.length);return s.slice(0,8)+'-'+s.slice(8,12)+'-'+s.slice(12,16)+'-'+s.slice(16,20)+'-'+s.slice(20);}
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
      // The cart branch stays disabled unless separately enabled after the base QA test.
      if(CART_RE.test(payment?.orderDetails?.orderId||'')){
        if(!cartOn())return fail(req,503);
        const d=payment.orderDetails;
        if(!paidTransaction(payment,cfg.shop,d.orderTotalAmount,CART_RE))return response(req,200,{qa_only:true,accepted:true,confirmed:false});
        // This privileged RPC rechecks the exact server-priced amount and reserved cart, and settles atomically.
        const order=await rpc('pe_izipay_cart_qa_settle',{p_id:cartUuid(d.orderId),p_shop:cfg.shop,p_payment:payment});
        return response(req,200,{qa_only:true,accepted:true,confirmed:UUID_RE.test(order)});
      }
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
    if(body?.action==='cart_create'||body?.action==='cart_status'){
      if(!cartOn()) return fail(req,503);
      if(body.action==='cart_status'){
        let row;
        if(UUID_RE.test(body.reservation||'')) row=await rpc('pe_izipay_cart_qa_claim',{p_id:body.reservation,p_owner:cfg.tester,p_shop:cfg.shop,p_claim:false,p_token:null});
        else if(UUID_RE.test(body.requestId||'')) row=await rpc('pe_izipay_cart_qa_lookup',{p_owner:cfg.tester,p_request:body.requestId});
        else return fail(req,400);
        return response(req,200,{qa_only:true,reservation:row.id??null,state:row.state,order_id:row.order_id??null,expired:row.expired??false});
      }
      const p=body.cart||{};
      if(!UUID_RE.test(p.p_business||'')||!UUID_RE.test(p.p_address||'')||!UUID_RE.test(p.p_request||'')||!Array.isArray(p.p_lines)||!Number.isSafeInteger(p.p_expected))return fail(req,400);
      let id;
      try { id=await rpc('pe_izipay_cart_qa_reserve',{p_business:p.p_business,p_address:p.p_address,p_lines:p.p_lines,p_request:p.p_request,p_expected:p.p_expected},req.headers.get('authorization')||''); } catch { return response(req,409,{qa_only:true,state:'requote'}); }
      if(!UUID_RE.test(id))return fail(req,502);
      const baseArgs={p_id:id,p_owner:cfg.tester,p_shop:cfg.shop,p_claim:true,p_token:null};
      let row=await rpc('pe_izipay_cart_qa_claim',baseArgs);
      if(row.started){
        try{
          const orderId='pe-izi-cart-'+id.replaceAll('-','');
          const r=await fetch('https://api.micuentaweb.pe/api-payment/V4/Charge/CreatePayment',{
            method:'POST',headers:{Authorization:'Basic '+btoa(cfg.shop+':'+cfg.password),'Content-Type':'application/json'},
            body:JSON.stringify({amount:row.amount,currency:CURRENCY,orderId,customer:{email:'qa@example.com'}}),
            signal:AbortSignal.timeout(15000)
          });
          const result=await r.json(),token=result?.answer?.formToken??result?.answer?.formtoken;
          if(!r.ok||result.status!=='SUCCESS'||typeof token!=='string'||!token||token.length>100000)throw Error('provider');
          row=await rpc('pe_izipay_cart_qa_claim',{...baseArgs,p_claim:false,p_token:token});
        }catch{return response(req,200,{qa_only:true,reservation:id,state:'creating',expired:row.expired});}
      }
      return response(req,200,{qa_only:true,reservation:id,state:row.state,order_id:row.order_id,expired:row.expired,amount:row.amount,currency:CURRENCY,formToken:row.formToken,publicKey:cfg.publicKey});
    }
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
