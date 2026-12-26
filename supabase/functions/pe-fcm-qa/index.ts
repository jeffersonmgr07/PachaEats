// Fixed content; never accept recipient, topic, or text from HTTP callers.
const PROJECT="pachaeats-bf627";
const origins=new Set(["https://localhost","http://localhost","capacitor://localhost"]);
const packages:Record<string,string>={customer:"com.pachaeats.cliente.qa",merchant:"com.pachaeats.restaurante.qa",rider:"com.pachaeats.repartidor.qa",superadmin:"com.pachaeats.admin.qa"};
const channels:Record<string,string>={customer:"pe_qa_test",merchant:"pe_merchant_orders_v4",rider:"pe_rider_offers_v4",superadmin:"pe_qa_test"};
const enc=new TextEncoder();
function b64(b:Uint8Array){return btoa(String.fromCharCode(...b)).replace(/=/g,"").replace(/\+/g,"-").replace(/\//g,"_");}
function part(o:unknown){return b64(enc.encode(JSON.stringify(o)));}
class SafeError extends Error{constructor(public code:string,public status=502){super(code);}}
async function jsonFetch(url:string,init:RequestInit){const r=await fetch(url,{...init,signal:AbortSignal.timeout(12000)});let j:any=null;try{j=await r.json();}catch{}return {r,j};}
function env(name:string){const v=Deno.env.get(name);if(!v)throw new SafeError("CONFIG_MISSING",503);return v;}
let cached:{token:string,until:number}|null=null;
async function accessToken(){
 if(cached&&cached.until>Date.now()+60000)return cached.token;
 const project=env("FCM_PROJECT_ID");let a:any;try{a=JSON.parse(env("FCM_SERVICE_ACCOUNT_JSON"));}catch{throw new SafeError("FCM_CONFIG_INVALID",503);}
 if(project!==PROJECT||a.project_id!==PROJECT||a.type!=="service_account"||a.client_email!=="pacha-eats-fcm@pachaeats-bf627.iam.gserviceaccount.com"||typeof a.private_key!=="string")throw new SafeError("FCM_ACCOUNT_MISMATCH",503);
 let key:CryptoKey;try{const raw=Uint8Array.from(atob(a.private_key.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g,"")),x=>x.charCodeAt(0));key=await crypto.subtle.importKey("pkcs8",raw,{name:"RSASSA-PKCS1-v1_5",hash:"SHA-256"},false,["sign"]);}catch{throw new SafeError("FCM_KEY_INVALID",503);}
 const now=Math.floor(Date.now()/1000),jwt=part({alg:"RS256",typ:"JWT"})+"."+part({iss:a.client_email,scope:"https://www.googleapis.com/auth/firebase.messaging",aud:"https://oauth2.googleapis.com/token",iat:now,exp:now+3600});
 const signed=jwt+"."+b64(new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5",key,enc.encode(jwt))));
 const {r,j}=await jsonFetch("https://oauth2.googleapis.com/token",{method:"POST",headers:{"Content-Type":"application/x-www-form-urlencoded"},body:new URLSearchParams({grant_type:"urn:ietf:params:oauth:grant-type:jwt-bearer",assertion:signed})});
 if(!r.ok||typeof j?.access_token!=="string")throw new SafeError("GOOGLE_OAUTH_REJECTED",502);
 cached={token:j.access_token,until:Date.now()+Math.min(Number(j.expires_in)||3600,3600)*1000};return cached.token;
}
async function send(message:Record<string,unknown>,validate:boolean){
 const token=await accessToken();const {r,j}=await jsonFetch("https://fcm.googleapis.com/v1/projects/"+PROJECT+"/messages:send",{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:JSON.stringify({validate_only:validate,message})});
 if(!r.ok){const s=String(j?.error?.status||"");
 if((message.android as any)?.restricted_package_name?.startsWith('com.pachaeats.restaurante')&&j?.error?.details?.some((d:any)=>d.errorCode==='UNREGISTERED'))throw new SafeError("FCM_UNREGISTERED",502);
 throw new SafeError(["PERMISSION_DENIED","UNAUTHENTICATED","INVALID_ARGUMENT","NOT_FOUND","RESOURCE_EXHAUSTED","UNAVAILABLE"].includes(s)?"FCM_"+s:"FCM_SEND_FAILED",502);}
 if(typeof j?.name!=="string")throw new SafeError("FCM_RESPONSE_INVALID");
}
async function rpc(name:string,body:unknown,bearer:string){const key=env("SUPABASE_SERVICE_ROLE_KEY");const {r,j}=await jsonFetch(env("SUPABASE_URL")+"/rest/v1/rpc/"+name,{method:"POST",headers:{apikey:key,Authorization:"Bearer "+bearer,"Content-Type":"application/json"},body:JSON.stringify(body)});return {r,j};}
async function sendToApp(message:any){
 if(!Object.values(packages).includes(message.android.restricted_package_name))throw new SafeError("INVALID_PACKAGE");
 const production={...message,android:{...message.android,restricted_package_name:message.android.restricted_package_name.replace(/\.qa$/,"")}};
 try{await send(production,false);}
 catch(e){
   if(!(e instanceof SafeError)||e.code!=="FCM_INVALID_ARGUMENT")throw e;
   await send(message,false);
 }
}
async function dispatchNotices(){
 const key=env("SUPABASE_SERVICE_ROLE_KEY"),batch=await rpc("pe_notice_claim",{},key);
 if(!batch.r.ok||!Array.isArray(batch.j))throw new SafeError("NOTICE_CLAIM_FAILED");
 const results=await Promise.all(batch.j.map(async(d:any)=>{
  const payout=/^\d{4}-S\d{2}$/.test(d.week)&&/^[1-9]\d{0,18}$/.test(d.net_cents)?String(d.net_cents).padStart(3,'0'):null;
  const content=d.kind==="pickup_ready"&&d.role==="customer"?["¡Tu pedido está listo!","Ya puedes recogerlo en el local."]:
   d.kind==="order_incident"&&d.role==="superadmin"?["Pedido por revisar","Consulta la incidencia en Gestión de pedidos."]:
   d.kind==="payment_recorded"&&["merchant","rider"].includes(d.role)?["Liquidación pagada",payout?"Semana "+d.week+" · S/ "+payout.slice(0,-2)+"."+payout.slice(-2)+". Consulta tus finanzas.":"Revisa el comprobante en tus finanzas."]:null;
  if(!content||typeof d.token!=="string")return false;
  try{
   await sendToApp({token:d.token,notification:{title:content[0],body:content[1]},data:{kind:d.kind,role:d.role,notice_id:String(d.event_id)},android:{priority:d.kind==="payment_recorded"?"NORMAL":"HIGH",ttl:d.kind==="payment_recorded"?"3600s":"120s",restricted_package_name:packages[d.role],notification:{channel_id:"pe_application_notices_v1",tag:"pe-"+d.kind+"-"+d.event_id,sound:"default",visibility:"PRIVATE"}}});
   return (await rpc("pe_notice_finish",{p_id:d.id,p_lease:d.lease},key)).r.ok;
  }catch{return false;}
 }));
 return {claimed:results.length,acknowledged:results.filter(Boolean).length};
}
async function dispatchMerchant(){
 const key=env("SUPABASE_SERVICE_ROLE_KEY"), batch=await rpc("pe_push_claim_merchant_qa",{},key);
 if(!batch.r.ok||!Array.isArray(batch.j))throw new SafeError("QUEUE_CLAIM_FAILED");
 if(batch.j.length===0)return {claimed:0,sent:0,failed:0,acknowledged:0};
 const results=await Promise.all(batch.j.map(async(d:any)=>{
  let outcome="retry";
  try{
   await sendToApp({token:d.token,notification:{title:"¡Nuevo pedido en Pacha Eats!",body:"Tienes un pedido pendiente de confirmar. Abre Mis pedidos."},data:{kind:"merchant_order",order_id:String(d.order)},android:{priority:"HIGH",ttl:"10s",restricted_package_name:packages.merchant,notification:{channel_id:channels.merchant,tag:"pe-order-"+d.order,sound:"pe_order_ring",visibility:"PRIVATE"}}});
   outcome="sent";
  }catch(e){if(e instanceof SafeError&&e.code==="FCM_UNREGISTERED")outcome="unregistered";else if(e instanceof SafeError&&["FCM_NOT_FOUND","FCM_INVALID_ARGUMENT"].includes(e.code))outcome="permanent";}
  let ack=false;try{const finished=await rpc("pe_push_finish_merchant_qa",{p_id:d.id,p_lease:d.lease,p_outcome:outcome},key);ack=finished.r.ok&&finished.j===true;}catch{}
  return {outcome,ack};
 }));
 return {claimed:results.length,sent:results.filter(x=>x.outcome==="sent").length,failed:results.filter(x=>x.outcome!=="sent").length,acknowledged:results.filter(x=>x.ack).length};
}
async function dispatchRider(){
 const key=env("SUPABASE_SERVICE_ROLE_KEY"), batch=await rpc("pe_push_claim_rider_qa",{},key);
 if(!batch.r.ok||!Array.isArray(batch.j))throw new SafeError("RIDER_QUEUE_CLAIM_FAILED");
 const results=await Promise.all(batch.j.map(async(d:any)=>{
  let outcome="retry";
  try{
   await sendToApp({token:d.token,notification:{title:"¡Nuevo servicio en Pacha Eats!",body:"Hay un servicio cerca de ti. Consulta disponibilidad en Mis servicios."},data:{kind:"rider_offer",order_id:String(d.order)},android:{priority:"HIGH",ttl:"10s",restricted_package_name:packages.rider,notification:{channel_id:channels.rider,tag:"pe-offer-"+d.order,sound:"pe_order_ring",visibility:"PRIVATE"}}});
   outcome="sent";
  }catch(e){if(e instanceof SafeError&&["FCM_NOT_FOUND","FCM_INVALID_ARGUMENT"].includes(e.code))outcome="permanent";}
  let ack=false;try{const finished=await rpc("pe_push_finish_rider_qa",{p_id:d.id,p_lease:d.lease,p_outcome:outcome},key);ack=finished.r.ok&&finished.j===true;}catch{}
  return {outcome,ack};
 }));
 return {claimed:results.length,sent:results.filter(x=>x.outcome==="sent").length,failed:results.filter(x=>x.outcome!=="sent").length,acknowledged:results.filter(x=>x.ack).length};
}
// Independent informational queue; fixed event titles, no order alarm or private note content.
async function dispatchApplication(){
 const key=env("SUPABASE_SERVICE_ROLE_KEY"),batch=await rpc("pe_application_push_claim_qa",{},key);
 if(!batch.r.ok||!Array.isArray(batch.j))throw new SafeError("APPLICATION_QUEUE_CLAIM_FAILED");
 const results=await Promise.all(batch.j.map(async(d:any)=>{
  let outcome="retry";
  try{
   if(!["merchant","rider"].includes(d.role)||typeof d.token!=="string"||!["merchant_approved","merchant_rejected","merchant_review","rider_approved","rider_rejected","rider_observation","rider_suspended"].includes(d.event))throw new SafeError("INVALID_APPLICATION_EVENT",400);
   const approved=d.event.endsWith("_approved");
   await sendToApp({token:d.token,notification:{title:approved?"¡Tu solicitud fue aprobada!":"Pacha Eats · Aviso",body:approved?"Abre la aplicación para continuar.":"Tu solicitud tiene una actualización. Consulta tus avisos."},data:{kind:"application_notice",role:d.role,notice_id:String(d.notice)},android:{priority:"NORMAL",ttl:"86400s",restricted_package_name:packages[d.role],notification:{channel_id:"pe_application_notices_v1",tag:"pe-application-"+d.notice,sound:"default",visibility:"PRIVATE"}}});
   outcome="sent";
  }catch(e){if(e instanceof SafeError&&["FCM_NOT_FOUND","FCM_INVALID_ARGUMENT","INVALID_APPLICATION_EVENT"].includes(e.code))outcome="permanent";}
  let ack=false;try{const done=await rpc("pe_application_push_finish_qa",{p_id:d.id,p_lease:d.lease,p_outcome:outcome},key);ack=done.r.ok&&done.j===true;}catch{}
  return {outcome,ack};
 }));
 return {claimed:results.length,sent:results.filter(x=>x.outcome==="sent").length,failed:results.filter(x=>x.outcome!=="sent").length,acknowledged:results.filter(x=>x.ack).length};
}
Deno.serve(async(req)=>{
 const origin=req.headers.get("origin")||"",cors:Record<string,string>={"Content-Type":"application/json","Cache-Control":"no-store","Vary":"Origin"};
 if(origins.has(origin))Object.assign(cors,{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info","Access-Control-Allow-Methods":"POST, OPTIONS"});
 const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:cors});
 if(req.method==="OPTIONS")return new Response(null,{status:origins.has(origin)?204:403,headers:cors});
 if(req.method!=="POST"||(origin&&!origins.has(origin)))return reply({ok:false,code:"FORBIDDEN"},403);
 try{
  const appProbe=req.headers.get("x-pe-notice-probe");
  if(appProbe!==null){
   if(!/^[a-f0-9]{64}$/.test(appProbe))return reply({ok:false,code:"FORBIDDEN"},403);
   const internal=await req.json().catch(()=>null);
   if(!internal||Object.keys(internal).length!==1||internal.mode!=="dispatch_application")return reply({ok:false,code:"BAD_REQUEST"},400);
   const confirmed=await rpc("pe_application_push_consume_qa",{p_nonce:appProbe},env("SUPABASE_SERVICE_ROLE_KEY"));
   if(!confirmed.r.ok||confirmed.j!==true)return reply({ok:false,code:"FORBIDDEN"},403);
   return reply({ok:true,mode:"dispatch_application",...await dispatchApplication()});
  }
  const probe=req.headers.get("x-pe-probe");
  if(probe!==null){
   if(!/^[a-f0-9]{64}$/.test(probe))return reply({ok:false,code:"FORBIDDEN"},403);
   const internal=await req.json().catch(()=>null);
   if(!internal||Object.keys(internal).length!==1||!["validate_only","dispatch_merchant"].includes(internal.mode))return reply({ok:false,code:"BAD_REQUEST"},400);
   const check=await rpc("pe_fcm_consume_qa",{p_secret:probe,p_mode:internal.mode},env("SUPABASE_SERVICE_ROLE_KEY"));
   if(!check.r.ok||check.j!==true)return reply({ok:false,code:"FORBIDDEN"},403);
   if(internal.mode==="dispatch_merchant"){const merchant=await dispatchMerchant();const rider=await dispatchRider();return reply({ok:true,mode:"dispatch_merchant",...merchant,rider,notices:await dispatchNotices()});}
   await send({topic:"pe_internal_validation_only_qa",notification:{title:"Pacha Eats QA",body:"Validación sin entrega"}},true);
   return reply({ok:true,project:PROJECT,mode:"validate_only",delivered:false});
  }
  const auth=req.headers.get("authorization")||"";if(!/^Bearer [\w.-]+$/.test(auth))return reply({ok:false,code:"AUTH_REQUIRED"},401);
  const user=await jsonFetch(env("SUPABASE_URL")+"/auth/v1/user",{headers:{apikey:env("SUPABASE_SERVICE_ROLE_KEY"),Authorization:auth}});
  if(!user.r.ok||typeof user.j?.id!=="string")return reply({ok:false,code:"AUTH_REQUIRED"},401);
  const raw=await req.text();if(raw.length>256)return reply({ok:false,code:"BAD_REQUEST"},400);
  let body:any;try{body=JSON.parse(raw);}catch{return reply({ok:false,code:"BAD_REQUEST"},400);}
  if(body?.mode!=="test"||Object.keys(body).length!==1)return reply({ok:false,code:"BAD_REQUEST"},400);
  const reservation=await rpc("pe_push_reserve_test_qa",{},auth.slice(7));
  if(!reservation.r.ok)return reply({ok:false,code:"DEVICE_NOT_AUTHORIZED"},403);
  const d=reservation.j;if(!d||typeof d.token!=="string"||!packages[d.role])return reply({ok:false,code:"REGISTER_DEVICE_OR_WAIT_45_SECONDS"},429);
  await sendToApp({token:d.token,notification:{title:"Pacha Eats · Prueba",body:"Notificación de prueba. No corresponde a un pedido real."},data:{kind:"qa_test"},android:{priority:"HIGH",ttl:"60s",restricted_package_name:packages[d.role],notification:{channel_id:channels[d.role],tag:"pe-qa-test",visibility:"PRIVATE",...(d.role==="merchant"||d.role==="rider"?{sound:"pe_order_ring"}:{})}}});
  return reply({ok:true,mode:"test",accepted:true});
 }catch(e){return reply({ok:false,code:e instanceof SafeError?e.code:"SERVER_ERROR"},e instanceof SafeError?e.status:502);}
});