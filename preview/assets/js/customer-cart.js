(async function(){'use strict';const $=id=>document.getElementById(id),el=(tag,cls,text)=>{const n=document.createElement(tag);if(cls)n.className=cls;if(text!==undefined)n.textContent=text;return n;};const money=c=>PE.money(c/100);const button=(t,label,fn)=>{const b=el('button','',t);b.type='button';b.setAttribute('aria-label',label);b.onclick=fn;return b;};function ask(title,message,label,detail=false){const wrap=$('cart-dialog-detail');wrap.replaceChildren();if(detail){const head=el('div','pe-confirm-merchant');head.append(el('h3','',$('cart-name').textContent));const logo=$('cart-logo');if(logo?.src&&!logo.hidden){const img=logo.cloneNode();img.removeAttribute('id');img.alt=$('cart-name').textContent;head.append(img);}wrap.append(head);const items=PEBasket.summary(PE.cart,PE.data.products);for(const {line,product,quote} of items.lines){const item=el('div','pe-confirm-item'),name=el('div');name.append(el('strong','',line.qty+' × '+product.name));if(quote.extras.length)name.append(el('small','',quote.extras.map(x=>x.label).join(' · ')));item.append(name,el('strong','',money(line.qty*quote.unitCents)));wrap.append(item);}const fee=orderContext?.q?.fee_cents||0,totals=el('div','pe-confirm-totals');for(const [label,amount] of [['Productos',items.cents],[$('service-choice').value==='pickup'?'Recojo en el local':'Envío',fee],['Total a pagar',items.cents+fee]]){const row=el('div',label==='Total a pagar'?'pe-confirm-grand':'');row.append(el('span','',label),el('strong','',money(amount)));totals.append(row);}wrap.append(totals);}const d=$('cart-confirm-dialog');$('cart-dialog-title').textContent=title;$('cart-dialog-message').textContent=message;$('cart-dialog-yes').textContent=label;d.returnValue='cancel';return new Promise(resolve=>{d.addEventListener('close',()=>resolve(d.returnValue==='yes'),{once:true});d.showModal();});}let quoteSeq=0,orderContext=null,submitting=false;let checking=false,retryTimer=null;
// A tab left open must never keep another customer's checkout or payment form.
let checkoutUser;
PEBackend.client().auth.onAuthStateChange((event,session)=>{
 const next=session?.user?.id??null;
 if(checkoutUser!==undefined&&next!==checkoutUser){
  $('confirm-order').disabled=true;
  location.reload();
 }
 checkoutUser=next;
});
async function restorePayment(){
 if(checking||submitting||document.hidden||PECheckout.busy())return;
 checking=true;
 clearTimeout(retryTimer);
 const banner=$('payment-recovery');
 try{
  const u=await PEAddresses.user();
  if(!u)return;
  const result=await PECheckout.recover(u.id);
  if(!result||result.state==='expired'){banner.hidden=true;return;}
  banner.hidden=false;
  if(result.state==='confirmed'){
   window.PEStats?.confirmed(result.order);banner.textContent='Pago confirmado. Abriendo tu pedido…';
   PEOrders.clearAttempt();
   location.replace('seguimiento-pedido.html?order='+encodeURIComponent(result.order));
   return;
  }
  if(result.state==='declined'){
   banner.textContent='Yape rechazó el pago anterior. Puedes iniciar un nuevo pago.';
   return;
  }
  banner.textContent=result.state==='offline'?'Sin conexión para verificar tu pago. Lo consultaremos al reconectar.':
   result.state==='review'?'Tu pago está en revisión. No vuelvas a pagar.':'Estamos verificando tu pago anterior. No vuelvas a pagar.';
  retryTimer=setTimeout(restorePayment,result.state==='pending'?15000:60000);
 }catch{ /* The authenticated checkout still checks its stored attempt before charging. */ }
 finally{checking=false;}
}
window.addEventListener('online',restorePayment);
document.addEventListener('visibilitychange',()=>{if(!document.hidden)restorePayment();});
window.addEventListener('pagehide',()=>clearTimeout(retryTimer));
async function delivery(s){$('delivery-card').hidden=true;const seq=++quoteSeq;orderContext=null;$('confirm-order').disabled=true;$('cart-address').hidden=!s.count;$('cart-total').hidden=true;$('cart-delivery').textContent='Envío por calcular';$('delivery-feedback').textContent='';$('cart-address-label').textContent='Selecciona una dirección';$('service-selector').hidden=!s.count;
 if(!s.count)return;
 try{
 const choice=$('service-choice'),note=$('service-note');
 const available=await PEBackend.client().rpc('pe_live_services');
 if(seq!==quoteSeq)return;
 if(available.error)throw available.error;
 const service=available.data[s.restaurantId]||{};
 if(!PECheckout.eligible(s)){window.PEStats?.block?.(s.cents<2000?'minimum':'ineligible');$('service-note').textContent=s.cents<2000?'Pedido mínimo de productos S/ 20.00.':'Revisa la cantidad de productos y el importe del pedido.';$('cart-address').hidden=true;return}

 choice.options[0].disabled=!service.delivery;
 choice.options[1].disabled=!service.pickup;
 choice.onchange=()=>delivery(s);
 note.textContent='';
 if(!service.delivery&&!service.pickup){window.PEStats?.block?.('no_service');note.textContent='Este local no tiene servicio disponible ahora.';$('cart-address').hidden=true;return;}
 if(!service.delivery)choice.value='pickup';
 if(!service.pickup)choice.value='delivery';
 window.PESelect?.scan();
 if(choice.value==='pickup'){
  $('cart-address').hidden=true;
  $('delivery-card').hidden=true;
  const shop=PE.data.restaurants.find(r=>r.id===s.restaurantId);
  window.PEStats?.area?.(shop.district,true,shop.isOpen?'estimated':'closed');note.textContent=(!service.delivery?'Solo recojo disponible. ':'')+'Recoge en '+shop.address+' · '+shop.district;
  $('cart-delivery').textContent='Recojo en local · S/ 0';
  $('cart-total-value').textContent=money(s.cents);
  $('cart-total').hidden=false;
  const q={status:'estimated',pickup:true,fee_cents:0,delivery_configured:true,is_open:shop.isOpen};
  if(PEOrders.canSubmit(s,q)){orderContext={s,a:{id:'00000000-0000-4000-8000-000000000000'},q};$('confirm-order').disabled=submitting;}
  else if(!shop.isOpen)note.textContent+=' El local está cerrado.';
  return;
 }
 const phone=PEContact.cart;
 if(!phone.value){
  const result=await PEBackend.client().rpc('pe_customer_details_qa');
  if(seq!==quoteSeq)return;
  if(!phone.value)phone.value=result.data?.whatsapp||result.data?.phone||'';
 }
 PEContact.show();const a=await PEAddresses.selected();if(seq!==quoteSeq)return;if(!a){window.PEStats?.block?.('missing_address');$('delivery-feedback').textContent='Selecciona una dirección para calcular el envío.';return;}$('cart-address-label').textContent=a.label+' · '+a.address;$('delivery-feedback').textContent='Calculando…';const q=await PEAddresses.quote(s.restaurantId,a.id);if(seq!==quoteSeq)return;window.PEStats?.area?.(a.district,false,q.status);$('delivery-feedback').textContent=PEAddresses.describe(q);if(q.status==='estimated'){$('cart-delivery').textContent='Envío estimado '+money(q.fee_cents);$('cart-total-value').textContent=money(s.cents+q.fee_cents);$('cart-total').hidden=false;if(PEOrders.canSubmit(s,q)){orderContext={s,a,q};$('confirm-order').disabled=submitting;}else if(!q.delivery_configured){$('delivery-feedback').textContent+=' Este local aún no admite pedidos.';}else if(!q.is_open){$('delivery-feedback').textContent+=' El restaurante está cerrado.';}}}catch{if(seq===quoteSeq)$('delivery-feedback').textContent='No se pudo calcular el envío. Reintenta o cambia la dirección.';}}function save(next){if(submitting||!next)return;window.PEStats?.changes?.(PE.cart,next);PE.cart=next;PE.saveCart();render();}function render(){const s=window.PEBasket.summary(PE.cart,PE.data.products);const store=PE.data.restaurants.find(r=>r.id===s.restaurantId);window.PEStats?.cart(s);$('cart-merchant').hidden=!s.count;$('cart-footer').hidden=!s.count;$('cart-clear').disabled=!s.count;$('cart-state').textContent=s.count?(store?.isOpen?'':'El restaurante está cerrado. Puedes revisar tu carrito.'):'Tu carrito está vacío.';$('cart-name').textContent=store?.name.replace(/\s*\(prueba\)\s*$/i,'')||'';$('cart-logo').src=store?.logo||'assets/img/logos/Logo1.png';$('cart-count').textContent=String(s.count);$('cart-subtotal').textContent=money(s.cents);$('cart-more').href=store?'index.html?local='+encodeURIComponent(store.id)+'#offers-section':'index.html';$('cart-more').textContent=store?'Agregar más platos':'Seguir explorando';delivery(s);$('cart-items').replaceChildren(...s.lines.map(({line,product:p,quote:q})=>{const r=el('article','cart-line'),photo=el('img');photo.alt=p.name;photo.src=p.image;photo.onerror=()=>{photo.onerror=null;photo.src='assets/img/logos/Logo1.png';};const info=el('div');info.append(el('h3','',p.name),el('strong','',money(q.unitCents*line.qty)));if(q.extras.length)info.append(el('small','',q.extras.map(x=>x.label).join(' · ')));const act=el('div','line-actions'),step=el('div','quantity-stepper');const minus=button(line.qty===1?'×':'−','Reducir cantidad de '+p.name,()=>save(PEBasket.changeQuantity(PE.cart,line.key,-1,PE.data.products)));const plus=button('+','Aumentar cantidad de '+p.name,()=>save(PEBasket.changeQuantity(PE.cart,line.key,1,PE.data.products)));plus.disabled=line.qty>=99||!store?.isOpen;step.append(minus,el('span','',String(line.qty)),plus);const edit=el('a','','Editar');edit.href='index.html?local='+encodeURIComponent(p.restaurantId)+'&edit='+encodeURIComponent(line.key)+'#offers-section';if(store?.isOpen)act.append(edit);else act.append(el('span'));act.append(step);info.append(act);r.append(photo,info);return r;}));}$('confirm-order').onclick=async()=>{if(submitting||!orderContext)return;if(window.PECheckout?.busy?.()){$('order-feedback').textContent='Verificando el pago automáticamente…';return;}const {s,a,q}=orderContext;
 if(submitting||orderContext?.s!==s||orderContext.a!==a)return;submitting=true;$('confirm-order').disabled=true;$('order-feedback').textContent='Preparando pago…';try{window.PEStats?.checkout(s,q);const oid=await PEOrders.create(s,a,q);if(!oid){submitting=false;$('confirm-order').disabled=!orderContext;restorePayment();return;}window.PEStats?.confirmed(oid);PE.cart=[];PE.saveCart();PEOrders.clearAttempt();location.href='seguimiento-pedido.html?order='+encodeURIComponent(oid);}catch(e){window.PEStats?.issue?.('checkout_error');$('order-feedback').textContent=e.message;submitting=false;$('confirm-order').disabled=!orderContext;restorePayment();}};try{if(await window.peContactReady===false)throw Error('Perfil pendiente');restorePayment();await PE.load();$('cart-clear').onclick=async()=>{if(!$('cart-confirm-dialog').open&&await ask('Vaciar carrito','¿Deseas quitar todos los productos?','Vaciar'))save([]);};render();}catch{$('cart-state').textContent='No pudimos cargar el carrito. Comprueba tu conexión y vuelve al inicio.';}})();


