(function(root){'use strict';
const terminal=['delivered','rejected','cancelled'];
function actions(o){const a=[];if(['pending_restaurant','accepted','preparing','ready'].includes(o.status))a.push(['cancel','Cancelar pedido']);if(!o.pickup_local&&o.rider_assigned&&['accepted','preparing','ready'].includes(o.status))a.push(['release_rider','Liberar repartidor']);if(o.status==='on_the_way'&&o.pin_locked)a.push(['unlock_pin','Desbloquear PIN']);return a;}
function validPrice(x){
 if(!['flat','started','half_started','proportional'].includes(x.mode)||!Number.isInteger(x.included)||x.included<0||x.included>10000||!Number.isInteger(x.extra)||x.extra<0||x.extra>3000)return false;
 if(x.mode==='half_started'&&x.extra%2!==0)return false;
 const km=Math.max(0,x.radius-x.included)/1000;
 return x.fee+(x.mode==='flat'?0:x.mode==='half_started'?Math.ceil(km*2)*x.extra/2:x.mode==='started'?Math.ceil(km)*x.extra:Math.round(km*x.extra))<=3000;
}
function validConfig(x){return typeof x.enabled==='boolean'&&Number.isInteger(x.fee)&&x.fee>=600&&x.fee<=3000&&Number.isInteger(x.radius)&&x.radius>=500&&x.radius<=10000&&Number.isInteger(x.rider_radius)&&x.rider_radius>=500&&x.rider_radius<=10000&&typeof x.reason==='string'&&x.reason.trim().length>=5&&x.reason.trim().length<=300;}
const periods={today:'Hoy',yesterday:'Ayer',week:'Esta semana',lastWeek:'Semana pasada',month:'Este mes',lastMonth:'Mes pasado',all:'Todo',range:'Rango personalizado'};
function periodBounds(key,from,to,now=new Date()){
 const iso=d=>d.toISOString().slice(0,10);
 const parts=Object.fromEntries(new Intl.DateTimeFormat('en-CA',{timeZone:'America/Lima',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(now).map(x=>[x.type,x.value]));
 const day=new Date(Date.UTC(+parts.year,+parts.month-1,+parts.day));
 const shift=n=>iso(new Date(+day+n*86400000));
 const monday=-((day.getUTCDay()+6)%7);
 const month=(m,d)=>iso(new Date(Date.UTC(+parts.year,+parts.month-1+m,d)));
 const valid=v=>/^\d{4}-\d{2}-\d{2}$/.test(v)&&v.slice(0,4)!=='0000'&&Number.isFinite(Date.parse(v))&&iso(new Date(v))===v;
 switch(key){
 case 'today':return [shift(0),shift(0)];
 case 'yesterday':return [shift(-1),shift(-1)];
 case 'week':return [shift(monday),shift(monday+6)];
 case 'lastWeek':return [shift(monday-7),shift(monday-1)];
 case 'month':return [month(0,1),month(1,0)];
 case 'lastMonth':return [month(-1,1),month(0,0)];
 case 'all':return [null,null];
 case 'range':if(valid(from)&&valid(to)&&from<=to)return [from,to];
 }
 throw Error('Selecciona un rango de fechas válido.');
}
function reviewReasons(o){
 const result=[];
 if(o.pin_locked)result.push('PIN bloqueado');
 if(o.payment_review)result.push('Revisar pago');
 if([o.merchant_stars,o.rider_stars].some(n=>n!=null&&n<=2))result.push('Calificación baja');
 return result;
}
function modality(o){
 if(o.pickup_local)return 'Recojo en local';
 if(o.fulfillment==='own')return 'Entrega propia';
 if(o.rider_assigned)return 'Repartidor · '+(o.rider_name||'Asignado');
 return terminal.includes(o.status)?'Delivery':'Sin repartidor asignado';
}
if(typeof module!=='undefined'&&module.exports){module.exports={validPrice,periodBounds,modality,reviewReasons,actions,validConfig,terminal};return;}
const $=id=>document.getElementById(id),db=PEBackend.client(),status=t=>$('status').textContent=t,el=(tag,cls,value)=>{const e=document.createElement(tag);if(cls)e.className=cls;if(value!==undefined)e.textContent=value;return e;},money=c=>'S/ '+(c/100).toFixed(2),date=v=>new Date(v).toLocaleString('es-PE',{timeZone:'America/Lima',dateStyle:'short',timeStyle:'short'});
let snapshot=null,busy=false,loading=false,target=null,orderOffset=0,orderSeq=0;
const query=new URLSearchParams(location.search),view=query.get("view")||"summary";
const period=$('period'),from=$('from'),to=$('to');
for(const [k,v] of Object.entries(periods))period.add(new Option(v,k));
$('period-bar').hidden=!['summary','orders'].includes(view);
period.value=Object.hasOwn(periods,query.get('period'))?query.get('period'):'today';
[from.value,to.value]=periodBounds('today');
if(period.value==='range'){
 try{[from.value,to.value]=periodBounds('range',query.get('from'),query.get('to'));}
 catch{period.value='today';}
}
let applied=period.value,bounds=periodBounds(applied,from.value,to.value),summarySeq=0;
$('dates').hidden=period.value!=='range';
function periodLink(href){
 if(!href.includes('view=orders'))return href;
 const params=new URLSearchParams({period:applied});
 if(applied==='range'){params.set('from',bounds[0]);params.set('to',bounds[1]);}
 return href+'&'+params;
}
function applyPeriod(){
 try{
  const range=periodBounds(period.value,from.value,to.value);
  applied=period.value;bounds=range;
  $('period-error').textContent='';
  if(view==='orders')renderOrders(0);else renderMetrics();
 }catch(e){$('period-error').textContent=e.message;}
}
period.onchange=()=>{$('dates').hidden=period.value!=='range';if($('dates').hidden)applyPeriod();};
$('apply-dates').onclick=applyPeriod;
async function report(summary,filter='all',offset=0){
 if(applied!=='range')bounds=periodBounds(applied);
 $('period-caption').textContent='Fecha de creación · '+(bounds[0]?bounds.map(v=>v.split('-').reverse().join('/')).join(' – '):'Todo el historial')+' · Lima';
 return rpc('period',{p_start:bounds[0],p_end:bounds[1],p_summary:summary,p_filter:filter,p_offset:offset});
}
async function renderMetrics(){
 if(view!=='summary'||!snapshot)return;
 const seq=++summarySeq;
 $('metrics').replaceChildren(el('p','admin-muted','Consultando periodo…'));
 try{
  const m=await report(true);
  if(seq!==summarySeq)return;
  const cards=[
   ['Entregados',m.delivered,'portal.html?view=orders&filter=delivered'],
   ['En curso',m.active,'portal.html?view=orders&filter=active'],
   ['Restaurantes activos · ahora',snapshot.metrics.merchants,'portal.html?view=businesses&status=active'],
   ['Repartidores conectados · ahora',m.online,null],
   ['Solicitudes pendientes · ahora',snapshot.pending??'—','repartidores-qa.html?kind=all&state=open'],
   ['Venta bruta registrada',money(m.gross_sales_cents),'portal.html?view=orders&filter=delivered&metric=sales'],
   ['Delivery bruto registrado',money(m.gross_delivery_cents),'portal.html?view=orders&filter=delivered&metric=delivery']
  ];
  $('metrics').replaceChildren(...cards.map(([k,v,href])=>{
   const a=el('article','pe-kpi');
   a.append(el('small','',k),el('strong','',String(v)));
   if(href){const link=el('a','pe-detail-link','Ver');link.href=periodLink(href);link.setAttribute('aria-label','Ver '+k.toLowerCase());a.append(link);}
   return a;
  }));
 }catch{if(seq===summarySeq)$('metrics').replaceChildren(el('p','admin-muted','No se pudo consultar el periodo. Pulsa actualizar para reintentar.'));}
}
function orderDetails(o){
 const d=el('details','pe-order-details');
 d.append(el('summary','','Ver detalle del pedido'));
 const line=(label,value)=>{const p=el('p');p.append(el('strong','',label+' · '),document.createTextNode(String(value)));d.append(p);};
 line('Cliente',o.customer_name||'Cliente');
 line('Modalidad',modality(o));
 for(const i of o.items||[])line(i.qty+' × '+i.name,(i.options||[]).map(x=>x.label).join(', ')||'Sin complementos');
 line('Productos',money(o.subtotal_cents));line('Delivery',money(o.delivery_cents));
 line('Total',money(o.subtotal_cents+o.delivery_cents));
 if(o.commission_cents!=null){line('Comisión del comercio',money(o.commission_cents));line('IGV',money(o.igv_cents));}
 const state=({confirmed:'Confirmado',pending:'Pendiente',rejected:'Rechazado'})[o.payment_state];
 line('Pago',o.payment_state?[state||'Requiere revisión',o.payment_method?.toUpperCase(),money(o.payment_cents)].filter(Boolean).join(' · '):'Sin registro vinculado');
 line('Recibido',date(o.created_at));
 for(const item of o.timeline||[])if(item.at&&Number.isFinite(Date.parse(item.at)))line(PEOrders.labels[item.status]||'Actualización',date(item.at));
 for(const [key,name] of [['merchant','Comercio'],['rider','Repartidor']]){
  const n=o[key+'_stars'];if(n!=null)line(name,n+' / 5 · '+(o[key+'_comment']||'Sin comentario'));
 }
 return d;
}
async function rpc(n,a={}){const r=await db.rpc('pe_admin_'+n+'_qa',a);if(r.error)throw Error(r.error.message);return r.data;}
function btn(text,fn){const b=el('button','',text);b.type='button';b.onclick=fn;return b;}
function reasonDialog(kind,id,action,title){if(busy)return;target={kind,id,action};$('action-title').textContent=title;$('action-message').textContent=kind==='order'&&action==='release_rider'?'El pedido volverá a las ofertas cercanas. Solo antes del recojo.':'La intervención quedará registrada en auditoría. Sin cobros ni transferencias.';$('reason-form').reset();$('action-error').textContent='';$('reason-dialog').showModal();}
async function renderOrders(offset=0){
 if(view!=='orders')return;orderOffset=Number.isInteger(offset)?offset:0;const seq=++orderSeq,filter=$('filter').value;let page;try{$('order-pager').replaceChildren();$('order-list').replaceChildren(el('p','admin-muted','Cargando pedidos…'));page=await report(false,filter,orderOffset);if(seq!==orderSeq)return;}catch(e){if(seq===orderSeq)$('order-list').replaceChildren(el('p','admin-muted','No se pudieron consultar los pedidos. Pulsa actualizar para reintentar.'));return;}const rows=page.rows;
 const cards=rows.map(o=>{
  const c=el('article'),h=el('div','order-head'),name=el('div');name.append(el('h2','',o.code+' · '+o.business_name),el('small','',date(o.created_at)));h.append(name,el('span','order-status '+o.status,PEOrders.labels[o.status]||o.status));c.append(h,el('p','',(query.get('metric')==='sales'?'Productos: '+money(o.subtotal_cents):query.get('metric')==='delivery'?'Delivery: '+money(o.delivery_cents):'Total: '+money(o.subtotal_cents+o.delivery_cents))+' · '+(o.district||'Sin distrito')),el('p','admin-muted',modality(o)));
  const reasons=reviewReasons(o);
  if(reasons.length)c.append(el('p','pe-review-alert',reasons.join(' · ')));
  c.append(orderDetails(o));
  const a=el('div','admin-actions');for(const [key,label] of actions(o))a.append(btn(label,()=>reasonDialog('order',o.id,key,label)));if(a.children.length)c.append(a);return c;
 });
 $('order-list').replaceChildren(...(cards.length?cards:[el('p','admin-muted','No hay pedidos para este filtro.')]));PEAdminUI.pagination($('order-pager'),Number(page.total),orderOffset,50,renderOrders);
}
function render(){
 renderMetrics();renderOrders(orderOffset);const live=snapshot.orders.filter(o=>!terminal.includes(o.status));$('live-orders').replaceChildren(...(live.length?live.slice(0,5).map(o=>{const a=el('article','pe-live-row');const d=el('div');d.append(el('strong','',o.business_name),el('small','',o.code+' · '+money(o.subtotal_cents+o.delivery_cents)));a.append(d,el('span','order-status',PEOrders.labels[o.status]||o.status));return a;}):[el('div','pe-empty','No hay pedidos en curso. Los nuevos pedidos aparecerán aquí.')]));
 renderBusinesses();
 const f=$('config-form'),c=snapshot.config;f.elements.enabled.checked=c.enabled;f.elements.price_mode.value=c.price_mode||'flat';f.elements.included.value=(c.included_m??3000)/1000;f.elements.extra.value=((c.extra_cents??100)/100).toFixed(2);f.elements.fee.value=(c.fee_cents/100).toFixed(2);f.elements.radius.value=c.radius_m/1000;f.elements.rider_radius.value=c.rider_radius_m/1000;f.elements.reason.value='';$('config-summary').replaceChildren(...[['Recepción de pedidos',c.enabled?'Habilitada':'Pausada'],['Tarifa de delivery',money(c.fee_cents)+(c.price_mode==='half_started'?' hasta '+c.included_m/1000+' km · '+money(c.extra_cents/2)+' por cada 500 m adicionales iniciados':c.price_mode==='started'||c.price_mode==='proportional'?' hasta '+c.included_m/1000+' km · '+money(c.extra_cents)+' por km adicional '+(c.price_mode==='started'?'iniciado':'proporcional'):' fija')],['Cobertura del cliente',(c.radius_m/1000)+' km'],['Búsqueda de repartidor',(c.rider_radius_m/1000)+' km'],['Compra mínima','S/ 20.00']].map(([k,v])=>{const a=el('div','pe-data-row');a.append(el('span','',k),el('strong','',v));return a;}));
 const auditNames={support_created:'Solicitud de soporte',rider_suspended:'Repartidor suspendido',rider_reactivated:'Repartidor reactivado',settlement_prepared:'Liquidación preparada',support_reply:'Respuesta de soporte',policy_publish:'Publicación de política',rider_checklist:'Revisión documental',rider_review:'Revisión de repartidor',settlement_simulated:'Liquidación simulada',delivery_config:'Configuración de delivery',business_status:'Estado de restaurante',cancelled:'Pedido cancelado',rider_released:'Repartidor liberado',pin_unlocked:'PIN desbloqueado'};
 const audit=snapshot.audit.map(x=>{const a=el('article','audit-row');a.append(el('strong','',auditNames[x.action]||x.action),el('p','',x.reason),el('small','',date(x.created_at)));return a;});$('audit-list').replaceChildren(...(audit.length?audit:[el('p','admin-muted','Aún no hay intervenciones.')]));
}
function renderBusinesses(){if(!snapshot)return; const businesses=snapshot.businesses.filter(b=>$('business-filter').value==='all'||b.status===$('business-filter').value).map(b=>{const a=el('article'),h=el('div','order-head');h.append(el('h2','',b.name),el('span','pe-state '+(b.status==='active'?'good':''),({active:'Activo',pending:'Pendiente',suspended:'Suspendido'})[b.status]||b.status));a.append(h,el('p','admin-muted',b.district+' · '+(b.located?'Ubicación configurada':'Falta ubicación')+' · '+(({own:'Delivery propio',platform:'Pacha Eats',mixed:'Mixto',unconfigured:'Sin modalidad'})[b.delivery_mode]||b.delivery_mode)));const row=el('div','admin-actions');const link=el('a','pe-detail-link','Ver detalles');link.href='entidades.html?kind=merchant&id='+encodeURIComponent(b.id);row.append(link);if(b.status==='active')row.append(btn('Suspender restaurante',()=>reasonDialog('business',b.id,'suspended','Suspender restaurante')));else row.append(btn(b.status==='pending'?'Aprobar restaurante':'Reactivar restaurante',()=>reasonDialog('business',b.id,'active','Activar restaurante')));a.append(row);return a;});
 $('business-list').replaceChildren(...(businesses.length?businesses:[el('p','admin-muted','No hay restaurantes para este estado.')]));
}
let monitoring=false,priority=query.get('incident');
const watch=el('section','pe-incidents');
watch.hidden=true;
$('dashboard').prepend(watch);
const reasonsByKind={waiting:'Recojo pendiente',released:'Repartidor liberado',kitchen:'Demora en cocina',no_rider:'Sin repartidor',custody:'Urgente · revisar custodia'};
async function incidents(){
 if(monitoring||document.hidden||!snapshot)return;
 monitoring=true;
 try{
  const {data,error}=await db.rpc('pe_watch_list');
  if(error||!Array.isArray(data))throw Error();
  const expanded=new Set(Array.from(watch.querySelectorAll('details[open]'),d=>d.dataset.id));
  watch.replaceChildren(el('h2','','Incidencias por atender · '+data.length));
  watch.hidden=!data.length;
  for(const i of data){
   const item=el('details','pe-order-details');item.dataset.id=i.id;
   item.open=expanded.has(i.id)||i.id===priority;
   item.append(el('summary','',(reasonsByKind[i.kind]||'Atención')+' · PE-'+i.order.slice(0,8).toUpperCase()),
    el('strong','',i.business),el('p','',date(i.created)+' · '+(PEOrders.labels[i.status]||i.status)+' · '+money(i.total)),
    el('p','','Alerta desde '+date(i.opened)));
   for(const product of i.items||[])item.append(el('p','',product.qty+' × '+product.name));
   const resolve=btn('Registrar atención',async()=>{
    const reason=window.prompt('Indica la intervención realizada (5 a 300 caracteres)');
    if(reason===null)return;
    if(reason.trim().length<5||reason.trim().length>300){status('Indica una intervención de 5 a 300 caracteres.');return;}
    resolve.disabled=true;
    try{const result=await db.rpc('pe_watch_list',{p_close:i.id,p_action:reason.trim()});if(result.error)throw result.error;await incidents();}
    catch{status('No se pudo guardar la atención. Vuelve a intentar.');}finally{resolve.disabled=false;}
   });
   item.append(resolve);watch.append(item);
   if(i.id===priority){priority=null;requestAnimationFrame(()=>item.scrollIntoView({block:'center'}));}
  }
 }catch{if(!watch.children.length){watch.hidden=false;watch.textContent='No se pudieron consultar las incidencias. Se reintentará automáticamente.';}}
 finally{monitoring=false;}
}
setInterval(incidents,20000);
document.addEventListener('visibilitychange',incidents);
async function refresh(){if(busy||loading)return;loading=true;$('refresh').disabled=true;try{snapshot=await rpc('dashboard');try{snapshot.pending=Number((await PEAdminUI.insight(db,'applications',{limit:1})).pending);}catch{}render();$('dashboard').hidden=false;incidents();status('Actualizado: '+date(new Date()));}catch(e){$('dashboard').hidden=true;status('No se pudo cargar el panel: '+e.message);}finally{loading=false;$('refresh').disabled=false;}}
$('edit-config').onclick=()=>{$('config-feedback').textContent='';$('config-dialog').showModal();};$('close-config').onclick=()=>{$('config-dialog').close();render();};if(Array.from($('filter').options).some(o=>o.value===query.get('filter')))$('filter').value=query.get('filter');if(Array.from($('business-filter').options).some(o=>o.value===query.get('status')))$('business-filter').value=query.get('status');$('filter').onchange=()=>renderOrders(0);$('business-filter').onchange=renderBusinesses;$('refresh').onclick=refresh;$('logout').onclick=async()=>{try{await db.rpc('pe_push_device_qa',{p_disable:true});}catch{}try{await window.Capacitor?.Plugins?.PushNotifications?.unregister?.();}catch{}await db.auth.signOut({scope:'local'});location.replace('login.html');};$('action-close').onclick=()=>$('reason-dialog').close();
$('reason-form').onsubmit=async e=>{e.preventDefault();if(busy||!target)return;const reason=String(new FormData(e.currentTarget).get('reason')).trim(),t=target;if(reason.length<5)return;busy=true;$('action-submit').disabled=true;try{await rpc(t.kind,t.kind==='order'?{p_id:t.id,p_action:t.action,p_reason:reason}:{p_id:t.id,p_status:t.action,p_reason:reason});$('reason-dialog').close();target=null;status('Intervención registrada.');}catch(e){$('action-error').textContent=e.message;}finally{busy=false;$('action-submit').disabled=false;if(!target)await refresh();}};
$('config-form').onsubmit=async e=>{e.preventDefault();if(busy)return;const d=new FormData(e.currentTarget),x={mode:d.get('price_mode'),included:Math.round(Number(d.get('included'))*1000),extra:Math.round(Number(d.get('extra'))*100),enabled:d.has('enabled'),fee:Math.round(Number(d.get('fee'))*100),radius:Math.round(Number(d.get('radius'))*1000),rider_radius:Math.round(Number(d.get('rider_radius'))*1000),reason:String(d.get('reason')).trim()};if(x.mode==='half_started'&&x.extra%2!==0){$('config-feedback').textContent='Usa un precio por kilómetro divisible en dos partes iguales en céntimos.';return;}if(!validConfig(x)||!validPrice(x)){$('config-feedback').textContent='Revisa los valores y el motivo. El envío máximo dentro de la cobertura no debe superar S/ 30.';return;}busy=true;const b=$('config-form').querySelector('button');b.disabled=true;try{await rpc('route',{p_included:x.included,p_extra:x.extra,p_mode:x.mode,p_enabled:x.enabled,p_fee:x.fee,p_radius:x.radius,p_rider_radius:x.rider_radius,p_reason:x.reason});$('config-feedback').textContent='Configuración guardada.';$('config-dialog').close();$('config-saved').textContent='Configuración actualizada correctamente.';}catch(e){$('config-feedback').textContent=e.message;return;}finally{busy=false;b.disabled=false;}await refresh();};
(async()=>{try{const r=await db.auth.getUser(),role=await db.rpc('pe_my_role');if(r.error||!r.data?.user||role.error||role.data!=='superadmin'){location.replace('login.html');return;}const aal=await db.auth.mfa.getAuthenticatorAssuranceLevel();if(aal.error||aal.data.currentLevel!=='aal2'){location.replace('login.html');return;}const user=r.data.user;let profile;try{profile=await db.from('pe_profiles').select('display_name').eq('id',user.id).maybeSingle();}catch{}const name=profile?.data?.display_name||user.user_metadata?.first_name||user.user_metadata?.full_name||user.email||'';$('admin-greeting').textContent=PEAdminUI.greeting(name);$('admin-greeting').hidden=view!=='summary';await refresh();}catch(e){status('No se pudo verificar el acceso.');}})();
})(typeof window==='undefined'?globalThis:window);
