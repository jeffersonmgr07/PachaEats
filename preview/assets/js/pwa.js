(function(){'use strict';const script=document.currentScript;if(!script)return;const root=new URL('../../',script.src);const native=()=>!!window.Capacitor?.isNativePlatform?.();const installed=()=>native()||window.matchMedia('(display-mode: standalone)').matches||navigator.standalone===true;let prompt=null,reg=null,updating=false,controlled=!!navigator.serviceWorker?.controller;const $=id=>document.getElementById(id);
function notice(id,text,action,label){let box=$(id);if(!box){box=document.createElement('div');box.id=id;box.className='pe-pwa-notice'+(id==='pe-pwa-update'?' update':'');box.setAttribute('role','status');box.append(document.createElement('span'));if(action){const b=document.createElement('button');b.type='button';b.textContent=label;b.onclick=action;box.append(b);}document.body.append(box);}box.firstElementChild.textContent=text;box.hidden=false;}
function connectivity(){if(!navigator.onLine)notice('pe-pwa-offline','Sin conexión. Los pedidos, pagos y servicios necesitan Internet.');else if($('pe-pwa-offline'))$('pe-pwa-offline').hidden=true;}
function state(){const b=$('pe-install-button'),p=$('pe-install-status');if(!b||!p)return;b.hidden=installed()||!prompt;p.textContent=installed()?'Estás usando la aplicación instalada.':prompt?'Instala la aplicación para abrirla desde tu pantalla de inicio.':'Usa la opción de instalación de tu navegador, si está disponible.';}
window.addEventListener('beforeinstallprompt',e=>{if(!$('pe-install-button'))return;e.preventDefault();prompt=e;state();});window.addEventListener('appinstalled',()=>{prompt=null;state();});window.addEventListener('online',connectivity);window.addEventListener('offline',connectivity);window.addEventListener('pageshow',()=>{connectivity();state();});
async function install(){if(!prompt)return;const p=prompt;prompt=null;try{await p.prompt();await p.userChoice;}catch{}state();}
function offer(){if(!reg?.waiting||!controlled)return;notice('pe-pwa-update','Hay una versión nueva. Actualiza cuando termines tu operación.',()=>{if(!reg.waiting||!confirm('¿Actualizar Pacha Eats ahora? Guarda los cambios antes de continuar.'))return;updating=true;reg.waiting.postMessage({type:'PE_ACTIVATE_UPDATE'});},'Actualizar');}
async function register(){if(native()||!('serviceWorker'in navigator)||!window.isSecureContext)return;try{reg=await navigator.serviceWorker.register(new URL('sw.js',root),{scope:root.pathname,updateViaCache:'none'});offer();reg.addEventListener('updatefound',()=>{const w=reg.installing;w?.addEventListener('statechange',()=>{if(w.state==='installed')offer();});});navigator.serviceWorker.addEventListener('controllerchange',()=>{controlled=true;if(updating){updating=false;location.reload();}else if($('pe-pwa-update'))$('pe-pwa-update').hidden=true;});}catch(e){console.warn('Pacha Eats: registro PWA no disponible',e.name);}}
function init(){connectivity();state();if($('pe-install-button'))$('pe-install-button').onclick=install;register();}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();

// Inicio independiente para cada aplicación de la pantalla de inicio.
async function appleAlerts(){
 if(native()||!installed()||!(/iPhone|iPad|iPod/.test(navigator.userAgent)||navigator.platform==='MacIntel'&&navigator.maxTouchPoints>1)||!window.PEBackend?.live||!window.Notification||!window.PushManager)return;
 const match=document.querySelector('link[rel=manifest]')?.href.match(/manifest-(customer|merchant|rider|admin)\.webmanifest/);
 if(!match)return;
 const role=match[1]==='admin'?'superadmin':match[1],db=PEBackend.client();
 const box=document.createElement('aside'),btn=document.createElement('button'),close=document.createElement('button');
 box.style.cssText='position:fixed;z-index:99998;bottom:calc(82px + env(safe-area-inset-bottom));left:50%;transform:translateX(-50%);width:min(90vw,365px);padding:8px;background:white;border-radius:18px;box-shadow:0 3px 22px #0003;display:flex;gap:6px';
 btn.style.cssText='flex:1;padding:12px;color:white;background:#df210d;border:0;border-radius:12px;font:600 15px system-ui';
 close.style.cssText='background:white;color:#333;border:0;padding:10px;font-size:23px';
 close.textContent='×';close.setAttribute('aria-label','Cerrar');close.onclick=()=>box.remove();box.append(btn,close);
 let active='',busy=false;
 function show(label){btn.textContent=label;document.body.append(box)}
 async function sync(session){
  const id=session?.user?.id||'';
  if(!id){active='';box.remove();return}
  if(active===id)return;
  active=id;
  const rpc=async sub=>{
   const r=await db.rpc('pe_web_register',{p_role:role,p_sub:sub?.toJSON()||null});
   if(r.error||!r.data)throw Error();return r.data;
  };
  let reg,key;
  async function save(sub,interactive){
   await rpc(sub);
   box.remove();
   if(interactive)await reg.showNotification('Pacha Eats',{body:'Notificaciones activadas en este dispositivo.',data:{role:match[1]}});
  }
  btn.onclick=async()=>{
   if(busy)return;
   if(Notification.permission==='denied'){show('Permite los avisos en Ajustes → Notificaciones y vuelve a abrir la app');return}
   if(!key){active='';return sync(session)}
   busy=true;
   try{
    const sub=await reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:key});
    await save(sub,true);
   }catch{show(Notification.permission==='denied'?'Revisa Ajustes → Notificaciones':'Reintentar activación de avisos')}
   finally{busy=false}
  };
  try{
   reg=await navigator.serviceWorker.ready;
   const b64=(await rpc()).replace(/-/g,'+').replace(/_/g,'/');
   if(active!==id)return;
   key=Uint8Array.from(atob(b64),c=>c.charCodeAt(0));
   const sub=await reg.pushManager.getSubscription();
   if(sub&&Notification.permission==='granted')await save(sub,false);
   else show('Activar notificaciones');
  }catch{if(active===id)show('Reintentar activación de avisos')}
 }
 db.auth.onAuthStateChange((event,s)=>setTimeout(()=>sync(s),0));
}
window.addEventListener('load',()=>appleAlerts().catch(()=>{}),{once:true});
})();