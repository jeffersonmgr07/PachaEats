(()=>{'use strict';
const cap=window.Capacitor,plugin=cap?.Plugins?.PushNotifications;
if(!cap?.isNativePlatform?.()||cap.getPlatform()!=='android'||!plugin)return;
let alive=true,handles=[],timer,infoTimer;
const isApplication=d=>d?.kind==='application_notice'&&['merchant','rider'].includes(d.role)&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(d.notice_id||'');
const update=d=>{
 if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(d?.notice_id||''))return null;
 if(d.kind==='pickup_ready'&&d.role==='customer')return ['/seguimiento-pedido.html?order='+d.notice_id,'Pedido listo para recoger','Ya puedes recogerlo en el local.','Ver pedido'];
 if(d.kind==='order_incident'&&d.role==='superadmin')return ['/admin/portal.html?view=orders&incident='+d.notice_id,'Pedido por revisar','Hay una incidencia pendiente.','Ver incidencia'];
 if(d.kind==='payment_recorded'&&['merchant','rider'].includes(d.role))return [d.role==='merchant'?'/restaurantes/finanzas.html':'/repartidores/finanzas.html','Liquidación pagada','Consulta tus movimientos.','Ver finanzas'];
 return null;
};
const targetFor=d=>update(d)?.[0]||(isApplication(d)?(d.role==='merchant'?'/restaurantes/notificaciones.html':'/repartidores/notificaciones.html'):['merchant_order','rider_offer'].includes(d?.kind)&&/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(d.order_id||'')?(d.kind==='rider_offer'?'/repartidores/portal.html?offer=':'/restaurantes/pedidos-qa.html?order=')+encodeURIComponent(d.order_id):null);
function noticeKey(d){return targetFor(d)?'pe-dismissed-notice-'+d.kind+'-'+(d.notice_id||d.order_id):null;}
function dismissed(d){const key=noticeKey(d);try{return key&&sessionStorage.getItem(key)==='1';}catch{return false;}}
function dismiss(d){const key=noticeKey(d);if(key)try{sessionStorage.setItem(key,'1');}catch{};}
function open(d){const target=targetFor(d);dismiss(d);if(alive&&target&&location.pathname+location.search!==target)location.assign(target);}
function show(n){if(!alive||dismissed(n?.data))return;const target=targetFor(n?.data),notice=update(n?.data),informative=isApplication(n?.data)||!!notice;
// Informational banners never replace or obscure an active work alert.
if(informative&&document.getElementById('pe-native-push-banner'))return;
if(!informative){document.getElementById('pe-native-application-banner')?.remove();clearTimeout(infoTimer);}
const panelId=informative?'pe-native-application-banner':'pe-native-push-banner';let panel=document.getElementById(panelId);if(!panel){panel=document.createElement('aside');panel.id=panelId;panel.setAttribute('role',informative?'status':'alert');panel.style.cssText='position:fixed;'+(informative?'bottom:12px;':'top:12px;')+'left:12px;right:12px;max-width:560px;margin:auto;padding:16px;border-radius:14px;background:#fff;color:#24242b;border:2px solid #e21f0c;box-shadow:0 5px 25px #0003;z-index:'+(informative?'9998':'9999');document.body.append(panel);}const title=document.createElement('strong');title.textContent=notice?notice[1]:isApplication(n?.data)?'Aviso de tu solicitud':target?(n?.data?.kind==='rider_offer'?'¡Nuevo servicio en Pacha Eats!':'¡Nuevo pedido en Pacha Eats!'):'Notificación de Pacha Eats';const info=document.createElement('p');info.textContent=notice?notice[2]:isApplication(n?.data)?'Consulta el estado en Tus avisos.':target?(n?.data?.kind==='rider_offer'?'Consulta si el servicio sigue disponible.':'Tienes un pedido pendiente de revisión.'):'Aviso recibido correctamente.';const close=document.createElement('button');close.type='button';close.textContent='Cerrar aviso';close.onclick=()=>{dismiss(n?.data);panel.remove();};panel.replaceChildren(title,info);if(target){const a=document.createElement('a');a.href=target;a.onclick=()=>{dismiss(n?.data);panel.remove();};a.textContent=notice?notice[3]:isApplication(n?.data)?'Ver avisos':n?.data?.kind==='rider_offer'?'Ver servicios':'Ver pedido';a.style.cssText='display:inline-block;color:#b92312;font-weight:700;margin-right:16px';panel.append(a);}panel.append(close);if(informative){clearTimeout(infoTimer);infoTimer=setTimeout(()=>panel.remove(),10000);}else{clearTimeout(timer);timer=setTimeout(()=>panel.remove(),15000);}}
async function setup(){try{for(const [event,fn] of [['pushNotificationActionPerformed',e=>open(e?.notification?.data)],['pushNotificationReceived',show]]){const h=await plugin.addListener(event,fn);if(!alive)await h.remove();else handles.push(h);}}catch{}}
setup();window.addEventListener('pagehide',()=>{alive=false;clearTimeout(timer);clearTimeout(infoTimer);for(const h of handles)h.remove().catch(()=>{});},{once:true});
})();
