(function(root){
 'use strict';
 function target(role,o){
  const pickup=o.pickup_local===true||o.address?.service==='pickup';
  const before=['accepted','preparing','ready'].includes(o.status);
  if(role==='rider')return pickup?null:before?'merchant':o.status==='on_the_way'?'customer':null;
  if(role==='merchant'&&o.status==='ready')return pickup?'customer':o.fulfillment==='platform'&&o.rider_assigned?'rider':null;
  if(role==='customer')return pickup&&before?'merchant':!pickup&&o.fulfillment==='platform'&&o.status==='on_the_way'?'rider':null;
  return null;
 }
 function destination(mode,number,code){
  if(!/^\+[1-9]\d{6,14}$/.test(number)||!/^PE-[0-9A-F]{8}$/.test(code))throw Error('Contacto no disponible');
  if(mode==='call')return 'tel:'+number;
  if(mode!=='whatsapp')throw Error('Acción no disponible');
  return 'https://wa.me/'+number.slice(1)+'?text='+encodeURIComponent('Hola, te escribo por el pedido '+code+' de Pacha Eats.');
 }
 if(typeof module!=='undefined'&&module.exports){module.exports={target,destination};return;}
 const node=(tag,text)=>{const el=document.createElement(tag);el.textContent=text;return el;};
 async function attach(parent,o,role){
  const recipient=target(role,o);
  if(!recipient)return;
  const read=async reveal=>{
   const {data,error}=await root.PEBackend.client().rpc('pe_active_contact',{p_order:o.id,p_target:recipient,p_reveal:reveal});
   if(error||!data)throw Error();
   return data;
  };
  const box=node('section','');box.className='pe-contact-actions';box.hidden=true;parent.append(box);
  try{
   const info=await read(false);
   if(!box.isConnected||document.hidden)return;
   const label={customer:'Cliente',merchant:'Local',rider:'Repartidor'}[recipient];
   box.append(node('strong',[label,info.name].filter(Boolean).join(' · ')));
   if(info.vehicle){
    const vehicle={bike:'Bicicleta',car:'Automóvil',motorcycle:'Motocicleta'}[info.vehicle];
    box.append(node('small',[vehicle,info.brand,info.color,info.plate].filter(Boolean).join(' · ')));
   }
   const actions=node('div',''),feedback=node('small','');feedback.setAttribute('role','status');
   let pending=false;
   for(const [mode,title] of [['call','Llamar'],['whatsapp','WhatsApp']]){
    const button=node('button',title);button.type='button';
    button.onclick=async()=>{
     if(pending)return;
     pending=true;feedback.textContent='';
     try{
      const live=await read(true);
      if(!box.isConnected||document.hidden)return;
      const url=destination(mode,live.phone,live.code);
      if(root.Capacitor?.isNativePlatform?.()){
       await root.Capacitor.Plugins.SocialAuth.contactCustomer({mode,number:live.phone,code:live.code});
      }else root.location.href=url;
     }catch{box.replaceChildren(node('small','Contacto no disponible. Actualiza el pedido.'));}
     finally{pending=false;}
    };
    actions.append(button);
   }
   box.append(actions,feedback);box.hidden=false;
  }catch{box.remove();}
 }
 document.addEventListener('visibilitychange',()=>{if(document.hidden)document.querySelectorAll('.pe-contact-actions').forEach(el=>el.remove());});
 root.PEActiveContact={attach};
})(typeof window==='undefined'?globalThis:window);
