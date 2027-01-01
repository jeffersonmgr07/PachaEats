(function(){
'use strict';
const offer=s=>{
 const x=s?.lines?.[0],qty=x?.line?.qty;
 return s?.lines?.length===1&&x?.product?.singleOffer===true&&x.product.restaurantId===s.restaurantId&&x.product.id===x.line?.id&&((x.product.priceCents===300&&Number.isInteger(qty)&&qty>0&&qty<=99&&s.cents===qty*300)||
 (x.product.priceCents===200&&x.product.id==='1d59cce1-5fb7-415d-ad92-adaa81aa5326'&&s.restaurantId==='eaf03000-0000-4000-8000-000000000001'&&qty===1&&s.cents===200))&&x.line.extraIds?.length===0;
};
const eligible=s=>!!s?.restaurantId&&Number.isSafeInteger(s.cents)&&(s.lines?.some(x=>x.product?.singleOffer)?offer(s):s.cents>=2000)&&s.cents<=1000000&&Array.isArray(s.lines)&&s.lines.length>0&&s.lines.length<=50;
const $=id=>document.getElementById(id);
const note=t=>{$('order-feedback').textContent=t};
let lock=false;
async function api(body){
 const r=await PEBackend.client().functions.invoke('pe-yape-cart',{body});
 if(r.error||!r.data)throw Error('No pudimos conectar con el servicio de pagos.');
 return r.data;
}
function payForm(publicKey,cart){
 const amount=(cart.p_expected/100).toFixed(2);
 const service=cart.p_address==='00000000-0000-4000-8000-000000000000'?'Recojo en el local':'Entrega a domicilio';
 return new Promise(resolve=>{
 const d=document.createElement('dialog');
 d.style.cssText='border:0;padding:22px;border-radius:24px;width:min(89vw,400px);max-height:88dvh;overflow:auto;color:#251f20;box-sizing:border-box';
 d.innerHTML=`<style>dialog::backdrop{background:#0008}.yapeBox input,.yapeBox button{font:inherit;width:100%;padding:13px;border:1px solid #ddd;border-radius:14px;margin:6px 0 14px;box-sizing:border-box}.yapeBox input:focus{outline:2px solid #e21f0c}.yapeBox label{font-weight:600}</style>
 <form class="yapeBox"><button aria-label="Cerrar" type="button" style="float:right;border:none;background:#e21f0c;color:white;border-radius:50%;width:34px;height:34px;padding:0;font-size:22px">×</button>
 <h2 style="display:flex;align-items:center;gap:10px;margin:0 42px 8px 0;font-size:21px"><img width="56" height="56" alt="Yape" style="border-radius:14px;border:1px solid #eee;flex:none" src="data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAEgAAABICAMAAABiM0N1AAAAjVBMVEUAAAD///////////////////////////////////////+LPZkQy7T48/nx5/LFnsyZVqahYq2SSZ/iz+XNqtPh+fa3hr++ksaobrPTttku0b3q2+ul6+Pbw98fzrlM2Mewermvernw/Pvp2+x44tVp39DD8uyW6N+H5drS9fG07+il7OPTt9la3Mw91cJnqFFrAAAACnRSTlMA79+fIM+/UEAww3ZB3gAAAoJJREFUWMPt2Etv4jAUBeAMFErvsR3bcd4J4Vno8///vLlOqVjMZmJnpFn0LAAh8encGzkSScZslgsKzGr5mHznYU1RWTx8OU+/KDK/nsY+7ERLvtOCZsg6SR5plmyS5TzQMlnNAy0Smik/0DzQ80cjxNDlkVA+iK80XRSUc5vvXGIgdu55Doe6cait4Gy3YgiHBt/jJb/y2/UixCEYYmB4EdvDVjR+W10olPuR8q4Z2LiKCOjgoeacX7iQ4LwGj8ZrPr8JkX92Zw+9BEMnP9rplJ/HQg0FQ7n/+fXUNJ8e6sIhuoh7TlFn7e6cKQY68JJGZnilKOhZfBzy17e3nDhRjbp/dodsexUDyZayouYPKWDbMKhVWSkd9gAUO3oPNxlyWskKsMh2wF6jVtDKIZsAyV4S1QAVsNxFGhRUIi1QKq2n7ChDSbRDlYFLwcivsVLAwE5adu0hC7dD5tEMhl0PoTrSFKhCxhi4EPF0vRtdhozithMg5YEddO8BjXaHnt2KhyNKrfx7qEbBGAr/ywwgAyU1agftKpgJjXZwPBH6FJU0QAloC+1N8DcTIIN9CUA63FJoaF6PM1U96axpABoVSQBpZQ2vXgUd2hRIjd9sW/oGBRSftt6VRVWVkyDKjgrIbuf1XcNY3KInQRwHK1tX3AVYU5TuXU6EpMFdgHbvRxmyI5neipjCHWWLOvAO2Y/M3mXy5lIYlALWoqJ7wiB2SmVRx0IKSP3Jl7FQhYJI80skpADlp1OxUI89Hf10sVANk1oYioYUOFrFQ9Qbnf5xxf6rf0c/0FzQYh5nNd8jjc08ED/WWs/hLGZ7EDXnozHuFHnl1tznlsflKng7y81I/AaRjtxLM7lhlAAAAABJRU5ErkJggg=="><span>Pagar con Yape</span></h2><p>${service}</p>
 <strong style="font-size:22px">Total S/ ${amount}</strong>
 <p>Este pago es real. Genera el código de aprobación en Yape.</p>
 <label>Celular de Yape<input required type="tel" maxlength="9" inputmode="numeric" pattern="9[0-9]{8}" autocomplete="tel-national"></label>
 <label>Código de aprobación<input required type="password" inputmode="numeric" pattern="[0-9]{6}" maxlength="6" autocomplete="off"></label>
 <div role="alert"></div><button type="submit" style="background:#e21f0c;color:white;font-weight:bold">Pagar S/ ${amount}</button></form>`;
 document.body.append(d);
 const [phone,otp]=d.querySelectorAll('input'),form=d.querySelector('form'),btn=form.querySelector('[type=submit]');
 let tokenizing=false,answer=null;
 d.oncancel=e=>{if(tokenizing)e.preventDefault()};
 d.onclose=()=>{form.reset();d.remove();resolve(answer)};
 form.querySelector('[type=button]').onclick=()=>{if(!tokenizing)d.close()};
 form.onsubmit=async e=>{
   e.preventDefault();if(tokenizing)return;
   window.PEStats?.attempt?.('yape');tokenizing=true;btn.disabled=true;btn.textContent='Verificando…';
   const phoneNumber=phone.value,code=otp.value;otp.value='';
   try{
    const mp=new MercadoPago(publicKey,{locale:'es-PE'});
    const r=await mp.yape({phoneNumber,otp:code}).create();
    if(!r?.id)throw Error();
    answer={token:r.id,phone:phoneNumber};d.close();
   }catch{
    window.PEStats?.validation?.();form.querySelector('[role=alert]').textContent='No se validó el código. Revisa el celular y genera otro código en Yape.';
    tokenizing=false;btn.disabled=false;btn.textContent='Pagar S/ '+amount;
   }
 };
 d.showModal();
 });
}
const keyFor=user=>'pe.live.pickup.'+user;
function forget(key,request){
 if(localStorage.getItem(key)===request)localStorage.removeItem(key);
}
async function checkAttempt(key,request){
 const r=await api({action:'status',request});
 if(localStorage.getItem(key)!==request)return {state:'changed'};
 if(r.request&&r.request!==request)return {state:'review'};
 if(r.state==='confirmed'&&typeof r.order==='string'&&r.order.length){
  forget(key,request);
  window.PEStats?.confirmed?.(r.order,'yape');
  return {state:'confirmed',order:r.order};
 }
 if(r.state==='declined'){window.PEStats?.issue?.('yape_declined');forget(key,request);return {state:'declined'};}
 return {state:r.state==='review'?'review':'pending'};
}
async function recover(user){
 if(!user||lock)return null;
 const key=keyFor(user),request=localStorage.getItem(key);
 if(!request)return null;
 lock=true;
 try{return await checkAttempt(key,request);}
 catch{return {state:'offline'};}
 finally{lock=false;}
}
async function pay(payload,user){
 if(lock)return null;
 lock=true;
 try{
 const key=keyFor(user);
 let request=localStorage.getItem(key);
 const check=async()=>{
   const r=await checkAttempt(key,request);
   if(r.state==='confirmed')return r.order;
   if(r.state==='declined')throw Error('Yape rechazó el pago. Puedes volver a intentarlo.');
   if(r.state==='review')window.PEStats?.issue?.('pending');
   if(r.state==='review'||r.state==='changed')throw Error('Revisa Mis pedidos antes de volver a pagar.');
   return null;
 };
 if(!request){
  window.PEStats?.payment?.('yape');
  const cart={...payload};
  const next=crypto.randomUUID();
  const cfg=await api({action:'config',cart,request:next});
  if(!cfg.publicKey||cfg.state!=='ready'||cfg.cents!==cart.p_expected)throw Error('El pago con Yape no está disponible para este pedido. Revisa precios, dirección y horario del local.');
  if(!window.MercadoPago)throw Error('No se pudo cargar Yape. Verifica tu conexión.');
  const values=await payForm(cfg.publicKey,cart);if(!values){window.PEStats?.issue?.('cancelled');note('');return null}
  if(localStorage.getItem(key))throw Error("Ya hay un pago en curso.");
  request=next;localStorage.setItem(key,request);
  note('Confirmando el pago…');
  try{
    const result=await api({action:'pay',request,cart,...values});
    if(result.state==='unavailable'){window.PEStats?.issue?.('yape_unavailable');forget(key,request);note('No se inició el cobro. Revisa la disponibilidad del local.');return null}
    if(result.request&&result.request!==request&&localStorage.getItem(key)===request){request=result.request;localStorage.setItem(key,request)}
  }catch{note('Comprobando el resultado del pago…')}
 }
 for(let i=0;i<8;i++){
   const id=await check();if(id)return id;
   note('Verificando el pago. No vuelvas a pagar.');
   await new Promise(done=>setTimeout(done,2500));
 }
 window.PEStats?.issue?.('pending');throw Error('Pago por verificar. Al pulsar Pagar se revisará el mismo intento sin otro cobro.');
 }finally{lock=false}
}
window.PECheckout={pay,recover,eligible,offer,busy:()=>lock};
})();
