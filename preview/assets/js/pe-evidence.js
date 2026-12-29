(function(root){
'use strict';
const states={rejected:'Rechazado',requested:'Pendiente',sent:'En revisión',observed:'Por corregir',accepted:'Aceptado'};
function actions(state,admin,open){
 if(!open)return [];
 if(admin)return state==='sent'?['view','accept','observe']:[];
 return ['requested','observed'].includes(state)?['upload']:[];
}
async function compress(file){
 if(!file||!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size>10*1024*1024)throw Error('Selecciona una foto JPG, PNG o WebP de hasta 10 MB.');
 const bitmap=await createImageBitmap(file);
 try{
  const canvas=document.createElement('canvas'),ctx=canvas.getContext('2d');
  for(const size of [1800,1500,1200,1000]){
   const scale=Math.min(1,size/Math.max(bitmap.width,bitmap.height));
   canvas.width=Math.max(1,Math.round(bitmap.width*scale));canvas.height=Math.max(1,Math.round(bitmap.height*scale));
   ctx.fillStyle='#fff';ctx.fillRect(0,0,canvas.width,canvas.height);ctx.drawImage(bitmap,0,0,canvas.width,canvas.height);
   const data=canvas.toDataURL('image/jpeg',.84).split(',')[1];
   if(data&&data.length<=699048)return data;
  }
  throw Error('La foto es demasiado grande. Recórtala y vuelve a intentarlo.');
 }finally{bitmap.close();}
}
if(typeof module!=='undefined'&&module.exports){module.exports={actions,compress};return;}
function el(tag,text){const n=document.createElement(tag);if(text!==undefined)n.textContent=text;return n;}
function button(label,fn){const b=el('button',label);b.type='button';b.onclick=fn;return b;}
function mount(host,kind,target){
 const admin=!!target,db=root.PEBackend.client(),list=el('div'),status=el('p'),refresh=button('Actualizar documentos',()=>run());
 status.setAttribute('role','status');host.classList.add('pe-evidence');
 host.append(el('h2','Documentos'),el('small','No subas documentos reales ni imágenes con datos personales en esta sección.'),status,list,refresh);
 let busy=false,alive=true;
 async function run(action='list',params={},onView){
  if(!alive||busy)return;
  busy=true;status.textContent='Procesando…';host.setAttribute('aria-busy','true');
  try{
   const r=await db.rpc('pe_evidence_qa',{p_kind:kind,p_target:target,p_action:action,...params});
   if(!alive)return;
   if(r.error)throw Error(r.error.code==='PGRST202'?'La revisión documental aún no está disponible.':r.error.message);
   if(action==='view'){onView(r.data.image);status.textContent='';}
   else{render(r.data);status.textContent=action==='list'?'':'Cambio guardado.';}
  }catch(e){status.textContent=e.message||'No se pudo completar la operación.';}
  finally{busy=false;host.removeAttribute('aria-busy');}
 }
 function instruction(parent,label,submit){
  const form=el('form'),l=el('label','Indicación para el solicitante'),note=el('textarea'),save=el('button',label);
  note.required=true;note.minLength=5;note.maxLength=200;note.rows=2;note.placeholder='Indica qué debe verse en la foto';l.append(note);
  save.type='submit';form.append(l,save);form.onsubmit=e=>{e.preventDefault();if(note.value.trim().length<5){status.textContent='Escribe una indicación de al menos cinco caracteres.';return;}submit(note.value.trim());};parent.append(form);
 }
 function render({items,options,open}){
  list.replaceChildren();
  if(!items.length)list.append(el('p','Sin documentos solicitados.'));
  for(const d of items){
   const row=el('section'),args={p_subject:d.subject,p_revision:d.revision};
   if(kind==='rider'){
    row.className='pe-doc';const badge=el('span',states[d.state]);badge.className='pe-badge '+d.state;badge.prepend(PEPilot.icon(d.state));
    row.append(el('strong',d.subject),badge,el('small',['Identidad','Licencia de conducir','SOAT'].includes(d.subject)?'Obligatorio':'Adicional'));
    if(d.note)row.append(el('p',d.note));
   }else{row.append(el('strong',d.subject),el('small',states[d.state]));if(d.note)row.append(el('p',d.note));}
   const available=actions(d.state,admin,open);
   if(available.includes('upload')){
    const file=el('input'),preview=el('img'),send=button('Enviar foto',()=>run('upload',{...args,p_image:preview.src.split(',')[1]}));
    file.type='file';file.accept='image/jpeg,image/png,image/webp';file.setAttribute('aria-label','Foto de '+d.subject);
    preview.alt='Vista previa';preview.hidden=send.disabled=true;
    file.onchange=async()=>{if(busy)return;file.disabled=true;send.disabled=preview.hidden=true;preview.removeAttribute('src');
     try{const data=await compress(file.files[0]);if(!alive)return;preview.src='data:image/jpeg;base64,'+data;preview.hidden=send.disabled=false;status.textContent='Revisa que la imagen sea legible antes de enviarla.';}
     catch(e){status.textContent=e.message;file.value='';}finally{file.disabled=false;}};
    if(kind==='rider'){
     const label=el('label',d.state==='observed'?'Corregir foto':'Elegir foto');label.className='pe-upload';file.className='pe-file';label.append(file);row.append(label,preview,send);
    }else row.append(file,preview,send);
   }
   if(available.includes('view')){
    const view=button('Revisar imagen',()=>run('view',args,data=>{
     const img=el('img');img.alt=d.subject;img.onload=()=>{if(!alive||!row.isConnected)return;
      const accept=button('Aceptar documento',()=>run('accept',args));accept.className='primary';row.append(accept);
      instruction(row,'Solicitar corrección',note=>run('observe',{...args,p_note:note}));};
     img.onerror=()=>{img.remove();row.append(el('p','Imagen ilegible. Solicita otra foto.'));instruction(row,'Solicitar corrección',note=>run('observe',{...args,p_note:note}));};
     view.replaceWith(img);img.src='data:image/jpeg;base64,'+data;
    }));row.append(view);
   }
   list.append(row);
  }
  if(admin&&open){
   const remaining=options.filter(x=>!items.some(d=>d.subject===x));
   if(remaining.length){
    const label=el('label','Solicitar documento'),select=el('select');
    for(const name of remaining)select.append(el('option',name));label.append(select);list.append(label);
    instruction(list,'Solicitar documento',note=>run('request',{p_note:note,p_subject:select.value}));
   }
  }
 }
 function clear(){alive=false;list.replaceChildren();}
 window.addEventListener('pagehide',clear,{once:true});run();
 return ()=>{window.removeEventListener('pagehide',clear);clear();};
}
root.PEEvidence={compress,open(kind,a){
 const dialog=el('dialog'),host=el('div'),close=button('Cerrar',()=>dialog.close());dialog.className='pe-evidence-dialog';
 if(kind==='rider'){
  dialog.classList.add('pe-doc-dialog');const head=el('div');head.className='pe-doc-head';
  close.textContent='×';close.setAttribute('aria-label','Cerrar');
  head.append(el('h2',a.name),close);dialog.append(head,host);
  const size=()=>{dialog.style.maxHeight=Math.max(120,(window.visualViewport?.height||innerHeight)-32)+'px';dialog.style.top=((window.visualViewport?.offsetTop||0)+12)+'px';dialog.querySelector('textarea:focus')?.scrollIntoView({block:'center'});};
  window.visualViewport?.addEventListener('resize',size);dialog.addEventListener('close',()=>window.visualViewport?.removeEventListener('resize',size),{once:true});size();
 }else dialog.append(close,el('h2',a.name),host);document.body.append(dialog);const clear=mount(host,kind,a.id);
 dialog.onclose=()=>{clear();dialog.remove();window.dispatchEvent(new Event('pe-documents-reviewed'));};dialog.showModal();
}};
const panel=document.getElementById('evidence-panel');
if(panel){
 mount(panel,document.body.dataset.audience,null);
 window.addEventListener('pageshow',e=>{if(e.persisted)location.reload();});
}
})(typeof window==='undefined'?globalThis:window);
