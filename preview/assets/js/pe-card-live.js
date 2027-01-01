(function(){
'use strict';
const yape=window.PECheckout;
const key=u=>'pe.card.live.'+u;
const note=t=>document.getElementById('order-feedback').textContent=t;
let locked=false, panel=null;
async function api(body){
 const {data,error}=await PEBackend.client().functions.invoke('pe-izipay-live',{body});
 if(error||!data)throw Error('No pudimos consultar la tarjeta. Revisa Mis pedidos antes de pagar.');
 return data;
}
function choose(cents){
 note('');
 const d=document.createElement('dialog');
 d.className='pe-pay-choice';
 d.setAttribute('aria-labelledby','pe-pay-title');
 d.innerHTML=`<form method="dialog">
  <h2 id="pe-pay-title">¿Cómo quieres pagar?</h2>
  <strong class="pe-pay-total">Total S/ ${(cents/100).toFixed(2)}</strong>
  <div class="pe-pay-options">
   <button value="card"><svg aria-hidden="true" width="46" height="42" viewBox="0 0 48 42">
    <rect x="8" y="6" width="36" height="24" rx="5" fill="#ffb198" transform="rotate(12 26 18)"/>
    <rect x="3" y="12" width="37" height="25" rx="5" fill="#d62210"/>
    <path d="M3 20h37" stroke="#85190f" stroke-width="5"/>
    <path d="M9 30h10m4 0h4" stroke="white" stroke-width="3" stroke-linecap="round"/>
   </svg>Tarjeta</button>
   <button value="yape"><img src="assets/img/logos/yape-pago.png" alt="" width="42" height="42">Yape</button>
  </div>
  <button value="cancel">Cancelar</button>
 </form>`;
 document.body.append(d);
 return new Promise(resolve=>{d.onclose=()=>{d.remove();resolve(d.returnValue)};d.showModal()});
}
async function status(u,request){
 const result=await api({action:'status',account:u,request});
 if(result.request!==request)throw Error('Revisa la sesión del pago.');
 if(result.state==='declined'||(result.state==='confirmed'&&result.order)){
  if(localStorage.getItem(key(u))===request)localStorage.removeItem(key(u));
  if(panel?.dataset.request===request&&panel.dataset.account===u){panel.remove();panel=null;}
  if(result.state==='declined'){window.PEStats?.issue?.('card_declined_or_expired');
   window.PEOrders?.clearAttempt();
   note('');
   return {state:'expired'};
  }
  window.PEStats?.confirmed?.(result.order,'card');
  return result;
 }
 return {state:result.state==='review'?'review':'pending'};
}
async function recover(u){
 if(locked||!u)return null;
 const request=localStorage.getItem(key(u));
 if(!request)return yape.recover(u);
 locked=true;
 try{return await status(u,request)}catch{return {state:'offline'}}finally{locked=false}
}
function script(src,attrs={}){
 return new Promise((ok,no)=>{
  const el=document.createElement('script');el.src=src;
  for(const [k,v] of Object.entries(attrs))el.setAttribute(k,v);
  el.onload=ok;el.onerror=no;document.head.append(el);
 });
}
async function show(u,request,data){
 if(panel&&(panel.dataset.account!==u||panel.dataset.request!==request)){
  panel.remove();panel=null;
 }
 if(!panel){
  const host=document.createElement('section');
  host.className='pe-card-screen';host.setAttribute('data-pe-native-controls','');
  host.dataset.request=request;host.dataset.account=u;
  host.innerHTML='<div class="pe-card-box"><h2>Pago con tarjeta</h2><p class="pe-pay-total">Total S/ '+(data.amount/100).toFixed(2)+'</p><div class="pe-kr-center"><div class="kr-embedded"><div class="kr-pan"></div><div class="kr-expiry"></div><div class="kr-security-code"></div><button class="kr-payment-button"></button><div class="kr-form-error"></div></div></div><p role="status">Cargando formulario seguro…</p><button data-card-back type="button">Volver al carrito</button></div>';
  host.querySelector('.kr-embedded').setAttribute('kr-form-token',data.formToken);
  document.body.append(host);panel=host;
  const base='https://static.micuentaweb.pe/static/js/krypton-client/V4.0/';
  const css=document.createElement('link');css.rel='stylesheet';css.href=base+'ext/neon-reset.min.css';document.head.append(css);
  const msg=host.querySelector('[role=status]');
  script(base+'stable/kr-payment-form.min.js',{'kr-public-key':data.publicKey,'kr-language':'es'}).then(()=>{
   window.KR.onSubmit(()=>{window.PEStats?.attempt?.('card');msg.textContent='Confirmando tu pago. No cierres la ventana ni la app y no vuelvas a pagar.';host.querySelector('.kr-embedded').hidden=true;return false});
   return script(base+'ext/neon.js');
  }).then(()=>{msg.textContent='Después del pago, espera la confirmación. No cierres esta ventana ni la app.'}).catch(()=>{window.PEStats?.issue?.('card_form_unavailable');msg.textContent='Formulario no disponible. Contacta a soporte antes de reintentar.'});
 }
 const host=panel;host.hidden=false;
 let exit=false;
 host.querySelector('[data-card-back]').onclick=()=>{window.PEStats?.issue?.('cancelled');exit=true;host.hidden=true};
 while(!exit){
  await new Promise(done=>setTimeout(done,3000));
  if(exit)break;
  const r=await status(u,request).catch(()=>null);
  if(r?.order)return r.order;
  if(r?.state==='expired')return null;
  if(r?.state==='review'){window.PEStats?.issue?.('pending');host.remove();panel=null;throw Error('Estamos revisando el pago. No vuelvas a pagar.')}
 }
 note('');return null;
}
async function pay(cart,u,...rest){
 if(locked||yape.busy())return null;
 locked=true;
 try{
  const k=key(u);
  if(!localStorage.getItem(k)&&localStorage.getItem('pe.live.pickup.'+u))return await yape.pay(cart,u,...rest);
  const cfg=await api({action:'config',account:u,product:cart.p_lines?.[0]?.id});
  const open=cfg.open||localStorage.getItem(k);
  if(open){
   localStorage.setItem(k,open);
   const r=await status(u,open);
   if(r.order){window.PEStats?.confirmed(r.order);location.replace('seguimiento-pedido.html?order='+encodeURIComponent(r.order));return null}
   if(r.state==='pending'&&panel?.dataset.request===open&&panel.dataset.account===u&&cart.p_request===open)return await show(u,open);
   if(r.state==='review')window.PEStats?.issue?.('pending');
   if(r.state==='review')throw Error('Estamos revisando el pago. No vuelvas a pagar.');
   if(r.state!=='expired')throw Error('Falta verificar tu intento anterior. Si no completaste el formulario, vuelve a consultar en unos minutos.');
   if(cart.p_request===open)cart={...cart,p_request:crypto.randomUUID()};
  }
  const method=cfg.enabled?await choose(cart.p_expected):'yape';
  if(method==='yape')return await yape.pay(cart,u,...rest);
  if(method!=='card'){window.PEStats?.issue?.('cancelled');return null;}
  window.PEStats?.payment?.('card');
  const request=cart.p_request;
  localStorage.setItem(k,request);
  note('Preparando el pago…');
  const d=await api({action:'reserve',account:u,cart,request});
  if(d.state==='unavailable'||d.state==='blocked'){
   if(localStorage.getItem(k)===request)localStorage.removeItem(k);
   throw Error('No se inició otro pago. Revisa el horario, los precios y los pagos pendientes.');
  }
  if(d.state==='declined'&&d.request===request){window.PEStats?.issue?.('card_expired');
   if(localStorage.getItem(k)===request)localStorage.removeItem(k);
   window.PEOrders?.clearAttempt();note('El formulario venció. Puedes volver a intentarlo.');return null;
  }
  if(d.request&&d.request!==request)localStorage.setItem(k,d.request);
  if(!d.formToken||!d.publicKey||d.amount!==cart.p_expected||d.request!==request)throw Error('Revisa el estado de tu pago antes de reintentar.');
  return await show(u,request,d);
 }finally{locked=false}
}
window.PECheckout={...yape,pay,recover,busy:()=>locked||yape.busy()};
})();
