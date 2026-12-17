(function(root){
'use strict';
const point=(lat,lng)=>typeof lat==='number'&&typeof lng==='number'&&Number.isFinite(lat)&&Number.isFinite(lng)&&Math.abs(lat)<=90&&Math.abs(lng)<=180;
const node=(tag,cls,text)=>{const el=document.createElement(tag);if(cls)el.className=cls;if(text!==undefined)el.textContent=text;return el;};
const distance=(a,b)=>{const r=Math.PI/180,x=(b.lat-a.lat)*r,y=(b.lng-a.lng)*r,z=Math.sin(x/2)**2+Math.cos(a.lat*r)*Math.cos(b.lat*r)*Math.sin(y/2)**2;return 6371000*2*Math.atan2(Math.sqrt(z),Math.sqrt(Math.max(0,1-z)));};
const routeDue=(last,now,pos)=>!last||(now-last.at>=120000&&distance(last.pos,pos)>=250)||now-last.at>=300000;
let googleLoader;
function loadGoogle(){
 const cfg=root.PE_GOOGLE_TRACKING_CONFIG;
 if(!cfg?.googleMapsApiKey||!cfg?.googleMapsMapId)return Promise.reject(Error('Google Maps pendiente de configuración'));
 if(googleLoader)return googleLoader;
 googleLoader=new Promise((resolve,reject)=>{
  const timeout=setTimeout(()=>reject(Error('Google Maps no disponible')),12000);
  const finish=(err)=>{clearTimeout(timeout);err?reject(err):resolve(root.google.maps);};
  const old=root.gm_authFailure;root.gm_authFailure=()=>{old?.();finish(Error('Google Maps no autorizado'));notify('pe-map-unavailable');};
  if(root.google?.maps?.importLibrary){finish();return;}
  const script=document.createElement('script'),url=new URL('https://maps.googleapis.com/maps/api/js');url.searchParams.set('key',cfg.googleMapsApiKey);url.searchParams.set('v','weekly');url.searchParams.set('loading','async');url.searchParams.set('callback','peGoogleMapsReady');
  root.peGoogleMapsReady=()=>finish();script.src=url.href;script.async=true;script.onerror=()=>finish(Error('Google Maps no disponible'));document.head.append(script);
 });return googleLoader;
}
async function googleMap(target,dest,onETA){
 const maps=await loadGoogle();const {Map}=await maps.importLibrary('maps'),{AdvancedMarkerElement,PinElement}=await maps.importLibrary('marker');
 const map=new Map(target,{center:dest,zoom:15,mapId:root.PE_GOOGLE_TRACKING_CONFIG.googleMapsMapId,streetViewControl:false,mapTypeControl:false,fullscreenControl:false});
 const destPin=new PinElement({background:'#15803d',glyphText:'⌂',glyphColor:'#fff',borderColor:'#fff'});new AdvancedMarkerElement({map,position:dest,title:'Destino',content:destPin.element||destPin});
 const riderPin=node('div','pe-tracking-marker','🛵');let marker=null,first=true,last=null,line=null,routing=false,disposed=false;
 async function route(pos){
  if(disposed||routing||!routeDue(last,Date.now(),pos))return;
  routing=true;last={at:Date.now(),pos:{...pos}};
  try{const {Route}=await maps.importLibrary('routes');const {routes}=await Route.computeRoutes({origin:pos,destination:dest,travelMode:'DRIVING',fields:['path','durationMillis']});if(disposed)return;const r=routes?.[0];if(!r)throw Error('Route unavailable');if(line)line.setMap(null);line=new maps.Polyline({path:r.path,strokeColor:'#E21F0C',strokeOpacity:0.92,strokeWeight:5,map});if(Number.isFinite(r.durationMillis))onETA('Llegada estimada: '+Math.max(1,Math.ceil(r.durationMillis/60000))+' min');}catch{if(!disposed)onETA('Tiempo estimado no disponible');}finally{routing=false;}
 }
 return {set(pos,isFresh){if(disposed)return;if(!marker)marker=new AdvancedMarkerElement({map,position:pos,title:'Repartidor',content:riderPin});else{marker.position=pos;marker.map=map;}if(first){const bounds=new maps.LatLngBounds();bounds.extend(pos);bounds.extend(dest);map.fitBounds(bounds,35);first=false;}if(isFresh)void route(pos);},hide(){if(marker)marker.map=null;if(line)line.setMap(null);first=true;last=null;onETA('');},resize(){},dispose(){disposed=true;if(marker)marker.map=null;if(line)line.setMap(null);target.replaceChildren();}};
}

// The parent sends no coordinates until Maps is configured and loaded.
// Restrict the bridge to Pacha Eats origins, including the Android WebView.
const allowed=new Set(['https://localhost','http://localhost','capacitor://localhost','https://pachaeats.com','https://www.pachaeats.com','https://descargas.pachaeats.com','https://jeffersonmgr07.github.io']);
let parentOrigin=null,parentToken=null,adapter=null,building=false,lastPosition=null,disposed=false;
function notify(type,more={}){if(parentOrigin)window.parent.postMessage({type,token:parentToken,...more},parentOrigin);}
window.addEventListener('message',async e=>{
 if(e.source!==window.parent||!allowed.has(e.origin)||!e.data||typeof e.data.token!=='string')return;
 const data=e.data;
 if(data.type==='pe-map-hello'&&!parentOrigin){parentOrigin=e.origin;parentToken=data.token;try{await loadGoogle();notify('pe-map-ready');}catch{notify('pe-map-unavailable');}return;}
 if(e.origin!==parentOrigin||data.token!==parentToken||disposed)return;
 if(data.type==='pe-map-start'&&!adapter&&!building&&point(data.dest?.lat,data.dest?.lng)){
  building=true;try{adapter=await googleMap(document.getElementById('map'),data.dest,t=>notify('pe-map-eta',{text:t}));if(disposed){adapter.dispose();return;}if(lastPosition)adapter.set(lastPosition.pos,lastPosition.fresh);notify('pe-map-started');}catch{notify('pe-map-unavailable');}finally{building=false;}return;
 }
 if(data.type==='pe-map-position'&&point(data.pos?.lat,data.pos?.lng)){lastPosition={pos:data.pos,fresh:data.fresh===true};adapter?.set(lastPosition.pos,lastPosition.fresh);}
 if(data.type==='pe-map-stop'){disposed=true;adapter?.dispose();lastPosition=null;}
});
})(window);
