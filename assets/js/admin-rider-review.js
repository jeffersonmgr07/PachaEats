(async function(){'use strict';const $=id=>document.getElementById(id),db=PEBackend.client(),R=PERiders,status=t=>$('status').textContent=t;let busy=false,loading=false,offset=0,first=true,seq=0;async function authorized(){const [r,a]=await Promise.all([db.rpc('pe_my_role'),db.auth.mfa.getAuthenticatorAssuranceLevel()]);return !r.error&&r.data==='superadmin'&&!a.error&&a.data.currentLevel==='aal2';}function el(t,v){const n=document.createElement(t);n.textContent=v;return n;}async function refresh(next=offset){if(busy)return;offset=Number.isInteger(next)?next:0;const generation=++seq;try{if(!await authorized())throw Error('Acceso reservado a superadministración.');const kind=$('application-kind').value,state=$('application-state');let page=await PEAdminUI.insight(db,'applications',{kind,filter:state.value,offset});
 if(generation!==seq)return;
 const rows=page.rows,vehicles=$('vehicle-requests');
 vehicles.replaceChildren();vehicles.hidden=true;
 status('');
 if(kind!=='merchant'&&offset===0&&['all','open','pending'].includes(state.value)){
 const req=await db.rpc('pe_admin_vehicle_requests_qa');
 if(generation!==seq)return;
 if(req.error)throw Error('No se pudieron consultar los cambios de vehículo.');
 vehicles.hidden=!req.data.length;
 vehicles.replaceChildren(...req.data.map(x=>{const card=el('article','');const badge=el('small','Solicitud de cambio de vehículo');badge.className='pe-app-kind';card.append(badge,el('h3',x.name),el('p','Perfil · Aprobado'),el('p','Solicitud · Pendiente'),el('p',(R.vehicles[x.vehicle]||x.vehicle)+' · '+x.brand+' · '+(x.color||'Color pendiente')+' · '+(x.plate||'Sin placa')));for(const yes of [true,false]){const b=el('button',yes?'Aprobar cambio':'Rechazar cambio');b.type='button';b.className=yes?'approve':'reject';b.onclick=async()=>{if(busy)return;const reason=prompt('Motivo de la decisión');if(!reason||reason.trim().length<5)return;busy=true;b.disabled=true;try{const r=await db.rpc('pe_admin_vehicle_requests_qa',{p_user:x.user_id,p_approve:yes,p_reason:reason});if(r.error)status(r.error.message);else{status('Decisión registrada.');busy=false;await refresh();}}finally{busy=false;b.disabled=false;}};card.append(b);}return card;}));}$('applications').replaceChildren(...rows.map(a=>{if(a.kind==='merchant')return merchantCard(a);const requestState=a.status;a={...a,status:a.original_status};const c=el('article','');const type=el('small','Nueva solicitud · Repartidor');type.className='pe-app-kind';c.append(type);c.append(el('h2',a.name),el('p',R.vehicles[a.vehicle]||a.vehicle),el('p','Solicitud · '+({pending:'Pendiente',review:'En revisión',approved:'Aprobada',rejected:'Rechazada',suspended:'Suspendida'}[requestState]||requestState)),el('p','Perfil · '+({pending:'Pendiente',approved:'Aprobado',rejected:'Rechazado'}[a.status]||a.status)));if(R.needsPlate(a.vehicle))c.append(el('p','Placa: '+(a.plate||'Pendiente de completar')));if(a.observation)c.append(el('p','Observación: '+a.observation));const link=el('a','Ver ficha ›');link.className='pe-detail-link';link.href='entidades.html?kind=rider&id='+encodeURIComponent(a.id);c.append(link);const photo=el('button','Ver foto de perfil');photo.type='button';photo.onclick=async()=>{const r=await db.rpc('pe_admin_rider_photo_qa',{p_user:a.id});if(r.error||!r.data){status(r.error?.message||'No hay foto registrada.');return;}const signed=await db.storage.from('pe-profile-images').createSignedUrl(r.data,120);if(signed.error){status(signed.error.message);return;}const img=document.createElement('img');img.src=signed.data.signedUrl;img.alt='Foto del repartidor';img.style.cssText='width:100px;height:100px;object-fit:cover;border-radius:50%';photo.replaceWith(img);};c.append(photo);if(a.status==='pending'){c.append(evidenceButton('rider',a));reviewPanel(c,a,'rider');}else if(a.status==='approved')c.append(evidenceButton('rider',a),followupLink('rider',a));return c;}));PEAdminUI.pagination($('applications-pager'),Number(page.total),offset,50,refresh);if(!rows.length&&vehicles.hidden)status('No hay solicitudes para estos filtros.');
 for(const card of $('applications').children){
  const tools=Array.from(card.children).filter(x=>x.matches('button,a'));
  if(!tools.length)continue;
  const grid=el('div','');grid.className='pe-request-tools';
  tools[0].before(grid);grid.append(...tools);
 }
 }catch(e){if(generation!==seq)return;$('applications').replaceChildren();$('vehicle-requests').replaceChildren();$('applications-pager').replaceChildren();status(e.message);}}
function evidenceButton(kind,a){
 const b=el('button','Revisar documentos');b.type='button';b.onclick=()=>window.PEEvidence.open(kind,a);return b;
}
function merchantCard(a){
 const c=el('article',''),type=el('small','Nueva solicitud · Comercio');type.className='pe-app-kind';const labels={pending:'Pendiente',review:'En revisión',approved:'Aprobada',rejected:'Rechazada'};
 c.append(type,el('h2',a.name),el('p','Solicitud · '+(labels[a.status]||a.status)),el('small',PEAdminUI.date(a.created_at)),el('p',(a.contact||'Sin contacto')+(a.ruc?' · RUC: '+a.ruc:' · Documento en ficha')));
 const details=el('a','Ver ficha');details.className='pe-detail-link';details.href='entidades.html?kind=merchant&id='+encodeURIComponent(a.id);c.append(details);
 if(['pending','review'].includes(a.status)){c.append(evidenceButton('merchant',a));reviewPanel(c,a,'merchant');}else if(a.status==='approved')c.append(followupLink('merchant',a));
 return c;
}
const commerceChecks=[['identity','Identidad, titular y datos fiscales'],['municipal','Licencia municipal de funcionamiento'],['health','Autorización sanitaria revisada o no aplicable'],['location','Dirección y datos de contacto verificados']];
window.addEventListener('pe-documents-reviewed',()=>refresh());
function reviewPanel(card,a,kind){
 const rider=kind==='rider',contact=el('p','Consultando contacto…'),feedback=el('p',''),row=el('div',''),panel=el('div','');
 row.className='review-row';panel.className='review-check';panel.hidden=true;
 feedback.setAttribute('role','status');feedback.style.color='#9c310e';contact.style.overflowWrap='anywhere';
 card.append(contact,panel,feedback,row);
 function button(title,fn){const b=el('button',title);b.type='button';b.onclick=fn;row.append(b);return b;}
 let d,boxes=[],saved=false;
 const start=button('Iniciar revisión',async()=>{
  if(!d)return;
  panel.hidden=false;save.hidden=false;start.hidden=true;
  if(!rider&&a.status==='pending')await persist();
 });
 const save=button('Guardar revisión',persist);save.hidden=true;
 if(rider)button('Enviar observación',()=>openReview(a,true));
 const approve=button(rider?'Aprobar y habilitar repartidor':'Aprobar',()=>decide(true));approve.className='approve';
 const reject=button('Rechazar',()=>decide(false));reject.className='reject';
 const follow=button('Aprobar con seguimiento',()=>openFollowup(kind,a));
 function evaluate(){
  const missing=[...(d?.missing||[])];
  if(rider&&!['bike','motorcycle','car'].includes(a.vehicle))missing.push('vehículo no habilitado');
  if(rider&&R.needsPlate(a.vehicle)&&!a.plate)missing.push('placa');
  if(!boxes.length||boxes.some(b=>!b.checked))missing.push('completar los checks');
  if(!saved)missing.push('guardar revisión');
  approve.disabled=follow.disabled=missing.length>0;
  feedback.textContent=missing.length?'Pendiente: '+missing.join(' · '):'Requisitos verificados. Puedes aprobar.';
 }
 async function persist(){
  if(busy)return;busy=save.disabled=true;
  const values=Object.fromEntries(boxes.map(b=>[b.name,b.checked]));
  try{
   const res=rider?await db.rpc('pe_rider_review_check_qa',{p_user:a.id,p_checks:values}):await db.rpc('pe_review_pilot',{p_kind:kind,p_id:a.id,p_checks:values});
   if(res.error)throw res.error;
   saved=boxes.every(b=>b.checked===values[b.name]);evaluate();
  }catch(e){feedback.textContent=e.message;}finally{busy=save.disabled=false;}
 }
 async function decide(yes){
  if(busy)return;
  if(!yes&&!rider)return openMerchant(a,'reject','Rechazar');
  if(!confirm((yes?'¿Aprobar a ':'¿Rechazar a ')+a.name+'?'))return;
  busy=true;
  try{
   if(rider)await R.review(a.id,yes);
   else{const res=await db.rpc('pe_admin_merchant_review_qa',{p_id:a.id,p_action:'approve',p_reason:'Requisitos del comercio verificados'});if(res.error)throw res.error;}
  }catch(e){feedback.textContent=e.message;return;}finally{busy=false;}
  await refresh(0);status(a.name+(yes?' · Aprobado':' · Rechazado'));
 }
 start.disabled=approve.disabled=follow.disabled=true;
 db.rpc('pe_review_pilot',{p_kind:kind,p_id:a.id}).then(({data,error})=>{
  if(error){contact.textContent=error.message;return;}
  d=data;contact.textContent=[d.contact,d.email||'Falta correo',d.phone||'Falta celular',d.category,d.document,d.address].filter(Boolean).join(' · ');
  const fields=rider?checks.filter(([k])=>k==='safety'||(R.needsPlate(a.vehicle)&&k==='plate')):commerceChecks;
  for(const [key,label] of fields){
   const l=el('label',''),i=el('input','');i.type='checkbox';i.name=key;i.checked=d.checks?.[key]===true;
   i.onchange=()=>{saved=false;evaluate();};boxes.push(i);l.append(i,document.createTextNode(label));panel.append(l);
  }
  saved=Object.keys(d.checks||{}).length>0;
  if(saved||a.status==='review'||a.review_started_at)start.textContent='Continuar revisión';
  start.disabled=false;evaluate();
 });
}
function openMerchant(a,action,label){
 const dialog=document.createElement('dialog');dialog.className='pe-drilldown';const title=el('h2',label+' solicitud'),form=document.createElement('form'),l=el('label','Motivo'),input=document.createElement('textarea'),feedback=el('p',''),save=el('button','Confirmar'),cancel=el('button','Cancelar');
 input.required=true;input.minLength=5;input.maxLength=300;input.rows=3;save.className='primary wide';cancel.type='button';cancel.className='wide';cancel.onclick=()=>dialog.close();l.append(input);form.append(l,feedback,save,cancel);dialog.append(title,el('p',a.name),form);document.body.append(dialog);dialog.addEventListener('close',()=>dialog.remove(),{once:true});form.onsubmit=async e=>{e.preventDefault();if(busy)return;busy=true;save.disabled=true;cancel.disabled=true;try{const r=await db.rpc('pe_admin_merchant_review_qa',{p_id:a.id,p_action:action,p_reason:input.value.trim()});if(r.error)throw r.error;dialog.close();}catch(e){feedback.textContent=e.message;return;}finally{busy=false;save.disabled=false;cancel.disabled=false;}await refresh(0);};dialog.showModal();
}

function openFollowup(kind,a){
 const dialog=document.createElement('dialog');dialog.className='pe-drilldown';const form=el('form'),title=el('h2','Aprobar con seguimiento'),hint=el('p','Solo para material complementario u orientación adicional. No permite omitir documentos obligatorios, licencia, SOAT, identidad ni verificaciones vigentes.'),subject=el('label','Tipo de seguimiento'),topic=el('select');
 for(const [value,label] of [['material_complementario','Material complementario'],['orientacion_adicional','Orientación adicional']]){const o=el('option',label);o.value=value;topic.append(o);}subject.append(topic);
 const l=el('label','Observación no crítica'),note=el('textarea');note.required=true;note.minLength=5;note.maxLength=300;l.append(note);
 const confirmLabel=el('label'),check=el('input');check.type='checkbox';check.required=true;confirmLabel.append(check,document.createTextNode(' Confirmo que las verificaciones obligatorias están completas.'));
 const feedback=el('p',''),save=el('button','Aprobar y registrar seguimiento'),cancel=el('button','Cancelar');save.className='primary wide';cancel.type='button';cancel.className='wide';cancel.onclick=()=>dialog.close();
 form.append(subject,l,confirmLabel,feedback,save,cancel);dialog.append(title,el('p',a.name),hint,form);document.body.append(dialog);dialog.addEventListener('close',()=>dialog.remove(),{once:true});
 form.onsubmit=async e=>{e.preventDefault();if(busy)return;busy=true;save.disabled=true;cancel.disabled=true;try{const r=await db.rpc('pe_approve_with_followup_qa',{p_kind:kind,p_id:a.id,p_topic:topic.value,p_note:note.value.trim()});if(r.error)throw r.error;dialog.close();}catch(e){feedback.textContent=e.message;return;}finally{busy=false;save.disabled=false;cancel.disabled=false;}await refresh(0);};dialog.showModal();
}
function followupLink(kind,a){
 const b=el('button','Consultar seguimiento');b.type='button';b.onclick=async()=>{if(busy)return;busy=true;b.disabled=true;try{
  const r=await db.rpc('pe_review_followup_qa',{p_kind:kind,p_id:a.id});if(r.error)throw r.error;if(!r.data){status('No hay seguimiento complementario registrado.');return;}
  const d=document.createElement('dialog');d.className='pe-drilldown';d.append(el('h2','Seguimiento complementario'),el('p',r.data.note),el('small',r.data.resolved_at?'Resuelto':'Pendiente'));
  const close=el('button','Cerrar');close.type='button';close.onclick=()=>d.close();
  if(!r.data.resolved_at){const label=el('label','Motivo de resolución'),reason=el('textarea'),submit=el('button','Marcar resuelto'),feedback=el('p','');reason.required=true;reason.minLength=5;reason.maxLength=300;label.append(reason);submit.type='button';submit.className='primary wide';submit.onclick=async()=>{if(!reason.reportValidity()||busy)return;busy=true;submit.disabled=true;try{const done=await db.rpc('pe_review_followup_qa',{p_kind:kind,p_id:a.id,p_resolve:true,p_reason:reason.value.trim()});if(done.error)throw done.error;d.close();}catch(e){feedback.textContent=e.message;}finally{busy=false;submit.disabled=false;}};d.append(label,feedback,submit);}
  d.append(close);document.body.append(d);d.addEventListener('close',()=>d.remove(),{once:true});d.showModal();
 }catch(e){status(e.message);}finally{busy=false;b.disabled=false;}};return b;
}

let target=null,withNote=false;const checks=[['identity','Identidad revisada'],['background','Antecedentes revisados según política aplicable'],['safety','Orientación y seguridad vial'],['licence','Licencia de conducir vigente'],['soat','SOAT vigente'],['ownership','Tarjeta de propiedad o documento del vehículo'],['circulation','Permiso de circulación, si corresponde'],['plate','Placa cotejada']];async function openReview(a,note){if(busy)return;target=a;withNote=note;$('review-title').textContent=note?'Enviar observación':'Revisión documental';$('review-form').reset();$('review-feedback').textContent='';$('observation-label').hidden=!note;$('review-form').elements.note.required=note;$('review-checks').hidden=note;$('review-checks').replaceChildren();$('review-submit').textContent=note?'Enviar observación':'Guardar revisión';if(!note){const r=await db.rpc('pe_admin_entity_qa',{p_kind:'rider',p_id:a.id});if(r.error){status(r.error.message);return;}for(const [k,label] of checks.filter(([k])=>k==='safety'||(R.needsPlate(a.vehicle)&&k==='plate'))){const l=el('label',''),i=el('input','');i.type='checkbox';i.name=k;i.checked=r.data.info.checklist?.[k]===true;l.append(i,document.createTextNode(label));$('review-checks').append(l);} $('review-checks').append(el('p','Marca solo documentos comprobados manualmente. En QA no se valida contra registros oficiales; requisitos sujetos a normativa aplicable.'));}$('review-dialog').showModal();}
if($('review-dialog')){$('review-close').onclick=()=>$('review-dialog').close();$('review-form').onsubmit=async e=>{e.preventDefault();if(busy||!target)return;busy=true;$('review-submit').disabled=true;try{const args=withNote?{p_user:target.id,p_note:e.currentTarget.elements.note.value.trim()}:{p_user:target.id,p_checks:Object.fromEntries(Array.from($('review-checks').querySelectorAll('input')).map(i=>[i.name,i.checked]))};const r=await db.rpc(withNote?'pe_rider_review_stage_qa':'pe_rider_review_check_qa',args);if(r.error)throw Error(r.error.message);$('review-dialog').close();status('Revisión guardada.');}catch(e){$('review-feedback').textContent=e.message;}finally{busy=false;$('review-submit').disabled=false;await refresh();}};}
const form=$('login-form');if(form){form.onsubmit=async e=>{e.preventDefault();if(busy)return;busy=true;$('sign-in').disabled=true;const d=new FormData(form);try{const r=await db.auth.signInWithPassword({email:String(d.get('email')).trim(),password:String(d.get('password'))});if(r.error)throw Error('Correo o contraseña incorrectos.');await window.PEAdminMFA.verify({db,form,status});if(!await authorized()){await db.auth.signOut({scope:'local'});throw Error('Cuenta sin permiso administrativo.');}form.reset();location.replace('portal.html');}catch(e){await db.auth.signOut({scope:'local'});form.hidden=false;status(e.message);}finally{busy=false;$('sign-in').disabled=false;}};if((await db.auth.getSession()).data?.session){busy=true;$('sign-in').disabled=true;try{await window.PEAdminMFA.verify({db,form,status});if(await authorized())location.replace('portal.html');else throw Error('Cuenta sin permiso administrativo.');}catch(e){await db.auth.signOut({scope:'local'});form.hidden=false;status(e.message);}finally{busy=false;$('sign-in').disabled=false;}}}else{$('logout').onclick=async()=>{await db.auth.signOut({scope:'local'});location.replace('login.html');};$('refresh').onclick=()=>refresh(0);const q=new URLSearchParams(location.search),state=$('application-state'),kind=$('application-kind');if(Array.from(state.options).some(o=>o.value===q.get('state')))state.value=q.get('state');kind.value=['merchant','all'].includes(q.get('kind'))?q.get('kind'):'rider';
 $('requests-title').textContent=({merchant:'Solicitudes de comercios',rider:'Solicitudes de repartidores',all:'Solicitudes'})[kind.value];
 state.onchange=()=>refresh(0);if(!await authorized()){location.replace('login.html');return;}await refresh();}})();
