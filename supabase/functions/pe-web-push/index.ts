import push from 'npm:web-push@3.6.7';
import {randomBytes} from 'node:crypto';
Deno.serve(async req=>{
 const secret=req.headers.get('x-pe-key');
 if(req.method!=='POST'||!secret||secret.length!==36)return new Response(null,{status:403});
 const key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
 async function work(fields:Record<string,unknown>){
  const r=await fetch(Deno.env.get('SUPABASE_URL')+'/rest/v1/rpc/pe_web_work',{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({p_secret:secret,...fields})});
  if(!r.ok){const code=(await r.json()).code;stage='rpc '+r.status+' '+String(code).slice(0,10);throw Error('rpc');}
  return r.json();
 }
 let stage='keys';
 try{
 const pair=push.generateVAPIDKeys();
 const opts=(keys:any)=>({TTL:120,urgency:'high',vapidDetails:{subject:'mailto:contact@pachaeats.com',...keys}});
 stage='encrypt';
 push.generateRequestDetails({endpoint:'https://web.push.apple.com/test',keys:{p256dh:pair.publicKey,auth:randomBytes(16).toString('base64url')}},'{}',opts(pair));
 stage='claim';
 const {keys,jobs}=await work({p_keys:pair});
 stage='deliver';
 const results=await Promise.all(jobs.map(async ({device_id,event,subscription,app_role,kind}:any)=>{
 let status=0;
 try{
 const endpoint=new URL(subscription.endpoint);
 if(endpoint.protocol!=='https:'||!/(^|\\.)push\\.apple\\.com$/.test(endpoint.hostname))throw Error();
 const m=push.generateRequestDetails(subscription,JSON.stringify({role:app_role==='superadmin'?'admin':app_role,kind,event}),opts(keys));
 const headers=new Headers(m.headers);headers.delete('content-length');
 const r=await fetch(endpoint,{method:'POST',headers,body:new Uint8Array(m.body),redirect:'error',signal:AbortSignal.timeout(8000)});
 status=r.status;await r.body?.cancel();
 }catch{}
 return {device_id,event,ok:status>=200&&status<300,gone:status===404||status===410};
 }));
 if(results.length)await work({p_results:results});
 return Response.json({sent:results.filter(r=>r.ok).length,total:results.length});
 }catch{return Response.json({stage},{status:500})}
});