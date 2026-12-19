(function(root){
 'use strict';
 const key='pe_mp_pending_v1';
 const cached=()=>{try{return JSON.parse(localStorage.getItem(key)||'null');}catch{return null;}};
 const client=()=>root.PEBackend.client();
 let checking=false,opened=false;
 function info(value){document.getElementById('order-feedback').textContent=value;}
 async function invoke(body){
  const {data,error}=await client().functions.invoke('pe-checkout-qa',{body});
  if(error){
   const reason=await error.context?.json?.().catch(()=>null);
   const messages={native_disabled:'Pago con tarjeta en pruebas no disponible.',tester_required:'Usa la cuenta de cliente autorizada para la prueba.',requote:'Actualiza el carrito. Revisa disponibilidad, modalidad, horario y precio.',provider_unavailable:'Mercado Pago no pudo iniciar el pago. Vuelve a consultar.',review:'Pago en revisión. No vuelvas a pagar.',order_mismatch:'No coincide la orden con el pago. Contacta a soporte.'};
   if(messages[reason?.state])throw Error(messages[reason.state]);
  }
  if(error||!data?.qa_only)throw Error('No se pudo verificar la operación. Revisa tu pedido antes de reintentar.');
  return data;
 }
 function confirm(data,p){
  if(data.state!=='confirmed'||!data.order_id)return false;
  localStorage.removeItem(key);
  if(JSON.stringify(PE.cart)===p.basket){PE.cart=[];PE.saveCart();}
  PEOrders.clearAttempt();
  location.assign('seguimiento-pedido.html?order='+encodeURIComponent(data.order_id));return true;
 }
 async function verify(){
  const p=cached();if(!p||checking||document.hidden)return;
  checking=true;
  try{
   const user=await PEAddresses.user();if(user?.id!==p.uid)return;
   const panel=document.getElementById('mp-payment');panel.hidden=false;
   const data=await invoke({action:'verify',reservation:p.id});
   if(confirm(data,p))return;
   if(data.state==='expired'){
    info('La orden venció. Si pagaste, contacta a soporte antes de repetir el pago.');
    localStorage.removeItem(key);PEOrders.clearAttempt();panel.hidden=true;return;
   }
   info('Pago pendiente.');
  }catch{info('No pudimos confirmar el pago. Consulta de nuevo antes de pagar otra vez.');}
  finally{checking=false;}
 }
 async function pay(payload,uid,phone){
  if(opened||checking)return null;
  opened=true;
  try{
   const pending=cached();
   const basket=JSON.stringify(PE.cart);
   if(pending?.uid===uid&&pending.basket!==basket)throw Error('Consulta primero el pago anterior.');
   const context=JSON.stringify([payload.p_business,payload.p_address,payload.p_expected,payload.p_lines]);
   if(pending?.uid===uid&&pending.context!==context)throw Error('Consulta primero el pago anterior antes de cambiar la dirección o el importe.');
   const request=pending?.uid===uid?pending.request:payload.p_request;
   if(phone){
    const stored=await client().rpc('pe_delivery_contact_pilot',{p_request:request,p_phone:phone});
    if(stored.error)throw Error(stored.error.message);
   }
   const cap=root.Capacitor;
   const native=cap?.getPlatform?.()==='android' && cap.isPluginAvailable?.('PachaCard');
   const data=await invoke({...payload,p_request:request,action:'checkout',native_card:!!native});
   if(data.state==='confirmed'&&data.order_id){
    localStorage.removeItem(key);
    if(JSON.stringify(PE.cart)!==basket){
     PEOrders.clearAttempt();
     location.assign('seguimiento-pedido.html?order='+encodeURIComponent(data.order_id));
     return null;
    }
    return data.order_id;
   }
   if(!data.reservation)throw Error('Consulta el resultado del pago antes de reintentar.');
   const record={uid,id:data.reservation,basket,request,context};
   localStorage.setItem(key,JSON.stringify(record));
   document.getElementById('mp-payment').hidden=false;
   if(data.state==='card_unavailable'||(native&&data.state==='ready')){
    info('No pudimos abrir el pago con tarjeta. Consulta el estado antes de reintentar.');return null;
   }
   if(data.state==='card_ready'){
    if(!native||data.total_cents!==payload.p_expected||!/^ORDTST[A-Z0-9]{10,58}$/.test(data.provider_id)||!data.client_token)
     throw Error('No se pudo validar la orden de prueba.');
    info('Pago con tarjeta · S/ '+(data.total_cents/100).toFixed(2));
    let result;
    try{
     result=await cap.Plugins.PachaCard.pay({orderId:data.provider_id,publicKey:data.public_key,clientToken:data.client_token});
    }catch{result={state:'error'};}
    // The SDK result is never proof of settlement.
    await verify();
    if(cached()?.id===data.reservation && document.getElementById('order-feedback').textContent==='Pago pendiente.'){
     if(result?.state==='cancelled')info('Cerraste el pago. Conservamos tu carrito.');
     if(result?.state==='error')info('No se confirmó el pago. Consulta su estado antes de volver a pagar.');
    }
    return null;
   }
   if(data.state!=='ready'){await verify();return null;}
   const url=new URL(data.url);
   if(url.username||url.password||url.hash||url.searchParams.getAll('order_id').length!==1||url.origin!=='https://www.mercadopago.com.pe'||url.pathname!=='/checkout/v1/redirect'||
     !/^ORDTST[A-Z0-9]+$/.test(url.searchParams.get('order_id'))||!url.searchParams.get('pref_id'))throw Error('Enlace de prueba inválido');
   info('Pago pendiente.');
   if(root.Capacitor?.isNativePlatform?.())await root.Capacitor.Plugins.SocialAuth.openCheckout({url:url.href});
   else location.assign(url.href);
   return null;
  }finally{opened=false;}
 }
 root.PECheckout={pay,verify};
 document.getElementById('mp-verify').onclick=verify;
 root.addEventListener('pageshow',verify);
 document.addEventListener('visibilitychange',verify);
})(window);
