(async()=>{
'use strict';
const $=id=>document.getElementById(id),cap=window.Capacitor,plugin=cap?.Plugins?.PushNotifications;
if(!cap?.isNativePlatform?.()||cap.getPlatform()!=='android'||!plugin)return;
const role=window.location?.pathname.includes('/repartidores/')?'rider':document.body.dataset.audience;if(!['merchant','rider'].includes(role))return;
const db=PEBackend.client(),panel=$('application-push-panel'),button=$('application-push-toggle'),out=$('application-push-status')||{};
if(role==='merchant'&&(!panel||!button||!out))return;
let handles=[],busy=false,uid=null,enabled=false,waiter=null,alive=true;
const pref=()=> 'pe_application_notices_v1_'+role+'_'+uid;
function paint(){if(!button)return;button.textContent=enabled?'Desactivar avisos':'Activar avisos';button.disabled=busy;}
async function activateToken(t){
 if(!alive||!waiter||typeof t?.value!=='string')return;
 try{const current=await db.auth.getUser();if(!alive||!waiter||current.error||current.data?.user?.id!==uid)throw Error('La sesión cambió. Vuelve a abrir tus avisos.');const r=await db.rpc('pe_application_push_device_qa',{p_role:role,p_token:t.value});if(r.error||r.data!==true)throw Error(r.error?.message||'Registro no confirmado');enabled=true;localStorage.setItem(pref(),'1');out.textContent='Avisos vinculados a tu cuenta.';}
 catch(e){enabled=false;localStorage.setItem(pref(),'0');out.textContent=e.message;}
 finally{waiter?.();}
}
async function link(interactive){
 if(!alive||busy||!uid)return;busy=true;paint();
 try{
  let perm=await plugin.checkPermissions();if(perm.receive!=='granted'&&interactive)perm=await plugin.requestPermissions();
  if(perm.receive!=='granted'){enabled=false;out.textContent='Permite las notificaciones desde Ajustes de Android.';return;}
  if(!alive)return;
  if(!handles.length){for(const [event,handler] of [['registration',activateToken],['registrationError',()=>{enabled=false;out.textContent='No se pudo registrar el dispositivo.';waiter?.();}]]){const h=await plugin.addListener(event,handler);if(!alive){await h.remove();return;}handles.push(h);}}
  await new Promise((resolve,reject)=>{const timer=setTimeout(()=>{waiter=null;enabled=false;out.textContent='No se confirmó la vinculación. Reintenta.';resolve();},20000);waiter=()=>{clearTimeout(timer);waiter=null;resolve();};plugin.register().catch(e=>{clearTimeout(timer);waiter=null;reject(e);});});
 }catch(e){enabled=false;out.textContent=e.message||'No se pudieron activar los avisos.';}finally{busy=false;paint();}
}
window.addEventListener('pagehide',()=>{alive=false;waiter?.();for(const h of handles)h.remove().catch(()=>{});},{once:true});
if(role==='rider'){
 async function sync(){
  if(busy||!alive)return;
  try{const u=await db.auth.getUser();uid=u.data?.user?.id;if(uid)await link(false);}catch{}
 }
 window.addEventListener('pe-rider-profile',e=>{if(e.detail?.status!=='not_registered')sync()});
 window.addEventListener('pe-notice-permission',sync);
 document.addEventListener('visibilitychange',()=>{if(!document.hidden)sync()});
 await sync();return;
}
try{
 const u=await db.auth.getUser();if(!alive||u.error||!u.data?.user)return;uid=u.data.user.id;
 const app=await db.rpc(role==='merchant'?'pe_merchant_application_qa':'pe_rider_me_qa');
 if(!alive||app.error||!(role==='merchant'?app.data?.review_status:app.data?.status))return;
 // Opt-in is separate; disabling never unregisters the shared Firebase token or work alerts.
 panel.hidden=false;enabled=localStorage.getItem(pref())==='1';paint();
 button.onclick=async()=>{if(busy)return;if(!enabled){await link(true);return;}busy=true;paint();try{const r=await db.rpc('pe_application_push_device_qa',{p_role:role,p_disable:true});if(r.error||r.data!==true)throw Error('No se confirmó la desvinculación.');enabled=false;localStorage.setItem(pref(),'0');out.textContent='Avisos de solicitud desactivados.';}catch(e){out.textContent=e.message;}finally{busy=false;paint();}};
 if(enabled)await link(false);
}catch(e){out.textContent=e.message||'No se pudo verificar la cuenta.';}
})();
