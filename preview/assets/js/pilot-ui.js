(()=>{
 const paths={
  approved:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M7 12l3 3 7-7',
  accepted:'M5 2h10l4 4v16H5zM14 2v6h5M8 14l3 3 5-6',
  sent:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M12 6v6l4 2',
  observed:'M12 3 1 21h22zM12 9v5m0 3v.4',
  request:'M5 2h10l4 4v16H5zM14 2v6h5M8 14h8m-4-4v8',
  requested:'M5 2h10l4 4v16H5zM14 2v6h5M8 12h8m-8 4h6',
  rejected:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M8 8l8 8m0-8-8 8'
 };
 function icon(state){
  const i=document.createElement('span');i.className='pe-symbol '+state;
  i.innerHTML='<svg aria-hidden="true" viewBox="0 0 24 24"><path d="'+(paths[state]||paths.requested)+'"/></svg>';return i;
 }
 function notice(n,read){
  const [label,raw,...reason]=n.message.split(' · '),doc=raw?.split('. Consulta')[0]||'documento';
  let [s,t,b]=/solicitud fue aprobada/i.test(label)?['approved','¡Tu solicitud fue aprobada!','Ya puedes conectarte y recibir solicitudes de delivery.']:
   /rechazada/i.test(label)?['rejected','Solicitud rechazada',reason.join(' · ')||'Consulta el estado de tu solicitud.']:
   /Documento aceptado/i.test(label)?['accepted',doc+' · Aceptado','Validamos tu documento.']:
   /Corrige el documento/i.test(label)?['observed','Corrige tu documento · '+doc,reason.join(' · ')||'Adjunta una nueva foto.']:
   /Documento solicitado/i.test(label)?['request','Documento solicitado · '+doc,reason.join(' · ')||'Adjunta una foto legible.']:
   /Documento en revisión/i.test(label)?['sent',doc+' en revisión','Recibimos tu fotografía.']:
   ['observed','Actualización de tu solicitud',n.message];
  const a=document.createElement('article');a.className='pe-alert '+s+(n.read_at?' read':'');
  const body=document.createElement('div');a.append(icon(s),body);
  for(const [tag,txt] of [['strong',t],['p',b],['small',new Date(n.created_at).toLocaleString('es-PE',{timeZone:'America/Lima'})]]){
   const e=document.createElement(tag);e.textContent=txt;body.append(e);
  }
  if(!n.read_at){const btn=document.createElement('button');btn.type='button';btn.textContent='Marcar como leída';btn.onclick=()=>read(n.id);body.append(btn);}
  return a;
 }
 function minimum(cents){
  document.getElementById('pe-min')?.remove();if(cents>=2000||cents<=0)return;
  const el=document.createElement('div');el.id='pe-min';el.setAttribute('role','status');
  el.append(icon('observed'),'El pedido mínimo es de S/ 20.00. Te faltan S/ '+((2000-cents)/100).toFixed(2)+'.');
  document.body.append(el);setTimeout(()=>el.remove(),3700);
 }
 window.PEPilot={icon,notice,minimum};
})();
