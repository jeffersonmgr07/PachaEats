(async function(){'use strict';const $=id=>document.getElementById(id),el=(tag,cls,text)=>{const n=document.createElement(tag);if(cls)n.className=cls;if(text!==undefined)n.textContent=text;return n;};const money=c=>PE.money(c/100);const button=(t,label,fn)=>{const b=el('button','',t);b.type='button';b.setAttribute('aria-label',label);b.onclick=fn;return b;};function ask(title,message,label,detail=false){const wrap=$('cart-dialog-detail');wrap.replaceChildren();if(detail){const head=el('div','pe-confirm-merchant');head.append(el('h3','',$('cart-name').textContent));const logo=$('cart-logo');if(logo?.src&&!logo.hidden){const img=logo.cloneNode();img.removeAttribute('id');img.alt=$('cart-name').textContent;head.append(img);}wrap.append(head);const items=PEBasket.summary(PE.cart,PE.data.products);for(const {line,product,quote} of items.lines){const item=el('div','pe-confirm-item'),name=el('div');name.append(el('strong','',line.qty+' × '+product.name));if(quote.extras.length)name.append(el('small','',quote.extras.map(x=>x.label).join(' · ')));item.append(name,el('strong','',money(line.qty*quote.unitCents)));wrap.append(item);}const fee=orderContext?.q?.fee_cents||0,totals=el('div','pe-confirm-totals');for(const [label,amount] of [['Productos',items.cents],[$('service-choice').value==='pickup'?'Recojo en el local':'Envío',fee],['Total a pagar',items.cents+fee]]){const row=el('div',label==='Total a pagar'?'pe-confirm-grand':'');row.append(el('span','',label),el('strong','',money(amount)));totals.append(row);}wrap.append(totals);}const d=$('cart-confirm-dialog');$('cart-dialog-title').textContent=title;$('cart-dialog-message').textContent=message;$('cart-dialog-yes').textContent=label;d.returnValue='cancel';return new Promise(resolve=>{d.addEventListener('close',()=>resolve(d.returnValue==='yes'),{once:true});d.showModal();});}let quoteSeq=0,orderContext=null,submitting=false,choosingTest=false;const QA_ADDRESS=Object.freeze({label:'Dirección de prueba Jijunas',address:'Punto ficticio de entrega QA — no enviar',reference:'Simulación sin entrega real',district:'Pachacámac',latitude:-12.12,longitude:-76.87});function qaEligible(s){return !!s.count&&PE.data.restaurants.some(x=>x.id===s.restaurantId&&x.name==='Jijunas (prueba)');}async function chooseTest(){if(choosingTest||submitting)return;const s=PEBasket.summary(PE.cart,PE.data.products);if(!qaEligible(s))return;choosingTest=true;const b=$('cart-qa-address');b.disabled=true;$('delivery-feedback').textContent='Preparando dirección ficticia…';try{const u=await PEAddresses.user();if(!u){location.href='clientes/login.html?next=addresses-cart';return;}const saved=(await PEAddresses.list(u)).find(a=>Object.keys(QA_ADDRESS).every(k=>a[k]===QA_ADDRESS[k]));const a=saved||await PEAddresses.save(u,QA_ADDRESS,null);const q=await PEAddresses.quote(s.restaurantId,a.id);if(q.qa_only!==true||q.status!=='estimated')throw Error(PEAddresses.describe(q));const current=PEBasket.summary(PE.cart,PE.data.products);if(current.restaurantId!==s.restaurantId||!current.count)return;PEAddresses.choose(u,a);await delivery(current);}catch(e){$('delivery-feedback').textContent='No se pudo usar la dirección de prueba: '+e.message;}finally{choosingTest=false;b.disabled=false;}}async function delivery(s){$('delivery-card').hidden=true;const seq=++quoteSeq;orderContext=null;$('confirm-order').disabled=true;$('cart-address').hidden=!s.count;$('cart-qa-address').hidden=!qaEligible(s);$('cart-total').hidden=true;$('cart-delivery').textContent='Envío por calcular';$('delivery-feedback').textContent='';$('cart-address-label').textContent='Selecciona una dirección';$('service-selector').hidden=!s.count;
 if(!s.count)return;
 try{
 const choice=$('service-choice'),note=$('service-note');
 const available=await PEBackend.client().rpc('pe_services_pilot');
 if(seq!==quoteSeq)return;
 if(available.error)throw available.error;
 const service=available.data[s.restaurantId]||{};
 choice.options[0].disabled=!service.delivery;
 choice.options[1].disabled=!service.pickup;
 choice.onchange=()=>delivery(s);
 note.textContent='';
 if(!service.delivery&&!service.pickup){note.textContent='Este local no tiene servicio disponible ahora.';$('cart-address').hidden=true;return;}
 if(!service.delivery)choice.value='pickup';
 if(!service.pickup)choice.value='delivery';
 window.PESelect?.scan();
 if(choice.value==='pickup'){
  $('cart-address').hidden=true;
  const shop=PE.data.restaurants.find(r=>r.id===s.restaurantId);
  note.textContent=(!service.delivery?'Solo recojo disponible. ':'')+'Recoge en '+shop.address+' · '+shop.district;
  $('cart-delivery').textContent='Recojo en local · S/ 0';
  $('cart-total-value').textContent=money(s.cents);
  $('cart-total').hidden=false;
  const q={status:'estimated',qa_only:true,fee_cents:0,delivery_configured:true,is_open:shop.isOpen};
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
 PEContact.show();const a=await PEAddresses.selected();if(seq!==quoteSeq)return;if(!a){$('delivery-feedback').textContent=qaEligible(s)?'Usa una dirección ficticia para probar el pedido sin GPS.':'Selecciona una dirección para calcular el envío.';return;}$('cart-address-label').textContent=a.label+' · '+a.address;$('delivery-feedback').textContent='Calculando…';const q=await PEAddresses.quote(s.restaurantId,a.id);if(seq!==quoteSeq)return;$('delivery-feedback').textContent=PEAddresses.describe(q);if(q.status==='estimated'){$('cart-delivery').textContent='Envío estimado '+money(q.fee_cents);$('cart-total-value').textContent=money(s.cents+q.fee_cents);$('cart-total').hidden=false;if(PEOrders.canSubmit(s,q)){orderContext={s,a,q};$('confirm-order').disabled=submitting;}else if(!q.delivery_configured){$('delivery-feedback').textContent+=' Este local aún no admite pedidos.';}else if(!q.is_open){$('delivery-feedback').textContent+=' El restaurante está cerrado.';}}}catch{if(seq===quoteSeq)$('delivery-feedback').textContent='No se pudo calcular el envío. Reintenta o cambia la dirección.';}}function save(next){if(submitting||!next)return;PE.cart=next;PE.saveCart();render();}function render(){const s=window.PEBasket.summary(PE.cart,PE.data.products);const store=PE.data.restaurants.find(r=>r.id===s.restaurantId);$('cart-merchant').hidden=!s.count;$('cart-footer').hidden=!s.count;$('cart-clear').disabled=!s.count;$('cart-state').textContent=s.count?(store?.isOpen?'':'El restaurante está cerrado. Puedes revisar tu carrito.'):'Tu carrito está vacío.';$('cart-name').textContent=store?.name.replace(/\s*\(prueba\)\s*$/i,'')||'';$('cart-logo').src=store?.logo||'assets/img/logos/Logo1.png';$('cart-count').textContent=String(s.count);$('cart-subtotal').textContent=money(s.cents);$('cart-more').href=store?'index.html?local='+encodeURIComponent(store.id)+'#offers-section':'index.html';$('cart-more').textContent=store?'Agregar más platos':'Seguir explorando';delivery(s);$('cart-items').replaceChildren(...s.lines.map(({line,product:p,quote:q})=>{const r=el('article','cart-line'),photo=el('img');photo.alt=p.name;photo.src=p.image;photo.onerror=()=>{photo.onerror=null;photo.src='assets/img/logos/Logo1.png';};const info=el('div');info.append(el('h3','',p.name),el('strong','',money(q.unitCents*line.qty)));if(q.extras.length)info.append(el('small','',q.extras.map(x=>x.label).join(' · ')));const act=el('div','line-actions'),step=el('div','quantity-stepper');const minus=button(line.qty===1?'×':'−','Reducir cantidad de '+p.name,()=>save(PEBasket.changeQuantity(PE.cart,line.key,-1,PE.data.products)));const plus=button('+','Aumentar cantidad de '+p.name,()=>save(PEBasket.changeQuantity(PE.cart,line.key,1,PE.data.products)));plus.disabled=line.qty>=99||!store?.isOpen;step.append(minus,el('span','',String(line.qty)),plus);const edit=el('a','','Editar');edit.href='index.html?local='+encodeURIComponent(p.restaurantId)+'&edit='+encodeURIComponent(line.key)+'#offers-section';if(store?.isOpen)act.append(edit);else act.append(el('span'));act.append(step);info.append(act);r.append(photo,info);return r;}));}$('confirm-order').onclick=async()=>{if(submitting||!orderContext)return;if(window.PECheckout?.busy?.()){$('order-feedback').textContent='Verificando el pago automáticamente…';return;}const {s,a,q}=orderContext;
 if($('service-choice').value==='delivery'){
  const input=PEContact.cart,digits=input.value.replace(/[ ()-]/g,'');
  const number=/^9[0-9]{8}$/.test(digits)?'+51'+digits:digits;
  if(!/^\+[1-9][0-9]{6,14}$/.test(number)||(number.startsWith('+51')&&!/^\+519[0-9]{8}$/.test(number))){
   PEContact.edit();$('order-feedback').textContent='Ingresa un celular de 9 dígitos o incluye el código internacional.';return;
  }
  q.deliveryPhone=number;
 }
 if($('cart-confirm-dialog').open||s.cents<2000)return;
 submitting=true;
 $('confirm-order').disabled=true;
 $('order-feedback').textContent='Comprobando tu sesión…';
 try{
  const user=await PEAddresses.user();
  if(!user?.id){
   $('order-feedback').textContent='Inicia sesión como cliente para pagar.';
   location.href='clientes/login.html?next=addresses-cart';return;
  }
  $('order-feedback').textContent='';
 }catch{
  $('order-feedback').textContent='No pudimos comprobar tu sesión. Revisa la conexión.';return;
 }finally{submitting=false;$('confirm-order').disabled=!orderContext;}
 if(orderContext?.q!==q||window.PECheckout?.busy?.())return;
 const cap=window.Capacitor;
 if(document.querySelector('meta[name="pe-card-only"]')||cap?.isPluginAvailable?.('PachaCard')){
  const result=ask('¿Cómo quieres pagar?','Solo pruebas. Usa una tarjeta ficticia o simula Yape sin ingresar tu número ni un código real.','Pagar '+money(s.cents+q.fee_cents),true);
  const options=el('fieldset');
  options.style.cssText='border:0;padding:0;margin:14px 0 0;min-width:0';
  options.append(el('legend','','Medio de pago'));
  for(const [value,title] of [['card','Tarjeta de crédito o débito'],['yape_test','Yape · Simulación']]){
   const label=el('label'),radio=el('input');
   label.style.cssText='display:flex;align-items:center;gap:10px;border:1px solid #ddd;border-radius:14px;padding:13px;margin-top:8px;cursor:pointer';
   radio.type='radio';radio.name='qa-method';radio.value=value;radio.checked=value==='card';
   radio.style.cssText='width:20px;height:20px;accent-color:#e21f0c;margin:0;flex:none';
   label.append(radio,el('strong','',title));options.append(label);
  }
  $('cart-dialog-detail').append(options);
  if(!await result)return;
  q.paymentChoice=options.querySelector('input:checked').value;
  if(orderContext?.q!==q){$('order-feedback').textContent='El pedido cambió. Revisa el total.';return;}
 }
 if(submitting||orderContext?.s!==s||orderContext.a!==a)return;submitting=true;$('confirm-order').disabled=true;$('order-feedback').textContent='Preparando pago…';try{const oid=await PEOrders.create(s,a,q);if(!oid){submitting=false;$('confirm-order').disabled=!orderContext;return;}PE.cart=[];PE.saveCart();PEOrders.clearAttempt();location.href='seguimiento-pedido.html?order='+encodeURIComponent(oid);}catch(e){$('order-feedback').textContent=e.message;submitting=false;$('confirm-order').disabled=!orderContext;}};$('cart-qa-address').onclick=chooseTest;try{if(await window.peContactReady===false)throw Error('Perfil pendiente');await PE.load();$('cart-clear').onclick=async()=>{if(!$('cart-confirm-dialog').open&&await ask('Vaciar carrito','¿Deseas quitar todos los productos?','Vaciar'))save([]);};render();}catch{$('cart-state').textContent='No pudimos cargar el carrito. Comprueba tu conexión y vuelve al inicio.';}})();


