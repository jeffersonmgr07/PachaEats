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
   const messages={yape_unavailable:'Mercado Pago no pudo iniciar la simulación de Yape. No se realizó un cobro.',native_disabled:'Pago con tarjeta en pruebas no disponible.',tester_required:'Usa la cuenta de cliente autorizada para la prueba.',requote:'Actualiza el carrito. Revisa disponibilidad, modalidad, horario y precio.',provider_unavailable:'Mercado Pago no pudo iniciar el pago. Vuelve a consultar.',review:'Pago en revisión. No vuelvas a pagar.',order_mismatch:'No coincide la orden con el pago. Contacta a soporte.'};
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
 const cardOnly=!!document.querySelector?.('meta[name="pe-card-only"]');
 const panel=document.getElementById('mp-payment'),retry=document.getElementById('mp-verify');
 const button=document.getElementById('confirm-order');
 let timer,attempt=0,locked=false,resumed=false;
 function lock(active){
  locked=active;
  if(button?.style)button.style.display=active?'none':'';
  panel.hidden=true;
 }
 function later(){
  if(attempt>=12){
   panel.hidden=false;retry.textContent='Verificar de nuevo';return;
  }
  if(!root.setTimeout||document.hidden)return;
  root.clearTimeout(timer);
  timer=root.setTimeout(()=>verify(),[3000,5000,10000,15000][Math.min(attempt++,3)]);
 }
 function state(data,p){
  if(confirm(data,p)){lock(true);return;}
  const terminal={expired:'La orden venció.',declined:'Mercado Pago rechazó el pago.',cancelled:'El pago fue cancelado.'};
  if(Object.prototype.hasOwnProperty.call(terminal,data.state)){
   attempt=0;
   if(data.reason==='high_risk')terminal.declined='Mercado Pago rechazó la tarjeta de prueba por seguridad. No se cobró ni se envió el pedido.';
   if(button)button.textContent='Volver a elegir medio de pago';
   localStorage.removeItem(key);PEOrders.clearAttempt();lock(false);
   info(terminal[data.state]+' Conservamos tu carrito.');return;
  }
  if(data.state==='unpaid'){
   lock(false);
   localStorage.removeItem(key);PEOrders.clearAttempt();
   info('El pago no se inició. Puedes volver a abrir el formulario.');return;
  }
  lock(true);
  const messages={processing:'Mercado Pago sigue procesando el pago. No lo repitas.',late_credit:'Pago acreditado fuera de plazo. Contacta a soporte antes de pedir nuevamente.',expired_pending:'La reserva venció sin un resultado definitivo. No repitas el pago. Contacta a soporte.',unconfirmed:'Pago sin confirmar. No repitas el pago.'};
  info(messages[data.reason]||'Verificando el pago. No lo repitas.');
  if(data.reason==='late_credit'||data.reason==='expired_pending')attempt=12;
  later();
 }
 async function verify(allowResume=false){
  if(checking||document.hidden)return;
  let p=cached();
  if(!p&&!(cardOnly&&allowResume===true&&!resumed))return;
  checking=true;root.clearTimeout?.(timer);
  try{
   const user=await PEAddresses.user();
   if(!user?.id){
    if(p){lock(false);info('Inicia sesión como cliente para recuperar el pago.');}
    return;
   }
   if(p?.uid!==user.id)p=null;
   if(p)resumed=true;
   if(!p){
    if(!cardOnly||resumed||allowResume!==true)return;
    const data=await invoke({action:'resume'});
    resumed=true;
    if(!data.reservation){if(data.state==='none')info('');return;}
    p={uid:user.id,id:data.reservation,recovered:true};
    localStorage.setItem(key,JSON.stringify(p));state(data,p);return;
   }
   lock(true);
   const data=await invoke({action:'verify',reservation:p.id});
   if(cached()?.id===p.id)state(data,p);
  }catch(e){
   if(!p){info(e.message);return;}
   lock(true);info('No se pudo verificar el pago. No vuelvas a pagar.');panel.hidden=false;
   retry.textContent='Reintentar verificación';later();
  }finally{checking=false;}
 }
 async function pay(payload,uid,phone,choice='card'){
  if(opened||checking||locked){info('Verificando el pago automáticamente…');return null;}
  if(cardOnly&&!resumed&&!cached()){
   await verify(true);
   if(locked||!resumed)return null;
  }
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
   if(cardOnly&&!native)throw Error('El módulo de tarjeta no se inició. Cierra y abre Pacha Eats Pagos 4.');
   const data=await invoke({...payload,p_request:request,action:'checkout',native_card:!!native,yape_test:!!native&&choice==='yape_test'});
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
   panel.hidden=true;attempt=0;
   if(data.state==='card_unavailable'||(native&&data.state==='ready')){
    await verify();return null;
   }
   if(data.state==='card_ready'){
    if(choice==='yape_test')throw Error('Yape no está disponible para este intento.');
    if(!native||data.total_cents!==payload.p_expected||!/^ORDTST[A-Z0-9]{10,58}$/.test(data.provider_id)||!data.client_token)
     throw Error('No se pudo validar la orden de prueba.');
    info('Pago con tarjeta · S/ '+(data.total_cents/100).toFixed(2));
    
    try{
     await cap.Plugins.PachaCard.pay({orderId:data.provider_id,publicKey:data.public_key,clientToken:data.client_token});
    }catch{info('No se pudo abrir la tarjeta. Verificando el pago…');}
    await verify();
    return null;
   }
   if(data.state!=='ready'){state(data,record);return null;}
   const url=new URL(data.url);
   if(url.username||url.password||url.hash||url.searchParams.getAll('order_id').length!==1||url.origin!=='https://www.mercadopago.com.pe'||url.pathname!=='/checkout/v1/redirect'||
     !/^ORDTST[A-Z0-9]+$/.test(url.searchParams.get('order_id'))||!url.searchParams.get('pref_id'))throw Error('Enlace de prueba inválido');
   info('Pago pendiente.');
   if(root.Capacitor?.isNativePlatform?.())await root.Capacitor.Plugins.SocialAuth.openCheckout({url:url.href});
   else location.assign(url.href);
   return null;
  }finally{opened=false;}
 }
 root.PECheckout={pay,verify,busy:()=>locked||checking||opened};
 if(cardOnly){
  if(button)button.textContent='Elegir pago · QA 4';
 }

 retry.onclick=()=>{attempt=0;return verify();};
 const resume=()=>{if(!opened&&!document.hidden){attempt=0;verify(true);}};
 root.addEventListener('pageshow',resume);
 root.addEventListener('online',resume);
 root.addEventListener('focus',resume);
 document.addEventListener('visibilitychange',resume);
})(window);


