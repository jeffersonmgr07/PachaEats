(function(root){'use strict';
function start(db,role){
if(!['merchant','rider'].includes(role)||!db||document.getElementById('pe-live-alert'))return;
const box=document.createElement('aside');box.id='pe-live-alert';box.hidden=true;box.style.cssText='position:fixed;bottom:12px;left:12px;right:12px;max-width:560px;margin:auto;z-index:50;background:#fff;border:1px solid #ead7d3;border-radius:14px;padding:12px;box-shadow:0 5px 25px #0002;color:#222;font:14px system-ui';
const title=document.createElement('strong'),message=document.createElement('p'),enable=document.createElement('button'),open=document.createElement('a');enable.type='button';enable.textContent='Activar sonido';open.textContent=role==='merchant'?'Ver pedidos':'Ver servicios';open.href=role==='merchant'?'pedidos-qa.html':'portal.html';open.style.cssText='display:inline-block;margin-left:12px;color:#b52314;font-weight:700';title.textContent=role==='merchant'?'Avisos de pedidos':'Avisos de reparto';message.style.margin='6px 0';box.append(title,message,enable,open);document.body.append(box);
let audio=null,enabled=false,busy=false,alive=true,pending=0,authorized=false,lastRing=0,lastPoll=0,epoch=0;
function silence(){pending=0;authorized=false;box.hidden=true;}
function tone(){if(!enabled||!audio||audio.state!=='running'||!pending||document.visibilityState!=='visible')return;try{for(let i=0;i<2;i++){const o=audio.createOscillator(),g=audio.createGain(),at=audio.currentTime+i*.24;o.type='sine';o.frequency.value=i?880:660;g.gain.setValueAtTime(.0001,at);g.gain.exponentialRampToValueAtTime(.14,at+.02);g.gain.exponentialRampToValueAtTime(.0001,at+.19);o.connect(g);g.connect(audio.destination);o.start(at);o.stop(at+.21);}lastRing=Date.now();}catch{}}
enable.onclick=async()=>{try{if(enabled){enabled=false;enable.textContent='Activar sonido';return;}const AC=root.AudioContext||root.webkitAudioContext;if(!AC)throw Error('Sonido no disponible');audio=audio||new AC();await audio.resume();enabled=audio.state==='running';enable.textContent=enabled?'Desactivar sonido':'Activar sonido';if(enabled&&pending)tone();}catch{message.textContent='No se pudo activar el sonido en este dispositivo.';}};
async function poll(){if(!alive||busy||document.visibilityState!=='visible')return;busy=true;const current=epoch;try{
const u=await db.auth.getUser();if(u.error||!u.data?.user){silence();return;}const rr=await db.rpc('pe_my_role');if(rr.error||rr.data!==role){silence();return;}
let count=0;
if(role==='merchant'){const bs=await db.rpc('pe_my_businesses');if(bs.error)throw bs.error;const ids=(bs.data||[]).map(x=>x.business_id);const rows=await Promise.all(ids.map(id=>db.rpc('pe_list_orders_qa',{p_business:id})));if(rows.some(x=>x.error))throw Error('No se pudo consultar pedidos');count=rows.flatMap(x=>x.data||[]).filter(o=>o.status==='pending_restaurant').length;}
else{const f=await db.rpc('pe_rider_feed_qa');if(f.error)throw f.error;count=f.data?.online===true&&!f.data?.assigned?(f.data.offers||[]).length:0;}
if(current!==epoch||!alive)return;authorized=true;pending=count;lastPoll=Date.now();box.hidden=false;message.textContent=pending?(role==='merchant'?pending+' pedido(s) esperando aceptación o rechazo.':pending+' servicio(s) disponible(s) cerca de ti.'):'Sin avisos pendientes.';if(!pending&&enabled)box.hidden=true;if(pending&&enabled&&Date.now()-lastRing>=4000)tone();
}catch{if(current===epoch){pending=0;if(authorized){box.hidden=false;message.textContent='No se pudieron actualizar los avisos. Revisa la conexión.';}else box.hidden=true;}}finally{busy=false;}}
const timer=setInterval(poll,5000),ringTimer=setInterval(()=>{if(Date.now()-lastPoll<15000&&Date.now()-lastRing>=4000)tone();},1000);
document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible')poll();});
db.auth.onAuthStateChange(event=>{if(event==='SIGNED_OUT'){epoch++;silence();enabled=false;enable.textContent='Activar sonido';}else if(event==='SIGNED_IN')setTimeout(poll,0);});
root.addEventListener('pagehide',()=>{alive=false;pending=0;clearInterval(timer);clearInterval(ringTimer);audio?.close().catch(()=>{});},{once:true});
poll();
}
root.PELiveAlert=Object.freeze({start});
})(window);