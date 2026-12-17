(function(root){'use strict';
const vehicles={bike:'Bicicleta',motorcycle:'Motocicleta',car:'Automóvil',walk:'A pie',quad:'Cuatrimoto'};
function nextAction(o){if(!o)return null;if(o.status==='ready'&&!o.pickup_verified_by_merchant)return ['pickup','Confirmar recojo'];if(o.status==='picked_up')return ['dispatch','Iniciar entrega'];if(o.status==='on_the_way'&&!o.pin_locked)return ['deliver','Confirmar entrega con PIN'];return null;}
function needsPlate(v){return v==='motorcycle'||v==='car';}
function normalizePlate(v){return String(v??'').toUpperCase().replace(/[ -]/g,'');}
function validPlate(v,p){return !needsPlate(v)||/^[A-Z0-9]{5,8}$/.test(normalizePlate(p));}
function pointValid(lat,lng){return typeof lat==='number'&&typeof lng==='number'&&Number.isFinite(lat)&&Number.isFinite(lng)&&Math.abs(lat)<=90&&Math.abs(lng)<=180;}
if(typeof module!=='undefined'&&module.exports){module.exports={vehicles,nextAction,pointValid,needsPlate,normalizePlate,validPlate};return;}
const db=()=>root.PEBackend.client();async function rpc(name,args={}){const r=await db().rpc('pe_rider_'+name+'_qa',args);if(r.error)throw Error(r.error.message);return r.data;}
root.PERiders=Object.freeze({vehicles,nextAction,pointValid,needsPlate,normalizePlate,validPlate,me:()=>rpc('me'),apply:(name,vehicle,plate)=>rpc('vehicle',{p_name:name,p_vehicle:vehicle,p_plate:needsPlate(vehicle)?normalizePlate(plate):null}),presence:(online,lat=null,lng=null)=>rpc('presence',{p_online:online,p_lat:lat,p_lng:lng}),feed:()=>rpc('feed'),action:(id,action,pin=null)=>rpc('action',{p_order:id,p_action:action,p_pin:pin}),applications:()=>rpc('applications'),review:(id,approve)=>rpc('review',{p_user:id,p_approve:approve})});
})(typeof window==='undefined'?globalThis:window);
