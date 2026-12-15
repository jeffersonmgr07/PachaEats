import { createClient } from 'npm:@supabase/supabase-js@2.95.0';
// Sandbox only: verifies TikTok Login Kit. Does not issue Supabase sessions or modify users.
const callback = 'https://wxuovtlutdxudjztxqog.supabase.co/functions/v1/tiktok-auth/callback';
const qaPage = 'https://pachaeats.com/preview/clientes/tiktok-sandbox.html';
const allowedOrigin = 'https://pachaeats.com';
function api(body,status=200){return new Response(JSON.stringify(body),{status,headers:{'Content-Type':'application/json','Cache-Control':'no-store','Access-Control-Allow-Origin':allowedOrigin,'Vary':'Origin','X-Content-Type-Options':'nosniff'}});}
function service(){
 const key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY'),url=Deno.env.get('SUPABASE_URL');
 if(!key||!url)throw Error('Service credentials unavailable');
 return createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false}});
}
async function hash(v){return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(v))),x=>x.toString(16).padStart(2,'0')).join('');}
function randomHex(){return Array.from(crypto.getRandomValues(new Uint8Array(32)),x=>x.toString(16).padStart(2,'0')).join('');}
const hex64=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
const cookieName = '__Host-pe_tiktok_sandbox_state';
const baseHeaders = {'Cache-Control':'no-store','Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff','Content-Type':'text/plain; charset=utf-8'};
const cookieAttrs = '; Path=/; HttpOnly; Secure; SameSite=Lax';
function reply(message,status=200,clear=false){
  const headers=new Headers(baseHeaders);
  if(clear) headers.set('Set-Cookie',cookieName+'=; Max-Age=0'+cookieAttrs);
  return new Response(message,{status,headers});
}
function configured(){
  const key=Deno.env.get('TIKTOK_CLIENT_KEY')?.trim();
  const secret=Deno.env.get('TIKTOK_CLIENT_SECRET')?.trim();
  const redirect=Deno.env.get('TIKTOK_REDIRECT_URI')?.trim();
  return key&&secret&&redirect===callback?{key,secret,redirect}:null;
}
const encoder=new TextEncoder();
async function signature(value,secret){
  const k=await crypto.subtle.importKey('raw',encoder.encode(secret),{name:'HMAC',hash:'SHA-256'},false,['sign']);
  return Array.from(new Uint8Array(await crypto.subtle.sign('HMAC',k,encoder.encode('pe-tiktok-sandbox:'+value))),x=>x.toString(16).padStart(2,'0')).join('');
}
function equal(a,b){
  if(a.length!==b.length)return false;
  let diff=0;for(let i=0;i<a.length;i++)diff|=a.charCodeAt(i)^b.charCodeAt(i);return diff===0;
}
async function stateValid(req,state,secret){
  const cookie=(req.headers.get('cookie')||'').split(';').map(x=>x.trim()).find(x=>x.startsWith(cookieName+'='))?.slice(cookieName.length+1)||'';
  if(!/^[0-9]{10,13}\.[0-9a-f]{64}\.(?:none|[0-9a-f]{64})\.[0-9a-f]{64}$/.test(state)||!equal(cookie,state))return false;
  const [time,nonce,challenge,mac]=state.split('.');
  const age=Date.now()-Number(time);
  if(age<0||age>300000)return false;
  return equal(mac,await signature(time+'.'+nonce+'.'+challenge,secret));
}
Deno.serve(async req=>{
  try{
    const url=new URL(req.url);
    const route=url.pathname.split('/').filter(Boolean).pop();
    if(route==='link'){
      if(req.headers.get('origin')!==allowedOrigin)return api({error:'origin'},403);
      if(req.method==='OPTIONS')return new Response(null,{status:204,headers:{'Access-Control-Allow-Origin':allowedOrigin,'Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Allow-Headers':'authorization, content-type','Vary':'Origin'}});
      if(req.method!=='POST')return api({error:'method'},405);
      const token=req.headers.get('authorization')||'';
      if(!token.startsWith('Bearer ')||token.length>8192)return api({error:'auth'},401);
      if(Number(req.headers.get('content-length')||0)>2048)return api({error:'invalid'},400);
      const raw=await req.text();if(raw.length>2048)return api({error:'invalid'},400);
      const body=JSON.parse(raw);if(!hex64(body.proof)||!hex64(body.verifier))return api({error:'invalid'},400);
      const db=service();
      const {data:userData,error:userError}=await db.auth.getUser(token.slice(7));
      if(userError||!userData?.user)return api({error:'auth'},401);
      const {data,error}=await db.rpc('pe_tiktok_sandbox_link_op',{p_action:'link',p_proof:await hash(body.proof),p_challenge:await hash(body.verifier),p_identity:null,p_user:userData.user.id});
      if(error)return api({error:'server'},500);
      return data==='linked'?api({status:'linked'}):api({error:data},data==='customer_required'?403:409);
    }
    if(req.method!=='GET')return reply('Método no permitido.',405);
    const config=configured();
    if(route==='health')return reply(config?'TikTok Sandbox: configuración presente. No se han validado las credenciales contra TikTok.':'TikTok Sandbox: faltan secretos o el Redirect URI no coincide.',config?200:503);
    if(route!=='start'&&route!=='callback')return reply('Ruta no encontrada.',404);
    if(!config)return reply('Configuración de TikTok Sandbox incompleta.',503);
    if(route==='start'){
      const nonce=Array.from(crypto.getRandomValues(new Uint8Array(32)),x=>x.toString(16).padStart(2,'0')).join('');
      const challenge=url.searchParams.get('challenge')||'none';
      if(challenge!=='none'&&!hex64(challenge))return reply('Solicitud inválida.',400);
      const value=Date.now()+'.'+nonce+'.'+challenge;
      const state=value+'.'+await signature(value,config.secret);
      const authorize=new URL('https://www.tiktok.com/v2/auth/authorize/');
      authorize.search=new URLSearchParams({client_key:config.key,response_type:'code',scope:'user.info.basic',redirect_uri:config.redirect,state,disable_auto_auth:'1'}).toString();
      const headers=new Headers(baseHeaders);
      headers.set('Location',authorize.href);
      headers.set('Set-Cookie',cookieName+'='+state+'; Max-Age=300'+cookieAttrs);
      return new Response(null,{status:302,headers});
    }
    if(url.searchParams.getAll('state').length!==1||!await stateValid(req,url.searchParams.get('state')||'',config.secret))return reply('Prueba cancelada: estado de seguridad inválido o vencido. Inicia nuevamente.',400,true);
    if(url.searchParams.has('error'))return reply('TikTok no autorizó la prueba. Comprueba la cuenta de prueba del Sandbox e inténtalo nuevamente.',400,true);
    const code=url.searchParams.get('code');
    if(!code||code.length>4096||url.searchParams.getAll('code').length!==1)return reply('No se recibió un código válido.',400,true);
    const tokenRes=await fetch('https://open.tiktokapis.com/v2/oauth/token/',{method:'POST',redirect:'error',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:new URLSearchParams({client_key:config.key,client_secret:config.secret,code,grant_type:'authorization_code',redirect_uri:config.redirect}),signal:AbortSignal.timeout(12000)});
    const token=await tokenRes.json();
    if(!tokenRes.ok||token.error||typeof token.access_token!=='string'||typeof token.open_id!=='string'||!String(token.scope||'').split(',').includes('user.info.basic'))return reply('TikTok rechazó el intercambio de código o falta el permiso básico. Revisa las credenciales del Sandbox y el Redirect URI.',502,true);
    const profileRes=await fetch('https://open.tiktokapis.com/v2/user/info/?fields=open_id',{redirect:'error',headers:{Authorization:'Bearer '+token.access_token},signal:AbortSignal.timeout(12000)});
    const profile=await profileRes.json();
    if(!profileRes.ok||profile.error?.code!=='ok'||profile.data?.user?.open_id!==token.open_id)return reply('TikTok autorizó el acceso, pero no se pudo verificar el identificador de perfil.',502,true);
    // Tokens are never persisted, logged or returned to the browser.
    const challenge=url.searchParams.get('state').split('.')[2];
    if(challenge!=='none'){
      const proof=randomHex();
      const db=service();
      const identity=await hash('tiktok-sandbox:'+config.key+':'+token.open_id);
      const {data,error}=await db.rpc('pe_tiktok_sandbox_link_op',{p_action:'issue',p_proof:await hash(proof),p_challenge:challenge,p_identity:identity,p_user:null});
      if(error||data!=='issued')return reply('No se pudo preparar la vinculación. Intenta de nuevo.',502,true);
      const headers=new Headers(baseHeaders);
      headers.set('Location',qaPage+'#proof='+proof);
      headers.set('Set-Cookie',cookieName+'=; Max-Age=0'+cookieAttrs);
      return new Response(null,{status:302,headers});
    }
    return reply('Pacha Eats — TikTok Sandbox\n\nAutorización de TikTok y verificación del perfil correctas.\n\nEsta prueba no crea una cuenta ni inicia sesión en Pacha Eats. Puedes cerrar esta pestaña.',200,true);
  }catch{if(new URL(req.url).pathname.endsWith('/link'))return api({error:'server'},502);return reply('No se pudo completar la prueba de TikTok. Intenta nuevamente.',502,true);}
});
