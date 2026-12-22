(()=>{
 const cart={value:''}, host=document.getElementById('delivery-card');
 const rpc=async(id,tel=null)=>{
  const r=await PEBackend.client().rpc('pe_order_contact_pilot',{p_order:id,p_phone:tel});
  if(r.error)throw Error('No se pudo actualizar el contacto. Revisa el estado de tu pedido.');
  return r.data;
 };
 function edit(model=cart,id=null){
  const d=document.createElement('dialog');d.className='pe-tel-dialog';
  d.innerHTML='<form><strong>Contacto para la entrega</strong><label>País<select name="code"></select></label><label>Celular<input type="tel" required maxlength="24" name="mobile"></label><small role="alert"></small><div><button type="button">Cancelar</button><button type="submit">Guardar</button></div></form>';
  const f=d.querySelector('form'),{code,mobile}=f.elements;
  const country=window.libphonenumber?.parsePhoneNumberFromString(model.value)?.country||'PE';
  PEWhatsApp.setup(code,mobile,country,model.value);
  const save=d.querySelector('[type=submit]');
  d.querySelector('button').onclick=()=>d.close();
  d.onclose=()=>d.remove();
  f.onsubmit=async e=>{
   e.preventDefault();if(save.disabled)return;save.disabled=true;
   try{
    const tel=PEWhatsApp.number(mobile.value,code.value);
    model.value=id?await rpc(id,tel):tel;
    if(id)document.querySelectorAll('[data-contact-id]').forEach(x=>{if(x.dataset.contactId===id)render(x,model,id)});
    else show();
    d.close();
   }catch(err){d.querySelector('small').textContent=err.message;}finally{save.disabled=false;}
  };
  document.body.append(d);d.showModal();
 }
 function render(box,model,id){
  box.classList.add('pe-tel');
  box.innerHTML='<strong>Contacto para la entrega</strong><p>El repartidor se comunicará contigo al número registrado.</p><span><svg viewBox="0 0 24 24"><path d="M5 3h4l2 5-3 2q2 4 6 6l2-3 5 2v4q0 2-3 2C10 20 4 14 3 6q0-3 2-3Z"/></svg><b></b></span><button type="button"><svg viewBox="0 0 24 24"><path d="M4 16 17 3l4 4L8 20l-5 1zM14 6l4 4"/></svg>Cambiar número solo para este pedido</button>';
  box.querySelector('b').textContent=model.value?.replace(/^([+]51)(\d{3})(\d{3})(\d{3})$/,'$1 $2 $3 $4')||'Agregar número';
  box.querySelector('button').onclick=()=>edit(model,id);
 }
 function show(){host.hidden=false;render(host,cart,null);}
 async function order(parent,id){
  const box=document.createElement('div');box.dataset.contactId=id;parent.append(box);
  try{render(box,{value:await rpc(id)},id);}catch{box.textContent='Contacto no disponible.';}
 }
 window.PEContact={cart,show,order,edit};
})();
