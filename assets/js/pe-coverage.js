(function(root){
'use strict';
function polygon(points){
 if(!Array.isArray(points)||points.length<3||points.length>200||points.some(p=>!Array.isArray(p)||p.length!==2||p.some(v=>typeof v!=='number'||!Number.isFinite(v))||Math.abs(p[0])>90||Math.abs(p[1])>180))return null;
 if(new Set(points.map(p=>p.join(','))).size!==points.length)return null;
 const coordinates=points.map(([lat,lng])=>[lng,lat]);coordinates.push([...coordinates[0]]);
 return {type:'Polygon',coordinates:[coordinates]};
}
const shades=['#828997','#ffd39a','#ff965b','#e44828','#8b1221'];
const ranges=['Datos insuficientes','5–19','20–49','50–99','100 o más'];
function demand(zone){
 if(zone.excluded||!zone.boundary)return null;
 const count=zone.orders_30d,level=!Number.isSafeInteger(count)||count<5?0:count<20?1:count<50?2:count<100?3:4;
 return {color:shades[level],label:level?count+' pedidos':ranges[0]};
}
if(typeof module!=='undefined'&&module.exports){module.exports={polygon,demand};return;}
const $=id=>document.getElementById(id),el=(t,v)=>{const n=document.createElement(t);if(v!==undefined)n.textContent=v;return n;};
const status=t=>{$('coverage-status').textContent=t;};let points=[],zones=[],busy=false,drawn=null,map=null;
const db=root.PEBackend.client();
let overview=null,layers=[],selected='',dirty=false;
function drawDemand(){
 const ready=zones.filter(z=>demand(z));const view=$('demand-view');
 view.hidden=!ready.length||!root.L;
 $('demand-empty').textContent=ready.length?'':'Guarda un contorno para ver la demanda en el mapa.';
 if(view.hidden)return;
 if(!overview){
  overview=L.map('demand-map',{scrollWheelZoom:false}).setView([-12.22,-76.86],12);
  L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'© OpenStreetMap contributors'}).addTo(overview);
  ranges.forEach((name,i)=>{const key=el('span',name);key.style.setProperty('--shade',shades[i]);$('demand-legend').append(key);});
 }
 layers.forEach(layer=>layer.remove());layers=[];
 $('demand-detail').textContent='Toca una zona para consultar sus pedidos.';
 const bounds=[];
 for(const z of ready){
  const ring=z.boundary.coordinates[0].map(([x,y])=>[y,x]),d=demand(z);
  const layer=L.polygon(ring,{fillColor:d.color,fillOpacity:.72,color:'#392b36',weight:1.5}).addTo(overview);
  const describe=()=>{$('demand-detail').textContent=z.name+' · '+d.label;};
  layer.on?.('click',describe);layers.push(layer);bounds.push(...ring);
  const focus=el('button','Ver en mapa');focus.type='button';focus.setAttribute('aria-label','Ver '+z.name+' en mapa');
  focus.onclick=()=>{describe();view.scrollIntoView({block:'center'});overview.fitBounds(ring,{padding:[20,20],maxZoom:16});};
  $('coverage-list').children[zones.indexOf(z)].firstChild.append(focus);
 }
 overview.invalidateSize?.();overview.fitBounds(bounds,{padding:[20,20],maxZoom:15});
}
function controls(){$('coverage-zone').disabled=busy;$('coverage-refresh').disabled=busy;const z=zones.find(x=>x.id===$('coverage-zone').value);$('coverage-save').disabled=busy||!z||z.excluded||!polygon(points);$('coverage-undo').disabled=busy||!points.length;$('coverage-reset').disabled=busy||!points.length;}
function renderDrawing(){if(!map)return;if(drawn)drawn.remove();if(points.length)drawn=points.length>=3?L.polygon(points,{color:'#e21f0c',weight:3,fillOpacity:.14}):L.polyline(points,{color:'#e21f0c',weight:3});else drawn=null;if(drawn)drawn.addTo(map);controls();}
function choose(){dirty=false;selected=$('coverage-zone').value;$('coverage-reason').value='';const z=zones.find(x=>x.id===$('coverage-zone').value);points=z?.boundary?.coordinates?.[0]?.slice(0,-1).map(([lng,lat])=>[lat,lng])||[];renderDrawing();if(points.length>=3)map?.fitBounds(points,{padding:[20,20],maxZoom:15});}
function render(){
 const current=$('coverage-zone').value;$('coverage-zone').replaceChildren(...zones.map(z=>{const o=el('option',z.name);o.value=z.id;o.disabled=z.excluded;return o;}));
 if(zones.some(z=>z.id===current&&!z.excluded))$('coverage-zone').value=current;
 $('coverage-list').replaceChildren(...zones.map(z=>{const a=el('article'),left=el('div'),name=el('h2',z.name);left.append(name,el('p',z.excluded?'Fuera de cobertura':z.boundary?'Contorno en borrador':'Sin contorno'));a.append(left,el('strong',demand(z)?.label||'—'));return a;}));choose();drawDemand();
}
async function call(args={}){const r=await db.rpc('pe_coverage_planning_qa',args);if(r.error)throw Error(r.error.message);return r.data;}
async function load(){if(busy)return;busy=true;controls();try{zones=await call();render();status(map?'Selecciona la zona y marca los puntos del límite.':'No se pudo cargar el mapa. Comprueba tu conexión.');}catch(e){status(e.message);}finally{busy=false;controls();}}
if(root.L){
 // Geographic overview only, not a service boundary.
 map=L.map('coverage-map').setView([-12.22,-76.86],12);
 L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'© OpenStreetMap contributors'}).addTo(map);
 map.on('click',e=>{const z=zones.find(x=>x.id===$('coverage-zone').value);if(busy||!z||z.excluded||points.length>=200)return;dirty=true;points.push([e.latlng.lat,e.latlng.lng]);renderDrawing();});
}else status('Mapa no disponible.');
function discard(){return !dirty||root.confirm('¿Descartar los cambios sin guardar?');}
$('coverage-zone').onchange=()=>{if(discard())choose();else $('coverage-zone').value=selected;};$('coverage-undo').onclick=()=>{dirty=true;points.pop();renderDrawing();};$('coverage-reset').onclick=()=>{dirty=true;points=[];renderDrawing();};$('coverage-refresh').onclick=()=>{if(discard())load();};
$('coverage-save').onclick=async()=>{const boundary=polygon(points),reason=$('coverage-reason').value.trim();if(!boundary||reason.length<5){status('Dibuja al menos tres puntos distintos y escribe un motivo de cinco caracteres.');return;}if(busy)return;busy=true;controls();try{zones=await call({p_zone:$('coverage-zone').value,p_boundary:boundary,p_reason:reason});render();$('coverage-reason').value='';status('Borrador guardado. La cobertura operativa no ha cambiado.');}catch(e){status(e.message);}finally{busy=false;controls();}};
load();
})(typeof window==='undefined'?globalThis:window);
