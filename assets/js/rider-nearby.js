(function(){
'use strict';
const distanceKm=(a,b)=>{const rad=x=>x*Math.PI/180,dlat=rad(b.lat-a.lat),dlng=rad(b.lng-a.lng),q=Math.sin(dlat/2)**2+Math.cos(rad(a.lat))*Math.cos(rad(b.lat))*Math.sin(dlng/2)**2;return 6371*2*Math.asin(Math.sqrt(Math.min(1,q)));};
function nearby(rows,point,radius=7){return rows.filter(r=>typeof r.pickup_lat==='number'&&typeof r.pickup_lng==='number'&&Math.abs(r.pickup_lat)<=90&&Math.abs(r.pickup_lng)<=180).map(r=>({...r,distance:distanceKm(point,{lat:r.pickup_lat,lng:r.pickup_lng})})).filter(r=>r.distance<=radius).sort((a,b)=>a.distance-b.distance);}
if(typeof module!=='undefined'&&module.exports){module.exports={nearby,distanceKm};return;}
const $=id=>document.getElementById(id),button=$('nearby-refresh');if(!button)return;
let map,markers,last,loaded=0,visible=false;
const status=t=>$('nearby-status').textContent=t;
async function refresh(auto=false){
 if(button.disabled||document.hidden)return;
 if(auto){
  if(!visible||Date.now()-loaded<45000)return;
  try{
   const plugin=window.Capacitor?.Plugins?.RiderLocation;
   if(plugin?!(await plugin.checkLocationAccess()).granted:(await navigator.permissions.query({name:'geolocation'})).state!=='granted')return;
  }catch{return;}
  if(button.disabled||!visible)return;
 }
 button.disabled=true;status('Buscando tu ubicación…');
 try{
  // Read once for the map; do not update online presence or send this point to Supabase.
  const native=window.Capacitor?.isNativePlatform?.()&&window.Capacitor.Plugins?.RiderLocation;let coords;if(native?.getCurrentPosition)coords=await native.getCurrentPosition();else{if(!navigator.geolocation)throw Error('La ubicación no está disponible en este dispositivo.');const pos=await new Promise((ok,fail)=>navigator.geolocation.getCurrentPosition(ok,()=>fail(Error('No pudimos obtener tu ubicación. Comprueba el GPS y los permisos.')),{enableHighAccuracy:true,maximumAge:30000,timeout:15000}));coords=pos.coords;}
  const point={lat:coords.latitude,lng:coords.longitude},db=PEBackend.client(),rows=[];
  if(auto&&last&&distanceKm(last,point)<0.1&&Date.now()-loaded<180000){status('Mapa actualizado · sin desplazamiento significativo.');return;}
  status('Buscando locales registrados…');
  const available=await db.rpc('pe_live_services');
  if(available.error||!available.data)throw Error('No pudimos verificar los locales disponibles.');
 
  for(let start=0;;start+=200){const result=await db.from('pe_businesses').select('id,name,pickup_lat,pickup_lng,logo_url,pe_products!inner(available)').eq('status','active').eq('pe_products.available',true).order('id').range(start,start+199);if(result.error)throw result.error;rows.push(...result.data);if(result.data.length<200)break;}
  const stores=nearby(rows.filter(x=>Object.hasOwn(available.data,x.id)),point);last=point;loaded=Date.now();$('nearby-list').replaceChildren(...stores.map(r=>{const p=document.createElement('p'),name=document.createElement('strong'),d=document.createElement('span');name.textContent=r.name.replace(/\s*\(prueba\)\s*$/i,'');d.textContent=r.distance.toFixed(1)+' km';p.append(name,d);return p;}));
  status(stores.length?stores.length+' locales registrados hasta 7 km · distancia en línea recta.':'No hay locales registrados con ubicación a menos de 7 km.');
  if(window.L){const L=window.L;$('nearby-map').hidden=false;if(!map){map=L.map('nearby-map');L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'&copy; OpenStreetMap contributors'}).addTo(map);markers=L.featureGroup().addTo(map);}markers.clearLayers();const here=[point.lat,point.lng];L.circleMarker(here,{color:'#176be5',fillOpacity:.9,radius:7}).bindTooltip('Tu ubicación').addTo(markers);for(const r of stores){const title=document.createElement('span');title.textContent=r.name+' · '+r.distance.toFixed(1)+' km';const icon=document.createElement('div');
 icon.style.cssText='background:#e21f0c;color:white;border:2px solid white;box-shadow:0 2px 5px #0004;border-radius:50%;width:34px;height:34px;display:grid;place-items:center;font-weight:700;overflow:hidden';
 icon.textContent=r.name.slice(0,1).toUpperCase();
 if(/^https:\/\//i.test(r.logo_url||'')){
  const image=new Image();image.referrerPolicy='no-referrer';image.alt=r.name;image.style.cssText='width:34px;height:34px;object-fit:cover';
  image.onload=()=>icon.replaceChildren(image);image.src=r.logo_url;
 }
 L.marker([r.pickup_lat,r.pickup_lng],{title:r.name,icon:L.divIcon({className:'pe-store-pin',html:icon,iconSize:[38,38]})}).bindTooltip(title).addTo(markers);}map.invalidateSize();if(stores.length)map.fitBounds(markers.getBounds(),{padding:[22,22],maxZoom:15});else map.setView(here,14);}else if(stores.length)status('Mapa no disponible. Mostrando los locales cercanos y su distancia.');
  button.textContent='Actualizar mapa';
 }catch(e){last=null;status(e.message||'No se pudo cargar el mapa. Reintenta.');$('nearby-list').replaceChildren();$('nearby-map').hidden=true;}finally{button.disabled=false;}
};
button.onclick=()=>refresh();
if('IntersectionObserver' in window){
 const observer=new IntersectionObserver(([entry])=>{visible=entry.isIntersecting;if(visible)refresh(true);});
 observer.observe($('rider-nearby'));
 setInterval(()=>{if(visible&&!document.hidden)refresh(true);},60000);
 document.addEventListener('visibilitychange',()=>refresh(true));
}
})();
