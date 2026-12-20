(function(root){
 'use strict';
 const key='pe_izipay_cart_pending_v1',uuid=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
 const client=()=>root.PEBackend.client(),$=id=>document.getElementById(id),panel=$('izi-payment'),verifyBtn=$('izi-verify'),payButton=$('confirm-order'),formHost=$('izi-form');
 let active=false,checking=false,locked=false,poll=null,tries=0;
 function note(t){$('order-feedback').textContent=t;}
 function read(){try{return JSON.parse(localStorage.getItem(key)||'null');}catch{return null;}}
 function save(p){localStorage.setItem(key,JSON.stringify(p));}
 function lock(on){locked=on;panel.hidden=!on;payButton.hidden=on; const clear=$('cart-clear');if(clear)clear.disabled=on;}
 async function invoke(body){
  const {data,error}=await client().functions.invoke('pe-izipay-qa',{body});
  if(error||data?.qa_only!==true)throw Error(error?.context?.status===503?'Integración del carrito QA deshabilitada.':'No hay una respuesta segura de Izipay. No repitas el pago.');
  return data;
 }
 function confirm(d,p){
  if(d?.state!=='confirmed'||!uuid.test(d.order_id||''))return false;
  clearTimeout(poll);formHost.replaceChildren();localStorage.removeItem(key);
  if(JSON.stringify(PE.cart)===p.basket){PE.cart=[];PE.saveCart();}
  PEOrders.clearAttempt();location.replace('seguimiento-pedido.html?order='+encodeURIComponent(d.order_id));return true;
 }
 function schedule(){
  clearTimeout(poll);if(tries++<20)poll=setTimeout(()=>void verify(),4000);
 }
 async function verify(){
  if(checking)return;
  const p=read();if(!p||!uuid.test(p.payload?.p_request||''))return;
  const u=await PEAddresses.user();if(u?.id!==p.uid)return;
  checking=true;
  try{
   const d=await invoke({action:'cart_status',...(uuid.test(p.reservation||'')?{reservation:p.reservation}:{requestId:p.payload.p_request})});
   if(d.state==='not_found'&&!p.reservation){localStorage.removeItem(key);PEOrders.clearAttempt();lock(false);note('No se inició un pago. Revisa el carrito y vuelve a intentarlo.');return;}
   if(!uuid.test(d.reservation||'')||(p.reservation&&d.reservation!==p.reservation))throw Error('La reserva no coincide.');
   if(!p.reservation){p.reservation=d.reservation;save(p);}
   if(confirm(d,p))return;
   if(d.expired){note('Reserva vencida sin confirmación. No repitas el pago; solicita revisión a soporte.');return;}
   note('Esperando la confirmación segura de Izipay. No repitas el pago.');schedule();
  }catch(e){note(e.message);schedule();}
  finally{checking=false;}
 }
 function script(src,attrs={}){
  return new Promise((ok,no)=>{const s=document.createElement('script');s.src=src;for(const [k,v] of Object.entries(attrs))s.setAttribute(k,v);s.onload=ok;s.onerror=no;document.head.append(s);});
 }
 async function loadForm(d,p){
  if(d.state!=='ready'||d.expired||typeof d.formToken!=='string'||!d.formToken||d.currency!=='PEN'||d.amount!==p.payload.p_expected||!/^\d{8}:testpublickey_/.test(d.publicKey))throw Error('El formulario no coincide con la reserva TEST. No repitas el pago.');
  const form=document.createElement('div');form.className='kr-smart-form';form.setAttribute('kr-form-token',d.formToken);formHost.replaceChildren(form);
  const base='https://static.micuentaweb.pe/static/js/krypton-client/V4.0/';
  if(root.KR)await root.KR.setFormConfig({formToken:d.formToken});
  else{
   await script(base+'stable/kr-payment-form.min.js',{'kr-public-key':d.publicKey});
   if(typeof root.KR?.onSubmit==='function')root.KR.onSubmit(()=>{note('Verificando el resultado con Izipay…');void verify();return false;});
   await script(base+'ext/neon.js');
  }
  note('Pago de prueba. Usa exclusivamente los datos ficticios oficiales de Izipay.');panel.scrollIntoView({block:'start',behavior:'smooth'});
  tries=0;schedule();
 }
 async function start(p){
  const d=await invoke({action:'cart_create',cart:p.payload});
  if(!uuid.test(d.reservation||''))throw Error('La reserva no fue confirmada. No repitas el pago.');
  p.reservation=d.reservation;save(p);
  if(confirm(d,p))return;
  lock(true);
  if(d.state==='ready')await loadForm(d,p);
  else {note('La operación quedó pendiente de revisión. No repitas el pago.');tries=0;schedule();}
 }
 async function pay(payload,uid,phone,choice){
  if(active||checking||locked){note('Consulta el pago pendiente antes de continuar.');return null;}
  active=true;
  try{
   let p=read();if(p?.uid===uid){
    const {p_request:old,...oldCart}=p.payload,{p_request:next,...newCart}=payload;
    if(JSON.stringify(oldCart)!==JSON.stringify(newCart))throw Error('Primero consulta tu pago anterior.');
   }else{p={uid,payload,basket:JSON.stringify(PE.cart)};save(p);}
   if(phone){const r=await client().rpc('pe_delivery_contact_pilot',{p_request:p.payload.p_request,p_phone:phone});if(r.error)throw Error('No se pudo guardar el contacto de entrega.');}
   lock(true);await start(p);return null;
  }catch(e){note(e.message);lock(!!read()&&read().uid===uid);if(read()?.uid===uid)void verify();return null;}
  finally{active=false;}
 }
 verifyBtn.onclick=()=>{tries=0;void verify();};
 $('izi-reopen').onclick=async()=>{if(active||checking)return;const p=read();const u=await PEAddresses.user();if(!p||u?.id!==p.uid)return;active=true;try{await start(p);}catch(e){note(e.message);}finally{active=false;}};
 async function resume(){const p=read();if(!p)return;const u=await PEAddresses.user();if(u?.id!==p.uid)return;lock(true);note('Consulta el estado de tu pago de prueba antes de continuar.');await verify();}
 root.PECheckout=Object.freeze({pay,busy:()=>active||checking||locked,verify});
 document.addEventListener('visibilitychange',()=>{if(!document.hidden)void verify();});
 void resume().catch(()=>note('Inicia sesión para consultar el pago pendiente.'));
})(window);
