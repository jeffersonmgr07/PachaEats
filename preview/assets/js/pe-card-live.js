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
 const d=document.createElement('dialog');
 d.style.cssText='width:min(90vw,370px);border:none;border-radius:22px;padding:22px;color:#241e1e';
 d.innerHTML='<form method="dialog" style="display:grid;gap:12px"><h2>¿Cómo quieres pagar?</h2><strong>Total S/ '+(cents/100).toFixed(2)+'</strong><button value="yape">Yape</button><button value="card">Tarjeta</button><button value="cancel">Cancelar</button></form>';
 for(const b of d.querySelectorAll('button'))b.style.cssText='background:white;color:#322;border:1px solid #ddd;padding:14px;font:inherit;font-weight:600;border-radius:14px';
 document.body.append(d);
 return new Promise(resolve=>{d.onclose=()=>{d.remove();resolve(d.returnValue)};d.showModal()});
}
async function status(u,request){
 const result=await api({action:'status',request});
 if(result.request!==request)throw Error('Revisa la sesión del pago.');
 if(result.state==='confirmed'&&result.order){
  if(localStorage.getItem(key(u))===request)localStorage.removeItem(key(u));
  panel?.remove();panel=null;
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
 if(!panel){
  const host=document.createElement('section');
  host.style.cssText='position:fixed;inset:0;background:#fff;overflow:auto;padding:28px 10px;z-index:1500;color:#222';
  host.dataset.request=request;
  host.innerHTML='<div style="max-width:390px;margin:auto"><h2>Pago con tarjeta</h2><p>Compra real por S/ '+(data.amount/100).toFixed(2)+'</p><div class="kr-embedded"><div class="kr-pan"></div><div class="kr-expiry"></div><div class="kr-security-code"></div><button class="kr-payment-button"></button><div class="kr-form-error"></div></div><p role="status">Cargando formulario seguro…</p><button data-card-back type="button" style="font:inherit;padding:12px;border-radius:12px;border:1px solid #ddd;background:white">Volver al carrito</button></div>';
  host.querySelector('.kr-embedded').setAttribute('kr-form-token',data.formToken);
  document.body.append(host);panel=host;
  const base='https://static.micuentaweb.pe/static/js/krypton-client/V4.0/';
  const css=document.createElement('link');css.rel='stylesheet';css.href=base+'ext/neon-reset.min.css';document.head.append(css);
  const msg=host.querySelector('[role=status]');
  script(base+'stable/kr-payment-form.min.js',{'kr-public-key':data.publicKey,'kr-language':'es'}).then(()=>{
   window.KR.onSubmit(()=>{msg.textContent='Confirmando tu pago. No vuelvas a pagar.';host.querySelector('.kr-embedded').hidden=true;return false});
   return script(base+'ext/neon.js');
  }).then(()=>{msg.textContent='Después de pagar, espera la confirmación.'}).catch(()=>{msg.textContent='Formulario no disponible. Contacta a soporte antes de reintentar.'});
 }
 const host=panel;host.hidden=false;
 let exit=false;
 host.querySelector('[data-card-back]').onclick=()=>{exit=true;host.hidden=true};
 while(!exit){
  await new Promise(done=>setTimeout(done,3000));
  if(exit)break;
  const r=await status(u,request).catch(()=>null);
  if(r?.order)return r.order;
  if(r?.state==='review'){host.remove();panel=null;break}
 }
 throw Error('Pago pendiente de verificación. No repitas el cobro. Pulsa Pagar para consultar el estado.');
}
async function pay(cart,u,...rest){
 if(locked||yape.busy())return null;
 locked=true;
 try{
  const k=key(u);
  if(!localStorage.getItem(k)&&localStorage.getItem('pe.live.pickup.'+u))return await yape.pay(cart,u,...rest);
  const cfg=await api({action:'config',product:cart.p_lines?.[0]?.id}).catch(()=>({enabled:false}));
  const open=cfg.open||localStorage.getItem(k);
  if(open){
   localStorage.setItem(k,open);
   const r=await status(u,open);
   if(r.order){location.replace('seguimiento-pedido.html?order='+encodeURIComponent(r.order));return null}
   if(r.state==='pending'&&panel?.dataset.request===open)return await show(u,open);
   throw Error('Hay un pago por verificar. Revisa Mis pedidos y contacta a soporte antes de pagar.');
  }
  const method=cfg.enabled?await choose(cart.p_expected):'yape';
  if(method==='yape')return await yape.pay(cart,u,...rest);
  if(method!=='card')return null;
  const request=cart.p_request;
  localStorage.setItem(k,request);
  note('Preparando el pago…');
  const d=await api({action:'reserve',cart,request});
  if(d.state==='unavailable'||d.state==='blocked'){
   if(localStorage.getItem(k)===request)localStorage.removeItem(k);
   throw Error('No se inició otro pago. Revisa el horario, los precios y los pagos pendientes.');
  }
  if(d.request&&d.request!==request)localStorage.setItem(k,d.request);
  if(!d.formToken||!d.publicKey||d.amount!==cart.p_expected||d.request!==request)throw Error('Revisa el estado de tu pago antes de reintentar.');
  return await show(u,request,d);
 }finally{locked=false}
}
window.PECheckout={...yape,pay,recover,busy:()=>locked||yape.busy()};
})();
