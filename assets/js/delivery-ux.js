(function(root){
'use strict';
const STEPS=[['Recibido',['pending_restaurant']],['Cocina',['accepted','preparing']],['Recojo',['ready','picked_up']],['En camino',['on_the_way']],['Entrega',['delivered']]];
const isLocal=o=>o.pickup_local===true||o.address?.service==='pickup';
const LOCAL_STEPS=[['Recibido',['pending_restaurant']],['En preparación',['accepted','preparing']],['Listo',['ready']],['Recogido',['delivered']]];
const LOCAL_STATUS={
 ready:['¡Listo para recoger!','Acércate al local y muestra tu código de recojo.'],
 delivered:['¡Pedido recogido!','Gracias por elegir Pacha Eats.']
};
const STATUS={
 pending_restaurant:['Pedido recibido','El restaurante está revisando tu pedido.'],
 accepted:['Tu pedido fue aceptado','El restaurante confirmó tu solicitud.'],
 preparing:['Están preparando tu pedido','El restaurante está preparando tus productos.'],
 ready:['Tu pedido está listo','Ya está preparado para iniciar la entrega.'],
 picked_up:['Tu pedido fue recogido','El repartidor recibió tu pedido.'],
 on_the_way:['Tu pedido va en camino','Ya se dirige a tu ubicación de entrega.'],
 delivered:['¡Pedido entregado!','Gracias por elegir Pacha Eats.'],
 rejected:['Pedido rechazado','El restaurante no pudo aceptar tu pedido.'],
 cancelled:['Pedido cancelado','Este pedido ya no está activo.']
};
const terminal=s=>['delivered','rejected','cancelled'].includes(s);
const picked=s=>['picked_up','on_the_way','delivered'].includes(s);
const stepIndex=(s,steps=STEPS)=>steps.findIndex(([,states])=>states.includes(s));
function customerProgress(o){const steps=isLocal(o)?LOCAL_STEPS:STEPS,idx=stepIndex(o.status,steps),ended=o.status==='delivered';return steps.map(([label],i)=>({label,done:idx>=0&&(i<idx||ended),current:!ended&&i===idx}));}
function riderPhase(o){if(o.status==='on_the_way')return {index:2,title:'En camino al cliente',text:'Entrega el pedido y solicita su código.',target:'destination'};if(o.status==='picked_up')return {index:1,title:'Recojo verificado',text:'El pedido ya está contigo. Inicia la entrega cuando estés listo.',target:'destination'};if(o.status==='ready')return {index:0,title:'Pedido listo para recoger',text:'Verifica el pedido con el restaurante.',target:'pickup'};return {index:0,title:'Dirígete al restaurante',text:'El restaurante está preparando el pedido.',target:'pickup'};}
const point=p=>p&&typeof p.latitude==='number'&&typeof p.longitude==='number'&&Number.isFinite(p.latitude)&&Number.isFinite(p.longitude)&&Math.abs(p.latitude)<=90&&Math.abs(p.longitude)<=180;
function mapPoints(o,location,assigned){const target=assigned&&picked(o.status)?o.destination:o.pickup;return {target:point(target)?target:null,location:point(location)?location:null,targetKind:assigned&&picked(o.status)?'destination':'pickup'};}
function pickupTransition(previous,current){return !!previous&&!!current&&previous.id===current.id&&!picked(previous.status)&&['picked_up','on_the_way'].includes(current.status);}
if(typeof module!=='undefined'&&module.exports){module.exports={STEPS,STATUS,terminal,picked,stepIndex,customerProgress,riderPhase,mapPoints,point,pickupTransition};return;}
const el=(tag,cls,txt)=>{const n=document.createElement(tag);if(cls)n.className=cls;if(txt!==undefined)n.textContent=txt;return n;};
function customerHeader(o,meta){
 const header=el('section','pe-journey-heading');const row=el('div','pe-journey-top');row.append(el('span','pe-journey-reference',meta),el('span','pe-journey-status '+o.status,terminal(o.status)?(o.status==='delivered'?'Completado':'Finalizado'):'En curso'));header.append(row);
 const [title,desc]= (isLocal(o)&&LOCAL_STATUS[o.status])||STATUS[o.status]||['Estado del pedido','Consulta el historial para más información.'];
 header.append(el('h2','pe-journey-title',title),el('p','pe-journey-description',desc));
 if(!['cancelled','rejected'].includes(o.status)){
  const line=el('ol','pe-journey-progress');if(isLocal(o))line.style.gridTemplateColumns='repeat(4,minmax(0,1fr))';line.setAttribute('aria-label','Progreso del pedido');
  customerProgress(o).forEach((s,i)=>{const item=el('li',s.done?'is-done':s.current?'is-current':'');if(s.current)item.setAttribute('aria-current','step');const mark=el('span','pe-progress-mark',s.done?'✓':String(i+1));mark.setAttribute('aria-hidden','true');item.append(mark,el('span','pe-progress-label',s.label));if(!s.current)item.append(el('span','pe-sr-only',s.done?'Completado':'Pendiente'));line.append(item);});header.append(line);
 }
 return header;
}
function riderSteps(o){const phase=riderPhase(o);const list=el('ol','pe-rider-steps');['Recojo','Salida','Entrega'].forEach((name,i)=>{const step=el('li',i<phase.index?'is-done':i===phase.index?'is-current':'');if(i===phase.index)step.setAttribute('aria-current','step');step.append(el('span','pe-progress-mark',i<phase.index?'✓':String(i+1)),el('span','',name));list.append(step);});return list;}
function makeMap(container){
 const L=root.L;if(!L)return null;
 const target=el('div','pe-rider-map-canvas');container.replaceChildren(target);
 const map=L.map(target,{scrollWheelZoom:false,zoomControl:false,attributionControl:true});L.control.zoom({position:'topright'}).addTo(map);
 L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'}).addTo(map);
 const legend=el('div','pe-rider-map-legend');container.append(legend);let markers=L.featureGroup().addTo(map),signature='',first=true;
 return {update(data){if(!data.target)return;const sig=JSON.stringify(data);if(sig!==signature){signature=sig;markers.clearLayers();legend.replaceChildren();
  for(const [p,klass,symbol,label] of [[data.target,'pe-map-destination',data.targetKind==='destination'?'⌂':'P',data.targetKind==='destination'?'Entrega':'Recojo'],[data.location,'pe-map-rider','●','Tu ubicación']]){
   if(!p)continue;const icon=L.divIcon({className:'pe-job-marker '+klass,html:symbol,iconSize:[34,34],iconAnchor:[17,17]});L.marker([p.latitude,p.longitude],{icon,title:label}).addTo(markers);const key=el('span',klass,label);legend.append(key);
  }
  if(first){map.fitBounds(markers.getBounds(),{padding:[25,25],maxZoom:16});first=false;}else if(!map.getBounds().contains(markers.getBounds()))map.fitBounds(markers.getBounds(),{padding:[25,25],maxZoom:16});
  }map.invalidateSize({pan:false});},remove(){map.remove();container.remove();}};
}
root.PEDeliveryUX={customerHeader,riderSteps,riderPhase,mapPoints,point,picked,pickupTransition,makeMap};
})(typeof window==='undefined'?globalThis:window);
