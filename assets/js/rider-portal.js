(async function(){'use strict';const $=id=>document.getElementById(id),R=window.PERiders,db=PEBackend.client(),status=t=>{$('status').textContent=t;$('status').classList.remove('pe-loading-status');},money=c=>'S/ '+(c/100).toFixed(2),el=(t,c,v)=>{const n=document.createElement(t);if(c)n.className=c;if(v!==undefined)n.textContent=v;return n;};let busy=false,loading=false,online=false,watch=null,lastSent=0,generation=0,pinOrder=null,pinAction='deliver',enabled=false,timer=null,active=true,point=null;
function btn(t,fn){const b=el('button','primary wide',t);b.type='button';b.onclick=fn;return b;}
function stopWatch(){window.PERiderPresence?.stopLocal();}async function offline(){await window.PERiderPresence?.disconnect();online=false;await refresh();}function connect(){window.PERiderPresence?.connect();}
function block(title,data,coords=false){const d=el('div','pickup-block');d.append(el('strong','',title),el('p','',[data?.address,data?.reference,data?.district].filter(Boolean).join(' · ')||'Pendiente'));if(coords&&R.pointValid(data?.latitude,data?.longitude)){const nav=el('div','pickup-nav');nav.append(el('strong','',title.includes('recojo')?'Iniciar navegación':'Navegar hacia el destino'));const link=el('a','pe-google-nav','Google Maps');link.href='https://www.google.com/maps/dir/?api=1&destination='+encodeURIComponent(data.latitude+','+data.longitude)+'&dir_action=navigate';link.target='_blank';link.rel='noopener noreferrer';nav.append(link);d.append(nav);}return d;}
async function action(o,a){if(busy)return;if(a==='deliver'||(a==='pickup'&&o.pickup_pin_required)){pinOrder=o.id;pinAction=a;$('pin-form').reset();$('pin-error').textContent='';$('pin-dialog-title').textContent=a==='pickup'?'Confirmar recojo':'Confirmar entrega';$('pin-dialog-help').textContent=a==='pickup'?'Solicita al restaurante su código de recojo de cuatro dígitos cuando te entregue el pedido.':'Pide al cliente su código de entrega de cuatro dígitos (seis en pedidos anteriores).';$('pin').pattern=a==='pickup'?'[0-9]{4}':'(?:[0-9]{4}|[0-9]{6})';$('pin').maxLength=a==='pickup'?4:6;$('pin-dialog').showModal();return;}if(a==='release'){if(!confirm('¿Renunciar al servicio? El pedido seguirá activo y podrá asignarse a otro repartidor.'))return;}if(a==='accept'&&!confirm('¿Aceptar este pedido de prueba? Solo podrás gestionar uno a la vez.'))return;busy=true;try{const result=await R.action(o.id,a);if(result?.ok===false)throw Error(result.message);status(a==='release'?'Servicio liberado.':a==='decline'?'Pedido rechazado.':'Cambio guardado.');}catch(e){status(e.message);}finally{busy=false;await refresh();}}
const UX=window.PEDeliveryUX;
let chosenOffer=null,lastFeed=null,previousAssignment=null,assignmentObserved=false,mapState=null;
const seenPickups=new Set();
function storeName(o){return String(o.business_name||'Restaurante').replace(/\s*\(prueba\)\s*$/i,'');}
function mapSlot(card,o,assigned){const slot=el('div','pe-job-map-slot');slot.dataset.mapFor=o.id;slot.dataset.mapAssigned=String(assigned);card.append(slot);return slot;}
function clearServiceMap(){if(mapState){mapState.adapter.remove();mapState=null;}}
function syncServiceMap(){
 const f=lastFeed;if(!f){clearServiceMap();return;}
 const o=f.assigned||f.offers.find(x=>x.id===chosenOffer),isAssigned=!!f.assigned;
 if(!o){clearServiceMap();return;}
 const data=UX.mapPoints(o,f.rider_position,isAssigned);
 const slot=Array.from(document.querySelectorAll('.pe-job-map-slot')).find(x=>x.dataset.mapFor===o.id&&x.dataset.mapAssigned===String(isAssigned));
 if(!slot||!data.target||!slot.parentElement.offsetWidth){clearServiceMap();return;}
 const key=o.id+':'+data.targetKind;
 if(!mapState||mapState.key!==key){clearServiceMap();const target=el('div','pe-rider-map-view');slot.append(target);try{const adapter=UX.makeMap(target);if(!adapter){target.remove();return;}mapState={key,target,adapter};}catch{target.remove();return;}}
 else if(mapState.target.parentNode!==slot)slot.append(mapState.target);
 try{mapState.adapter.update(data);}catch{clearServiceMap();}
}
function offer(o){
 const c=el('article','rider-offer pe-rider-job'),selected=o.id===chosenOffer;
 if(selected&&UX.point(o.pickup))mapSlot(c,o,false);
 const b=el('div','pe-rider-job-body');
 b.append(el('small','pe-job-kicker','Solicitud disponible'),el('h2','pe-job-title',storeName(o)),el('small','pe-job-code',o.code+' · '+(PEOrders.labels[o.status]||o.status)));
 const amount=el('div','pe-job-amount'),fee=el('div'),distance=el('div');
 fee.append(el('small','','Ingreso bruto de prueba'),el('strong','',money(o.fee_cents)));
 distance.append(el('small','','Distancia al recojo'),el('strong','',Number.isFinite(o.distance_m)?(o.distance_m/1000).toFixed(1)+' km':'Pendiente'));
 amount.append(fee,distance);b.append(amount,el('p','hint','Distancia en línea recta.'));
 const route=el('div','pe-job-route'),pickup=el('div'),destination=el('div');pickup.append(el('strong','','Recojo · '+storeName(o)),el('p','',[o.pickup?.address,o.pickup?.district].filter(Boolean).join(' · ')||'Ubicación disponible al aceptar'));
 destination.append(el('strong','','Entrega · '+(o.district||'Distrito por confirmar')),el('p','','Dirección exacta disponible después del recojo.'));
 route.append(el('span','pe-job-dot','P'),pickup,el('span','pe-job-dot end','⌂'),destination);b.append(route);
 if(UX.point(o.pickup)&&!selected){const mapButton=btn('Mostrar mapa de recojo',()=>{chosenOffer=o.id;renderServices(lastFeed);const card=document.querySelector('[data-map-for="'+CSS.escape(o.id)+'"]');card?.scrollIntoView({block:'nearest',behavior:matchMedia('(prefers-reduced-motion: reduce)').matches?'instant':'smooth'});});mapButton.className='pe-job-map-toggle';b.append(mapButton);}
 b.append(btn('Aceptar pedido',()=>action(o,'accept')));const reject=btn('Rechazar pedido',()=>action(o,'decline'));reject.className='wide pe-release-service';b.append(reject);c.append(b);return c;
}
function assigned(o){
 const phase=UX.riderPhase(o),picked=UX.picked(o.status),c=el('article','pe-assigned-service pe-rider-job');const slot=mapSlot(c,o,true);
 const b=el('div','pe-rider-job-body');b.append(el('small','pe-job-kicker',o.code),el('h2','pe-job-title',phase.title),el('p','hint',phase.text),UX.riderSteps(o));
 const amount=el('div','pe-job-amount'),fee=el('div'),stage=el('div');fee.append(el('small','','Ingreso bruto de prueba'),el('strong','',money(o.fee_cents)));stage.append(el('small','','Estado del pedido'),el('strong','pe-job-zone',PEOrders.labels[o.status]||o.status));amount.append(fee,stage);b.append(amount);
 const pickup=block('1 · Lugar de recojo',o.pickup,!picked);pickup.classList.add('pe-pickup-stage');pickup.insertBefore(el('h3','pe-stage-name',storeName(o)),pickup.children[1]);if(picked)pickup.append(el('p','pe-stage-done','✓ Recojo confirmado'));b.append(pickup);
 const items=el('details','pe-service-items');items.append(el('summary','','Contenido del pedido'));for(const i of o.items||[]){const row=el('div','order-line');row.append(el('p','',i.qty+' × '+i.name));if(i.options?.length)row.append(el('small','',i.options.map(x=>x.label).join(' · ')));items.append(row);}b.append(items);
 const delivery=block('2 · Lugar de entrega',o.destination,picked);delivery.classList.add('pe-delivery-stage');if(!picked)delivery.append(el('p','hint','La dirección exacta y la navegación se habilitan al confirmar el recojo.'));if(o.status==='on_the_way'&&o.contact){
  const number=o.contact;
  if(/^\+[1-9]\d{6,14}$/.test(number)){
   const row=el('div','pickup-nav');
   for(const [mode,label] of [['whatsapp','WhatsApp'],['call','Llamar']]){
    const go=btn(label,async()=>{
     try{
      if(window.Capacitor?.isNativePlatform?.())await window.Capacitor.Plugins.SocialAuth.contactCustomer({mode,number});
      else location.href=mode==='call'?'tel:'+number:'https://wa.me/'+number.slice(1);
     }catch{status('No se pudo abrir la aplicación. Usa el número de la entrega.');}
    });
    go.style.cssText='flex:1;min-height:44px;border-radius:12px;background:'+(mode==='call'?'#c82416':'#08734a')+';color:white';
    row.append(go);
   }
   row.style.cssText='display:flex;gap:10px;margin-top:10px';
   delivery.append(el('strong','','Contacto del cliente'),el('p','',number),row);
  }
 }
 b.append(delivery);
 const a=R.nextAction(o);if(o.status==='ready'&&o.pickup_verified_by_merchant){const pin=el('div','pe-rider-pickup-pin');pin.append(el('strong','','Código de recojo'),el('p','','Muéstralo al restaurante cuando te entregue el pedido.'));if(o.pickup_pin_locked)pin.append(el('p','rider-warning','Código bloqueado. Pide al restaurante que genere uno nuevo.'));else if(o.pickup_pin)pin.append(el('strong','pe-rider-pin-value',o.pickup_pin));pin.append(el('p','hint','En espera de confirmación del restaurante.'));b.append(pin);}else if(o.status==='ready'&&o.pickup_pin_locked)b.append(el('p','rider-warning','Código de recojo bloqueado. Pide al restaurante que genere uno nuevo.'));else if(a)b.append(btn(a[1],()=>action(o,a[0])));else b.append(el('p','rider-warning',o.pin_locked?'PIN bloqueado. Contacta administración.':'Espera a que el restaurante marque el pedido como listo.'));
 if(!picked&&['accepted','preparing','ready'].includes(o.status)){const release=btn('Renunciar al servicio',()=>action(o,'release'));release.className='wide pe-release-service';b.append(release);}else if(picked)b.append(el('p','hint','Si tienes una incidencia después del recojo, contacta a administración.'));c.append(b);return c;
}
function pickupReceipt(o){
 if(seenPickups.has(o.id))return;seenPickups.add(o.id);try{if(sessionStorage.getItem('pe_pickup_receipt:'+o.id))return;sessionStorage.setItem('pe_pickup_receipt:'+o.id,'1');}catch{}
 const dialog=$('pickup-receipt');if(!dialog||dialog.open)return;$('pickup-receipt-store').textContent=storeName(o);$('pickup-receipt-code').textContent=o.code;$('pickup-receipt-message').textContent=o.status==='on_the_way'?'La entrega está en curso.':'Ya puedes continuar con la entrega.';dialog.showModal();
}
function renderServices(f){
 if(!f)return;
 if(!f.assigned&&!f.offers.some(o=>o.id===chosenOffer))chosenOffer=f.offers.find(o=>UX.point(o.pickup))?.id||null;
 if(f.assigned)chosenOffer=null;
 const oldOpen=$('assigned-content').querySelector('.pe-service-items')?.open;
 $('assigned').hidden=!f.assigned;$('assigned-content').replaceChildren(...(f.assigned?[assigned(f.assigned)]:[]));
 if(oldOpen&&$('assigned-content').querySelector('.pe-service-items'))$('assigned-content').querySelector('.pe-service-items').open=true;
 $('offers').hidden=!!f.assigned;$('offer-list').replaceChildren(...f.offers.map(offer));syncServiceMap();
}
async function refresh(){if(!enabled||!active||busy||loading)return;loading=true;try{const f=await R.feed();online=f.online===true;$('presence-label').textContent=online?'Conectado':'Desconectado';$('presence-toggle').textContent=watch!==null||online?'Desconectarme':'Conectarme';$('completed').textContent=String(f.completed);$('gross').textContent=money(f.gross_cents);lastFeed=f;renderServices(f);if(assignmentObserved&&UX.pickupTransition(previousAssignment,f.assigned)&&!['account','vehicle','notifications'].includes(new URLSearchParams(location.search).get('view')))pickupReceipt(f.assigned);previousAssignment=f.assigned;assignmentObserved=true;$('offer-state').textContent=!online?'Conéctate para ver solicitudes cercanas.':f.offers.length?'Búsqueda progresiva de 3 a '+(f.rider_radius_m/1000)+' km alrededor del local.':'No hay solicitudes cerca de ti.';}catch(e){status('No se pudieron actualizar los pedidos: '+e.message);clearServiceMap();$('offer-list').replaceChildren();$('assigned-content').replaceChildren();}finally{loading=false;}}
if($('pickup-receipt-close'))$('pickup-receipt-close').onclick=()=>$('pickup-receipt').close();
window.addEventListener('pagehide',clearServiceMap,{once:true});
let profile=null;const originalApplication=$('application').parentNode;function restoreApplication(){if($('edit-rider-dialog').open)$('edit-rider-dialog').close();if($('application').parentNode!==originalApplication)originalApplication.insertBefore($('application'),$('dashboard'));}$('close-rider-edit').onclick=()=>{restoreApplication();$('application').hidden=true;};$('edit-rider-dialog').addEventListener('cancel',e=>{e.preventDefault();restoreApplication();$('application').hidden=true;});$('edit-rider-profile').onclick=editApplication;
const contacts=$('apply-form').elements;
for(const field of [contacts.identityFile,contacts.licenseFile,contacts.soatFile,contacts.portrait]){
 const text=document.createElement('span');text.className='pe-upload';text.textContent='Adjuntar foto';
 field.className='pe-file';field.after(text);field.onchange=()=>text.textContent=field.files[0]?.name||'Adjuntar foto';
}
async function prefill(p){
 if(!['pending','not_registered'].includes(p.status))return;

 if(!contacts.contactPhone.value)contacts.contactPhone.value=(p.phone||'').replace(/^\+51/,'');
 if(p.status==='pending')$('document-hint').textContent='Si ya enviaste tus fotos, adjunta solo las pendientes o las que quieras actualizar. La tarjeta de propiedad puede presentarse después.';
}
async function sendApplication(name,vehicle,plate){
 const brand=contacts.vehicleBrand.value.trim(),color=contacts.vehicleColor.value.trim();
 if(!brand||!color)throw Error('Completa la marca y el color del vehículo.');
 const docs={given:contacts.name.value.trim(),family:contacts.surname.value.trim()},hint=$('application-feedback');hint.textContent='Preparando documentos…';
 const files=[['Identidad',contacts.identityFile]];
 if(R.needsPlate(vehicle))files.push(['Licencia de conducir',contacts.licenseFile],['SOAT',contacts.soatFile]);
 for(const [label,field] of files){
  if(field.files[0])docs[label]=await PEEvidence.compress(field.files[0]);
  else if(profile?.status!=='pending')throw Error('Adjunta '+label);
 }
 const portrait=contacts.portrait.files[0];
 if(portrait){
  const bytes=Uint8Array.from(atob(await PEEvidence.compress(portrait)),c=>c.charCodeAt(0));
  const user=(await db.auth.getUser()).data.user;
  const path=user.id+'/'+crypto.randomUUID()+'.jpg';
  const upload=await db.storage.from('pe-profile-images').upload(path,new Blob([bytes],{type:'image/jpeg'}),{contentType:'image/jpeg',upsert:false});
  if(upload.error)throw upload.error;
  const photo=await db.rpc('pe_profile_photo_qa',{p_path:path});if(photo.error)throw photo.error;
  contacts.portrait.value='';
 }
 hint.textContent='Guardando solicitud…';
 const res=await db.rpc('pe_rider_register_vehicle',{p_name:name,p_vehicle:vehicle,p_plate:plate,p_brand:brand,p_color:color,p_phone:contacts.contactPhone.value,p_docs:docs});
 if(res.error)throw res.error;
 for(const field of [contacts.identityFile,contacts.licenseFile,contacts.soatFile])field.value='';
 hint.textContent='Solicitud guardada.';
}
function plateField(){const form=$('apply-form'),needed=R.needsPlate(form.elements.vehicle.value);$('license-row').hidden=$('soat-row').hidden=$('plate-label').hidden=!needed;form.elements.plate.required=needed;if(!needed)form.elements.plate.value='';for(const field of [contacts.licenseFile,contacts.soatFile])field.required=needed&&profile?.status!=='pending';contacts.identityFile.required=profile?.status!=='pending';}
async function editApplication(){
 if(!profile||busy)return;
 const details=await db.rpc('pe_rider_details_qa',{p_data:null});
 if(details.error||!details.data){status('No se pudieron consultar los datos del vehículo.');return;}
 const vehicleData=details.data;
 contacts.vehicleBrand.value=vehicleData.vehicle_brand||'';
 contacts.vehicleBrand.readOnly=!!contacts.vehicleBrand.value.trim();
 contacts.vehicleColor.value=vehicleData.vehicle_color||'';
 contacts.plate.readOnly=!!vehicleData.plate;
 $('application-dialog').close();const form=$('apply-form');const parts=(profile.name||'').split(' ');form.elements.name.value=profile.first_names||parts.shift();form.elements.surname.value=profile.last_names||parts.join(' ');form.elements.vehicle.value=profile.vehicle||'motorcycle';form.elements.plate.value=profile.plate||'';form.elements.name.readOnly=false;form.elements.vehicle.disabled=!!vehicleData.vehicle;$('apply-submit').textContent='Guardar datos';$('application').hidden=false;plateField();$('edit-rider-content').append($('application'));$('edit-rider-dialog').showModal();}
$('apply-form').elements.vehicle.onchange=plateField;plateField();$('edit-application').onclick=editApplication;$('complete-plate').onclick=editApplication;$('view-application').onclick=()=>{$('application-dialog').showModal();};$('close-application').onclick=()=>$('application-dialog').close();
async function load(){try{const p=await R.me();profile=p;plateField();prefill(p).catch(()=>{});window.dispatchEvent(new CustomEvent('pe-rider-profile',{detail:p}));restoreApplication();const steps=[['Enviada',p.submitted_at],['Recepcionada',p.submitted_at],['En revisión',p.review_started_at],['Resolución',p.reviewed_at]];$('review-steps').replaceChildren(...steps.map(([name,at],i)=>{const x=el('li',at?'done':'',i===3&&p.status==='approved'?'Aprobada':i===3&&p.status==='rejected'?'Rechazada':name);x.append(el('small','',at?new Date(at).toLocaleString('es-PE',{timeZone:'America/Lima'}):'Pendiente'));return x;}));$('application-observation').hidden=!p.observation;$('application-observation').textContent=p.observation?'Observación: '+p.observation:'';const registered=p.status!=='not_registered',approved=p.status==='approved'&&p.role==='rider',missing=registered&&R.needsPlate(p.vehicle)&&!p.plate;if(!approved&&enabled){stopWatch();online=false;}enabled=approved;$('edit-rider-profile').hidden=true;$('application').hidden=registered;$('pending').hidden=!registered;$('dashboard').hidden=!registered;$('rider-nearby').hidden=!approved;$('edit-application').hidden=p.status!=='pending';$('complete-plate').hidden=p.status!=='pending';$('rider-account-name').textContent=p.name||'';$('rider-vehicle').textContent=(R.vehicles[p.vehicle]||p.vehicle||'')+(R.needsPlate(p.vehicle)?' · Placa: '+(p.plate||'Pendiente'):' · Sin placa requerida');$('rider-account-state').textContent=approved?'Cuenta aprobada':p.status==='suspended'?'Cuenta suspendida':p.status==='rejected'?'Solicitud rechazada':p.observation?'Con observación':p.review_started_at?'En revisión':'Pendiente de aprobación';$('rider-name').textContent=p.name||'';$('presence-toggle').disabled=!approved||missing;$('refresh').disabled=!approved;$('presence-label').textContent=approved?'Desconectado':'Cuenta no habilitada';$('offer-state').textContent=approved?'Conéctate para ver solicitudes cercanas.':'Las solicitudes estarán disponibles tras la aprobación.';if(approved){$('pending-title').textContent='Solicitud aprobada';$('pending-message').textContent='Tu cuenta ya fue habilitada.';}else if(p.status==='rejected'){$('pending-title').textContent='Solicitud rechazada';$('pending-message').textContent='Contacta a administración para revisar tu solicitud.';}else if(p.status==='pending'){$('pending-title').textContent='Solicitud pendiente';$('pending-message').textContent=missing?'Completa el número de placa para que administración pueda aprobar tu cuenta.':'El administrador debe aprobar tu cuenta.';}if(approved){await refresh();if(!timer)timer=setInterval(async()=>{if(document.visibilityState!=='visible')return;await refresh();},10000);}status(approved||!registered?'':$('rider-account-state').textContent+'. Consulta Mi perfil para revisar tu solicitud.');}catch(e){status('No se pudo acceder al portal: '+e.message);$('retry-rider-session').hidden=false;}}
$('apply-form').onsubmit=async e=>{e.preventDefault();if(busy)return;const form=e.currentTarget,name=form.elements.name.value.trim()+' '+form.elements.surname.value.trim(),vehicle=form.elements.vehicle.value,plate=form.elements.plate.value;if(profile?.status==='approved'){status('Solicita el cambio de vehículo desde Mi vehículo.');return;}if(!R.validPlate(vehicle,plate)){status('Ingresa una placa de 5 a 8 caracteres alfanuméricos.');return;}busy=true;$('apply-submit').disabled=true;try{await sendApplication(name,vehicle,plate);}catch(e){$('application-feedback').textContent=e.message;status(e.message);return;}finally{busy=false;$('apply-submit').disabled=false;}await load();};$('check-approval').onclick=load;$('refresh').onclick=refresh;$('presence-toggle').onclick=()=>{if(!enabled||$('presence-toggle').disabled)return;if(watch!==null||online)offline();else connect();};$('logout').onclick=async()=>{try{if(enabled)await offline();await db.auth.signOut({scope:'local'});location.replace('login.html');}catch(e){status(e.message);}};$('pin-close').onclick=()=>$('pin-dialog').close();$('pin-form').onsubmit=async e=>{e.preventDefault();if(busy||!pinOrder)return;busy=true;$('pin-submit').disabled=true;try{const r=await R.action(pinOrder,pinAction,$('pin').value);if(r.ok){$('pin-dialog').close();pinOrder=null;}else $('pin-error').textContent=r.message;}catch(e){$('pin-error').textContent=e.message;}finally{busy=false;$('pin-submit').disabled=false;await refresh();}};window.addEventListener('pe-presence-change',()=>refresh());window.addEventListener('pe-rider-details-saved',()=>load());window.addEventListener('pagehide',()=>{active=false;if(timer)clearInterval(timer);},{once:true});
async function restore(){ $('retry-rider-session').hidden=true;$('status').textContent='Cargando tu cuenta…';$('status').classList.add('pe-loading-status');try{const s=await db.auth.getSession();if(s.error)throw s.error;if(!s.data?.session){location.replace('login.html');return;}const r=await db.auth.getUser();if(r.error){if(['session_not_found','refresh_token_not_found','user_not_found'].includes(r.error.code)){location.replace('login.html');return;}throw r.error;}if(!r.data?.user)throw Error('No se pudo confirmar la sesión.');await load();}catch{status('No se pudo verificar tu sesión. Comprueba tu conexión y reintenta.');$('retry-rider-session').hidden=false;}}$('retry-rider-session').onclick=restore;await restore();})();
