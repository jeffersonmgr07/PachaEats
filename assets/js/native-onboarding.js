(function(root){'use strict';
const roles=['merchant','rider'];
function warnings(role,settings){
 const result=[];
 if(!settings.notifications)result.push(role==='merchant'?'No recibirás alertas sonoras de nuevos pedidos.':'No recibirás alertas de nuevas solicitudes de entrega.');
 if(role==='rider'&&!settings.location)result.push('Sin ubicación precisa no podrás conectarte para recibir servicios cercanos.');
 return result;
}
if(typeof module!=='undefined'&&module.exports){module.exports={warnings};return;}
let pending=null,completed=false;
const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n;};
async function show({role,apply,session}){
 if(!roles.includes(role))return false;
 const cap=root.Capacitor,install=cap?.Plugins?.InstallPreferences;if(!install||cap.getPlatform()!=='android')return false;
 const marker='pe_onboard_'+role;
 if(session?localStorage.getItem(marker)===session:completed)return false;
 if(pending)return pending;
 pending=(async()=>{
  const state=await install.status();if(!session&&state.completed){completed=true;return false;}
  return new Promise((resolve,reject)=>{
   const dialog=el('dialog',undefined,'pe-install-permissions');
   const css=el('style');css.textContent='.pe-install-permissions{position:fixed;inset:0;margin:auto;width:min(92vw,410px);max-height:85dvh;overflow:auto;border:1px solid #e4e4e8;background:#fff;color:#20212a;border-radius:20px;padding:24px;box-shadow:0 18px 64px #0004;font:15px system-ui,sans-serif}.pe-install-permissions::backdrop{background:#15151c99}.pe-install-permissions h2{font-size:22px;line-height:1.2;margin:0 0 10px}.pe-install-permissions p{line-height:1.5;font-size:14px;color:#555;margin:0 0 14px}.pe-install-permissions label{display:flex;align-items:center;justify-content:space-between;gap:14px;border:1px solid #e4e4e8;border-radius:14px;padding:13px;margin:10px 0;color:#20212a}.pe-install-permissions label strong,.pe-install-permissions label small{display:block;text-align:left}.pe-install-permissions label small{font-size:12px;color:#62626b;margin-top:5px}.pe-install-permissions label input{appearance:none;-webkit-appearance:none;flex:0 0 46px;width:46px;height:26px;border:0;border-radius:24px;background:#d0d0d5;position:relative;cursor:pointer;margin:0;padding:0}.pe-install-permissions label input:checked{background:#168447}.pe-install-permissions label input:before{content:"";position:absolute;left:3px;top:3px;width:20px;height:20px;background:#fff;border-radius:50%;box-shadow:0 1px 3px #0002}.pe-install-permissions label input:checked:before{left:23px}.pe-install-permissions button{width:100%;border:1px solid #ddd;border-radius:12px;font:700 14px system-ui;padding:13px;margin:5px 0;background:#fff;color:#222}.pe-install-permissions .primary{background:#e21f0c;color:#fff;border-color:#e21f0c}.pe-install-permissions button:disabled{opacity:.55}.pe-install-permissions .permission-warning{background:#fff3ef;border:1px solid #f5cfc6;padding:12px;border-radius:12px;color:#8b2718}';
   const panel=el('div'),title=el('h2','Configura tu aplicación'),intro=el('p',role==='rider'?'Activa los permisos recomendados para recibir solicitudes y utilizar la ubicación cuando decidas conectarte.':'Activa las notificaciones para atender tus pedidos a tiempo, incluso si no tienes la aplicación abierta.');
   dialog.setAttribute('aria-label','Configuración inicial');dialog.append(css,panel);
   function toggle(label,copy){const row=el('label'),t=el('span'),input=el('input');input.type='checkbox';input.setAttribute('role','switch');input.checked=true;t.append(el('strong',label),el('small',copy));row.append(t,input);return {row,input};}
   const push=toggle('Notificaciones y sonido','Avisos de nuevos pedidos y actualizaciones.');
   const gps=toggle('Ubicación precisa',role==='rider'?'Para recibir entregas al conectarte.':'Para ubicar el punto de recojo del local.');
   const feedback=el('p');feedback.setAttribute('role','status');
   let busy=false,selected=null,confirmation=false;
   function values(){return {notifications:push.input.checked,location:!!gps?.input.checked};}
   function button(text,primary,fn){const b=el('button',text,primary?'primary':'');b.type='button';b.onclick=fn;return b;}
   function controls(on){busy=on;dialog.querySelectorAll('button,input').forEach(n=>n.disabled=on);}
   function main(){confirmation=false;panel.replaceChildren(title,intro,push.row,...(gps?[gps.row]:[]),feedback,button('Guardar configuración',true,()=>{const settings=values();if(warnings(role,settings).length)confirmChoice(settings,false);else save(settings);}),button('Cancelar',false,()=>confirmChoice({notifications:false,location:false},false)));}
   function confirmChoice(settings,afterFailure){
    confirmation=true;selected=settings;const list=warnings(role,settings);
    panel.replaceChildren(el('h2','¿Deseas continuar?'),el('p',list.join(' ')||'Algunos permisos no se pudieron confirmar.','permission-warning'),el('p','Puedes cambiar los permisos en Configuración o en los ajustes de Android.'),button('Regresar a configurar',true,main),button('Sí, continuar',false,()=>afterFailure?finish():save(selected,true)));
   }
   async function finish(){controls(true);try{if(session)localStorage.setItem(marker,session);else await install.complete();completed=true;window.dispatchEvent?.(new Event('pe-notice-permission'));dialog.close();dialog.remove();resolve(true);}catch(e){controls(false);panel.prepend(el('p','No se pudo guardar la decisión. Reintenta.','permission-warning'));}}
   async function save(settings,confirmed=false){
    if(busy)return;controls(true);feedback.textContent='Guardando configuración…';
    try{const actual=await apply(settings);controls(false);if((settings.notifications&&!actual.notifications)||(settings.location&&!actual.location)){push.input.checked=!!actual.notifications;if(gps)gps.input.checked=!!actual.location;confirmChoice(actual,true);return;}await finish();}
    catch(e){controls(false);main();feedback.textContent=e.message||'No se pudo guardar. Revisa la conexión e inténtalo de nuevo.';}
   }
   dialog.addEventListener('cancel',e=>{e.preventDefault();if(!busy){if(confirmation)main();else confirmChoice({notifications:false,location:false},false);}});
   main();document.body.append(dialog);dialog.showModal();
  });
 })();
 try{return await pending;}finally{pending=null;}
}
root.PENativeOnboarding=Object.freeze({show});
})(typeof window==='undefined'?globalThis:window);
