(function(root){
'use strict';
const point=(lat,lng)=>typeof lat==='number'&&typeof lng==='number'&&Number.isFinite(lat)&&Number.isFinite(lng)&&Math.abs(lat)<=90&&Math.abs(lng)<=180;
const shouldTrack=o=>o?.fulfillment==='platform'&&o.rider_assigned&&['picked_up','on_the_way'].includes(o.status);
const fresh=(p,now=Date.now())=>p&&point(p.latitude,p.longitude)&&Number.isFinite(Date.parse(p.last_seen))&&now-Date.parse(p.last_seen)<120000;
const distance=(a,b)=>{const r=Math.PI/180,x=(b.lat-a.lat)*r,y=(b.lng-a.lng)*r,z=Math.sin(x/2)**2+Math.cos(a.lat*r)*Math.cos(b.lat*r)*Math.sin(y/2)**2;return 6371000*2*Math.atan2(Math.sqrt(z),Math.sqrt(Math.max(0,1-z)));};
const routeDue=(last,now,pos)=>!last||(now-last.at>=120000&&distance(last.pos,pos)>=250)||now-last.at>=300000;
if(typeof module!=='undefined'&&module.exports){module.exports={point,shouldTrack,fresh,routeDue,distance};return;}
const nodes=new Map(),db=()=>PEBackend.client(),node=(tag,cls,text)=>{const el=document.createElement(tag);if(cls)el.className=cls;if(text!==undefined)el.textContent=text;return el;};
function leaflet(target,dest){
 if(!root.L)throw Error('Mapa no disponible');
 const map=L.map(target,{scrollWheelZoom:false,attributionControl:true}).setView([dest.lat,dest.lng],15);
 L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'}).addTo(map);
 L.marker([dest.lat,dest.lng],{title:'Tu dirección',icon:L.divIcon({className:'pe-map-home',html:'⌂',iconSize:[34,34],iconAnchor:[17,17]})}).addTo(map);
 const icon=L.divIcon({className:'pe-tracking-marker',html:'🛵',iconSize:[36,36],iconAnchor:[18,18]});let marker=null,first=true,frame=0,current=null;
 return {set(pos,isFresh=true){if(!marker)marker=L.marker([pos.lat,pos.lng],{icon,title:'Repartidor'}).addTo(map);else if(current&&distance(current,pos)>2&&!matchMedia('(prefers-reduced-motion: reduce)').matches){cancelAnimationFrame(frame);const start=current,at=performance.now();const animate=t=>{const k=Math.min(1,(t-at)/550);current={lat:start.lat+(pos.lat-start.lat)*k,lng:start.lng+(pos.lng-start.lng)*k};marker?.setLatLng([current.lat,current.lng]);if(k<1)frame=requestAnimationFrame(animate);};frame=requestAnimationFrame(animate);}else{marker.setLatLng([pos.lat,pos.lng]);current=pos;}if(!current)current=pos;marker.setOpacity(isFresh?1:.5);if(first){map.fitBounds([[pos.lat,pos.lng],[dest.lat,dest.lng]],{padding:[35,35],maxZoom:17});first=false;}},markFresh(isFresh){marker?.setOpacity(isFresh?1:.5);},hide(){cancelAnimationFrame(frame);if(marker){marker.remove();marker=null;current=null;first=true;}},resize(){map.invalidateSize({pan:false});},dispose(){cancelAnimationFrame(frame);map.remove();}};
}
function hostedGoogle(target,dest,onETA,onFailure){
 const url=new URL(root.PE_CONFIG.googleMapsFrameUrl||'https://pachaeats.com/tracking-map.html');
 if(url.protocol!=='https:'||url.origin!=='https://pachaeats.com')return Promise.reject(Error('Mapa Google no configurado'));
 return new Promise((resolve,reject)=>{
  const iframe=node('iframe','pe-google-map-frame');iframe.title='Google Maps · Seguimiento';iframe.referrerPolicy='strict-origin-when-cross-origin';iframe.src=url.href;iframe.style.cssText='width:100%;height:100%;border:0;display:block';const token=crypto.randomUUID();let ready=false,disposed=false,timer;
  const send=(type,extra={})=>{if(!disposed)iframe.contentWindow?.postMessage({type,token,...extra},url.origin);};
  const destroy=()=>{disposed=true;clearTimeout(timer);window.removeEventListener('message',receive);iframe.remove();};
  function receive(e){if(e.origin!==url.origin||e.source!==iframe.contentWindow||e.data?.token!==token||disposed)return;switch(e.data.type){case 'pe-map-ready':send('pe-map-start',{dest});break;case 'pe-map-started':if(!ready){ready=true;clearTimeout(timer);resolve({set(pos,isFresh){send('pe-map-position',{pos,fresh:isFresh});},hide(){},resize(){},dispose(){send('pe-map-stop');destroy();}});}break;case 'pe-map-eta':if(typeof e.data.text==='string')onETA(e.data.text.slice(0,100));break;case 'pe-map-unavailable':destroy();if(ready)onFailure();else reject(Error('Google Maps pendiente de configuración'));break;}}
  window.addEventListener('message',receive);iframe.onload=()=>send('pe-map-hello');iframe.onerror=()=>{destroy();reject(Error('Google Maps no disponible'));};target.replaceChildren(iframe);timer=setTimeout(()=>{destroy();reject(Error('Google Maps no disponible'));},10000);
 });
}
function create(o){
 const outer=node('section','pe-delivery-map-card'),title=node('h3','','Ubicación de tu pedido'),hint=node('p','pe-tracking-status','Buscando la última ubicación…'),map=node('div','pe-delivery-map'),eta=node('p','pe-tracking-eta');map.setAttribute('aria-label','Mapa de seguimiento de tu pedido');const legend=node('div','pe-rider-map-legend');legend.append(node('span','pe-map-destination','Repartidor'),node('span','pe-map-rider','Tu dirección'));outer.append(title,hint,map,legend,eta);
 const dest={lat:Number(o.address?.latitude),lng:Number(o.address?.longitude)};
 let adapter=null,alive=true,latest=null,channel=null,initializing=false,poll=null,clock=null;
 const validDest=point(o.address?.latitude,o.address?.longitude);
 function paint(){
  if(!alive)return;
  if(!latest){hint.textContent='Esperando ubicación del repartidor.';return;}
  const timestamp=new Date(latest.last_seen);
  adapter?.markFresh?.(fresh(latest));if(!fresh(latest)){hint.textContent='Ubicación sin actualizar · Último registro: '+timestamp.toLocaleTimeString('es-PE',{hour:'2-digit',minute:'2-digit',timeZone:'America/Lima'});eta.textContent='';return;}
  const seconds=Math.max(0,Math.round((Date.now()-timestamp.getTime())/1000));hint.textContent=seconds<25?'Ubicación actualizada':'Última actualización hace '+seconds+' s';
 }
 function accept(p){
  if(!alive||!p||!point(p.latitude,p.longitude))return;
  if(latest&&Date.parse(p.last_seen)<Date.parse(latest.last_seen))return;
  latest=p;paint();if(adapter)adapter.set({lat:p.latitude,lng:p.longitude},fresh(p));
 }
 async function init(){
  if(!validDest){map.hidden=true;legend.hidden=true;hint.textContent='La dirección de entrega no tiene un punto en el mapa.';return;}
  if(initializing||adapter)return;initializing=true;
  function fallback(){if(!alive)return;map.replaceChildren();try{adapter=leaflet(map,dest);if(latest)adapter.set({lat:latest.latitude,lng:latest.longitude},fresh(latest));}catch{map.hidden=true;legend.hidden=true;hint.textContent='Mapa no disponible. Revisa tu conexión.';}}
  if(root.PE_CONFIG?.googleMapsEnabled===true){try{adapter=await hostedGoogle(map,dest,t=>{if(alive)eta.textContent=t;},fallback);}catch{fallback();}}else fallback();
  if(!alive){adapter?.dispose();return;}
  if(adapter&&latest)adapter.set({lat:latest.latitude,lng:latest.longitude},fresh(latest));adapter?.resize();initializing=false;
 }
 async function fetchPoint(){if(!alive||document.hidden)return;try{const {data,error}=await db().from('pe_delivery_live_qa').select('latitude,longitude,last_seen').eq('order_id',o.id).maybeSingle();if(!alive||error)return;if(data)accept(data);}catch{}}
 function start(){
  if(!validDest){void init();return;}void init();
  // SELECT is restricted by RLS. Realtime notifications accelerate polling; snapshots cover reconnects.
  channel=db().channel('pe-delivery-'+o.id).on('postgres_changes',{event:'INSERT',schema:'public',table:'pe_delivery_live_qa',filter:'order_id=eq.'+o.id},e=>accept(e.new)).on('postgres_changes',{event:'UPDATE',schema:'public',table:'pe_delivery_live_qa',filter:'order_id=eq.'+o.id},e=>accept(e.new)).subscribe(()=>fetchPoint());
  void fetchPoint();poll=setInterval(fetchPoint,20000);clock=setInterval(paint,5000);
 }
 return {outer,start,resize(){adapter?.resize();},dispose(){alive=false;clearInterval(poll);clearInterval(clock);if(channel)db().removeChannel(channel);adapter?.dispose();outer.remove();}};
}
function sync(rows,list){
 const active=new Set();
 if(!document.hidden)for(const o of rows){if(!shouldTrack(o))continue;const card=Array.from(list.children).find(n=>n.dataset.orderId===o.id);if(!card)continue;active.add(o.id);let state=nodes.get(o.id);if(!state){state=create(o);nodes.set(o.id,state);(card.querySelector('.pe-tracking-slot')||card).append(state.outer);state.start();}else{(card.querySelector('.pe-tracking-slot')||card).append(state.outer);state.resize();}}
 for(const [id,state] of nodes)if(!active.has(id)){state.dispose();nodes.delete(id);}
}
function stop(){for(const s of nodes.values())s.dispose();nodes.clear();}
root.PETracking={sync,stop};window.addEventListener('pagehide',stop);
})(typeof window==='undefined'?globalThis:window);
