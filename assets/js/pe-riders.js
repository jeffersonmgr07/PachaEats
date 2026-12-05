(function(root){'use strict';
const vehicles={bike:'Bicicleta',motorcycle:'Motocicleta',car:'Automóvil',walk:'A pie'};
function nextAction(o){if(!o)return null;if(o.status==='ready')return ['pickup','Confirmar recojo'];if(o.status==='picked_up')return ['dispatch','Iniciar entrega'];if(o.status==='on_the_way'&&!o.pin_locked)return ['deliver','Confirmar entrega con PIN'];return null;}
function pointValid(lat,lng){return typeof lat==='number'&&typeof lng==='number'&&Number.isFinite(lat)&&Number.isFinite(lng)&&Math.abs(lat)<=90&&Math.abs(lng)<=180;}
if(typeof module!=='undefined'&&module.exports){module.exports={vehicles,nextAction,pointValid};return;}
const db=()=>root.PEBackend.client();async function rpc(name,args={}){const r=await db().rpc('pe_rider_'+name+'_qa',args);if(r.error)throw Error(r.error.message);return r.data;}
root.PERiders=Object.freeze({vehicles,nextAction,pointValid,me:()=>rpc('me'),apply:(name,vehicle)=>rpc('apply',{p_name:name,p_vehicle:vehicle}),presence:(online,lat=null,lng=null)=>rpc('presence',{p_online:online,p_lat:lat,p_lng:lng}),feed:()=>rpc('feed'),action:(id,action,pin=null)=>rpc('action',{p_order:id,p_action:action,p_pin:pin}),applications:()=>rpc('applications'),review:(id,approve)=>rpc('review',{p_user:id,p_approve:approve})});
})(typeof window==='undefined'?globalThis:window);