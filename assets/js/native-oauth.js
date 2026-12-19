(function(){
 'use strict';
 const role=document.currentScript?.dataset.role;
 const ids={customer:'com.pachaeats.cliente.qa',merchant:'com.pachaeats.restaurante.qa',rider:'com.pachaeats.repartidor.qa'};
 const paths={customer:'/clientes/login.html',merchant:'/restaurantes/portal.html',rider:'/repartidores/login.html'};
 if(!ids[role]||!window.Capacitor?.isNativePlatform?.()||window.Capacitor.getPlatform()!=='android')return;
 const bridge=window.Capacitor.Plugins.SocialAuth;
 if(!bridge)return;
 const key='pe_oauth_pending_'+role,callbackKey=key+'_callback',storageKey=key+'_session',redirect=ids[role]+'://auth/callback';
 const safeNext=x=>role==='customer'&&['orders','addresses','addresses-cart'].includes(x)?x:'';
 function pending(){try{const p=JSON.parse(localStorage.getItem(key)||'null');return p&&Date.now()-p.time>=0&&Date.now()-p.time<600000?p:null;}catch{return null;}}
 function clear(){localStorage.removeItem(key);sessionStorage.removeItem(callbackKey);localStorage.removeItem(storageKey);localStorage.removeItem(storageKey+'-code-verifier');}
 function client(){const c=window.PE_CONFIG;return window.supabase.createClient(c.supabaseUrl,c.supabasePublishableKey,{auth:{storageKey,flowType:'pkce',persistSession:true,autoRefreshToken:false,detectSessionInUrl:false}});}
 function loginPath(next){const target=new URL(paths[role],location.origin);if(safeNext(next))target.searchParams.set('next',next);return target.href;}
 let consuming=false,retry=false;
 async function consume(){
  if(consuming){retry=true;return;}consuming=true;
  try{
   const result=await bridge.consume();if(!result?.url)return;
   const p=pending(),url=new URL(result.url);
   if(!p||url.protocol!==ids[role]+':'||url.host!=='auth'||url.username||url.password||url.pathname!=='/callback'||url.hash)return;
   const code=url.searchParams.get('code');
   // Only PKCE authorization codes are accepted; never access or refresh tokens from a deep link.
   sessionStorage.setItem(callbackKey,JSON.stringify({code:code||'',next:safeNext(p.next)}));
   location.replace(loginPath(p.next));
  }catch{}finally{consuming=false;if(retry){retry=false;consume();}}
 }
 async function start(provider){
  const allowed=role==='customer'?['google','facebook',...(window.PE_CONFIG?.socialTikTokEnabled===true?['custom:tiktok']:[])]:['google',...(role==='merchant'&&window.PE_CONFIG?.socialMicrosoftEnabled===true?['azure']:[])];
  if(!allowed.includes(provider))throw Error('Proveedor no permitido');
  clear();const next=safeNext(new URLSearchParams(location.search).get('next'));
  localStorage.setItem(key,JSON.stringify({time:Date.now(),next}));
  try{
   const db=client(),r=await db.auth.signInWithOAuth({provider,options:{redirectTo:redirect,skipBrowserRedirect:true,...(provider==='azure'?{scopes:'email'}:{})}});
   if(r.error||!r.data?.url)throw Error('OAuth no disponible');
   const url=new URL(r.data.url);
   if(url.protocol!=='https:'||url.origin!==new URL(window.PE_CONFIG.supabaseUrl).origin||url.pathname!=='/auth/v1/authorize')throw Error('Destino OAuth no válido');
   await bridge.open({url:url.href});
  }catch(e){clear();throw e;}
 }
 async function complete(db,status){
  const raw=sessionStorage.getItem(callbackKey);if(!raw)return;
  sessionStorage.removeItem(callbackKey);
  try{
   const result=JSON.parse(raw);
   if(!pending()||!result.code)throw Error('El acceso fue cancelado o venció.');
   status('Verificando tu acceso…');
   const oauth=client(),exchange=await oauth.auth.exchangeCodeForSession(result.code);
   const session=exchange.data?.session;
   if(exchange.error||!session)throw Error('No se pudo verificar el acceso.');
   const transfer=await db.auth.setSession({access_token:session.access_token,refresh_token:session.refresh_token});
   if(transfer.error)throw Error('No se pudo restaurar la sesión.');
   // The login page restores the role and original destination after setSession.
   clear();
  }catch{clear();status('No se pudo completar el acceso. Intenta otra vez o utiliza tu correo.');}
 }
 window.PENativeOAuth=Object.freeze({start,complete});
 bridge.addListener('callback',consume).then(consume).catch(()=>{});
})();

