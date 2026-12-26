(()=>{'use strict';
const root=window,$=id=>document.getElementById(id),cap=root.Capacitor,plugin=cap?.Plugins?.PushNotifications,entry=document.body.dataset.entry||location.pathname;
const role=document.body.dataset.role|| (entry.includes('/restaurantes/')?'merchant':entry.includes('/repartidores/')?'rider':entry.includes('/admin/')?'superadmin':'customer');
const keys={customer:'pe_supabase_auth_v1',merchant:'pe_merchant_auth_v1',rider:'pe_rider_auth_v1',superadmin:'pe_admin_auth_v1'};
const config=root.PE_CONFIG,diagnostic=!!$('push-status'),standalone=!!$('return-app');let db,uid=null,linked=false,enabled=false,busy=false,initialized=false,registered=false,waiter=null,handles=[],lastUser=null,ready=false,restoring=false;
const status=t=>{if(diagnostic)$('push-status').textContent=t;};
const pref=()=> 'pe_push_enabled_v2_'+role+'_'+uid;
function paint(){if(!diagnostic)return;const toggle=$('push-toggle');toggle.checked=enabled;toggle.disabled=busy||!ready;}
if($('check-sound')){
 const button=$('check-sound'),message=$('sound-message');
 const audio=new Audio('/assets/pe_order_ring.wav');
 audio.preload='none';
 const reset=()=>{button.textContent='Comprobar sonido';};
 audio.onended=reset;
 function stopSound(){audio.pause();audio.currentTime=0;reset();}
 button.onclick=async()=>{
  if(!audio.paused){stopSound();return;}
  try{await audio.play();button.textContent='Detener sonido';message.textContent='El volumen de las notificaciones se ajusta en Android.';}
  catch{reset();message.textContent='No se pudo reproducir el sonido. Revisa el volumen e inténtalo de nuevo.';}
 };
 document.addEventListener('visibilitychange',()=>{if(document.hidden)stopSound();});
 root.addEventListener('pagehide',stopSound);
}
if(!cap?.isNativePlatform?.()||cap.getPlatform()!=='android'||!plugin||!root.supabase?.createClient||!config){status('Disponible en Android.');if(diagnostic)for(const id of ['push-toggle'])if($(id))$(id).disabled=true;return;}
db=standalone?root.supabase.createClient(config.supabaseUrl,config.supabasePublishableKey,{auth:{storageKey:keys[role],persistSession:true,autoRefreshToken:true,detectSessionInUrl:false}}):root.PEBackend?.client();
if(!db){status('No se pudo iniciar la configuración. Vuelve a abrir la aplicación.');return;}
async function getUser(){const u=await db.auth.getUser();if(u.error||!u.data?.user)return null;const rr=await db.rpc('pe_my_role');if(rr.error||(rr.data!==role&&!(rr.data==='customer'&&['merchant','rider'].includes(role))))return null;return u.data.user;}
async function linkToken(t){if(!enabled||!uid||typeof t?.value!=='string')return;try{const result=await db.rpc('pe_push_device_qa',{p_token:t.value,p_app_role:role,p_disable:false});if(result.error||result.data!==true)throw Error('No se pudo vincular el dispositivo.');linked=true;localStorage.setItem(pref(),'1');status('Notificaciones activas. Se conservarán al cerrar y volver a abrir la aplicación.');}catch(e){linked=false;status(e.message||'No se pudo registrar el dispositivo.');}finally{waiter?.();paint();}}
async function listeners(){if(handles.length)return;handles.push(await plugin.addListener('registration',linkToken),await plugin.addListener('registrationError',()=>{linked=false;registered=false;status('No se pudo registrar el dispositivo. Revisa Internet y vuelve a intentar.');waiter?.();paint();}));if(diagnostic&&$('push-received'))handles.push(await plugin.addListener('pushNotificationReceived',()=>{$('push-received').textContent='Notificación recibida · '+new Date().toLocaleTimeString('es-PE');}));}
async function register(interactive=false){if(busy||!uid)return;busy=true;paint();try{let perm=await plugin.checkPermissions();if(perm.receive!=='granted'&&interactive)perm=await plugin.requestPermissions();if(perm.receive!=='granted'){enabled=false;linked=false;registered=false;status('Permite las notificaciones en los ajustes de Android.');return;}if(plugin.createChannel)await plugin.createChannel({id:'pe_application_notices_v1',name:'Avisos de Pacha Eats',importance:4,visibility:0,vibration:true}).catch(()=>{});
 enabled=true;linked=false;await listeners();status('Vinculando dispositivo…');await new Promise((resolve,reject)=>{const timer=setTimeout(()=>{waiter=null;resolve();},20000);waiter=()=>{clearTimeout(timer);waiter=null;resolve();};plugin.register().catch(e=>{clearTimeout(timer);waiter=null;reject(e);});});registered=linked;if(!linked){enabled=false;status('No se confirmó el registro. Vuelve a activar las notificaciones para reintentar.');}}catch{enabled=false;registered=false;linked=false;status('No se confirmó el registro. Reintenta.');}finally{busy=false;paint();}}
async function restore(){if(busy||restoring)return;restoring=true;try{const u=await getUser();if(!u){ready=false;paint();status('No se pudo confirmar tu cuenta. Verifica tu conexión o inicia sesión.');return;}uid=u.id;ready=true;if(lastUser!==uid){lastUser=uid;initialized=false;registered=false;linked=false;}if(!standalone&&location.pathname.endsWith('/portal.html')&&['merchant','rider'].includes(role)&&root.PENativeOnboarding){
 const token=(await db.auth.getSession()).data.session?.access_token;
 const sid=token&&JSON.parse(atob(token.split('.')[1].replace(/-/g,'+').replace(/_/g,'/'))).session_id;
 const handled=await root.PENativeOnboarding.show({role,session:sid,apply:async settings=>{
  let notifications=false,location=false;
  if(settings.notifications&&((await db.rpc('pe_my_role')).data!==role)){notifications=(await plugin.requestPermissions()).receive==='granted';localStorage.setItem(pref(),notifications?'1':'0');}else if(settings.notifications){
   await register(true);
   notifications=(await plugin.checkPermissions()).receive==='granted';
   if(!notifications){enabled=false;localStorage.setItem(pref(),'0');}
  }else{await stop();localStorage.setItem(pref(),'0');enabled=false;}
  if(role==='rider'&&settings.location){const p=await cap.Plugins.RiderLocation?.requestLocationAccess?.();location=p?.granted===true;}
  if(role==='merchant'&&settings.location){try{await cap.Plugins.MerchantLocation.getCurrentPosition();location=true;}catch{location=false;}}
  return {notifications,location};
 }});
 if(handled){initialized=true;paint();if(diagnostic&&!linked&&$('push-status').textContent==='Consultando configuración…')status('Notificaciones desactivadas.');return;}
}
if(initialized&&registered){
 if((await plugin.checkPermissions()).receive==='granted')return;
 registered=false;enabled=false;linked=false;paint();
}const stored=localStorage.getItem(pref());const result=await db.rpc('pe_push_status_qa');if(result.error){status('No se pudo consultar la configuración. Reintenta al volver a abrir esta sección.');paint();return;}enabled=stored==='1'||(stored===null&&result.data===true);if(stored==='0'){if(result.data===true)await db.rpc('pe_push_device_qa',{p_disable:true});enabled=false;linked=false;initialized=true;status('Notificaciones desactivadas.');paint();return;}initialized=true;if(enabled){await register(false);}else{status('Notificaciones desactivadas. Actívalas una sola vez.');paint();}}catch{status('No se pudo consultar la configuración. Comprueba tu conexión.');paint();}finally{restoring=false;}}
async function stop(){if(!uid||busy)return;busy=true;paint();try{const q=await db.rpc('pe_push_device_qa',{p_disable:true});if(q.error||q.data!==true)throw Error();localStorage.setItem(pref(),'0');enabled=false;linked=false;registered=false;await plugin.unregister();await plugin.removeAllDeliveredNotifications();status('Notificaciones desactivadas.');}catch{status('No se confirmó la desactivación. Comprueba tu conexión y reintenta.');}finally{busy=false;paint();}}
if(diagnostic){
if(role==='rider'&&cap.Plugins.RiderLocation&&$('rider-location-settings')){
 const loc=cap.Plugins.RiderLocation,section=$('rider-location-settings'),button=$('rider-location-enable'),out=$('rider-location-status');section.hidden=false;
 async function paintLocation(){try{const r=await loc.checkLocationAccess();out.textContent=r.granted?'Ubicación precisa permitida.':'Ubicación precisa no permitida.';button.disabled=false;button.checked=!!r.granted;button.dataset.granted=String(r.granted);}catch{out.textContent='No se pudo consultar el permiso.';}}
 button.onchange=async()=>{button.checked=button.dataset.granted==='true';button.disabled=true;try{if(button.dataset.granted==='true'){await loc.openLocationSettings();return;}const r=await loc.requestLocationAccess();if(!r.granted)await loc.openLocationSettings();}catch(e){out.textContent=e.message;}finally{await paintLocation();}};
 paintLocation();root.addEventListener('focus',paintLocation);document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible')paintLocation();});
}
const back=$('return-app');try{const u=new URL(document.referrer),allowed={customer:['/index.html','/clientes/perfil.html','/clientes/notificaciones.html','/clientes/direcciones.html','/clientes/favoritos.html','/clientes/soporte.html','/clientes/politicas.html','/checkout.html','/seguimiento-pedido.html'],rider:['/repartidores/portal.html','/repartidores/finanzas.html'],merchant:['/restaurantes/portal.html','/restaurantes/pedidos-qa.html','/restaurantes/finanzas.html'],superadmin:['/admin/portal.html','/admin/entidades.html','/admin/finanzas.html','/admin/politicas.html','/admin/repartidores-qa.html','/admin/soporte.html','/admin/reclamaciones.html']};if(u.origin===location.origin&&allowed[role]?.includes(u.pathname))back.href=u.pathname+u.search;}catch{}
$('push-toggle').onchange=async e=>{const next=e.currentTarget.checked;paint();if(busy||!ready)return;if(next){busy=true;paint();try{const u=await getUser();if(!u){status('No se pudo confirmar tu sesión.');return;}uid=u.id;busy=false;await register(true);}catch{status('No se pudo confirmar tu sesión.');}finally{busy=false;paint();}}else await stop();};
const logout=$('settings-logout');if(logout)logout.onclick=async()=>{if(busy)return;logout.disabled=true;try{if(role==='rider'){try{await root.Capacitor?.Plugins?.RiderLocation?.stop?.();}catch{}try{await db.rpc('pe_rider_presence_qa',{p_online:false});}catch{}sessionStorage.removeItem('pe_rider_online_intent_v2');}try{await db.rpc('pe_push_device_qa',{p_disable:true});}catch{}try{await plugin.unregister();}catch{}const x=await db.auth.signOut({scope:'local'});if(x.error)throw x.error;location.replace({rider:'/repartidores/login.html',merchant:'/restaurantes/portal.html',customer:'/clientes/login.html',superadmin:'/admin/login.html'}[role]);}catch{status('No se pudo cerrar la sesión. Reintenta.');logout.disabled=false;}};


}
restore();root.addEventListener('pe-operational-ready',()=>{if(!initialized||!registered&&enabled&&!busy)restore();});document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible'&&!busy)restore();});db.auth.onAuthStateChange(event=>{if(event==='SIGNED_OUT'){enabled=false;linked=false;registered=false;initialized=false;uid=null;ready=false;paint();}else if(event==='SIGNED_IN')setTimeout(restore,0);});
root.addEventListener('pagehide',()=>{for(const h of handles)h.remove().catch(()=>{});},{once:true});
})();
