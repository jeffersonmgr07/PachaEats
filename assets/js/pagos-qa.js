(async()=>{
 const el=id=>document.getElementById(id), orders=el('orders'), output=el('result'), link=el('open');
 function lock(value){for(const id of ['orders','start','verify'])el(id).disabled=value;}
 try{
  const client=window.PEBackend.client();
  const {data,error}=await client.rpc('pe_list_orders_qa',{p_business:null});
  if(error)throw error;
  for(const item of data.filter(o=>o.status==='pending_restaurant')){
    orders.add(new Option(item.code+' · S/ '+(item.total_cents/100).toFixed(2),item.id));
  }
  if(!orders.value){output.textContent='No tienes pedidos pendientes para probar.';return;}
  orders.onchange=()=>{link.hidden=true;link.removeAttribute('href');el('payment').value='';output.textContent='Selecciona una acción.';};
  orders.onchange();lock(false);
  async function invoke(action){
   const body={action,orderId:orders.value};
   if(action==='verify'){
    body.paymentId=el('payment').value.trim();
    if(!/^ORDTST[A-Z0-9]{10,58}$/.test(body.paymentId)){output.textContent='Ingresa el ID de la orden de prueba.';return;}
   }
   lock(true);link.hidden=true;output.textContent='Consultando…';
   try{
    const {data,error}=await client.functions.invoke('pe-payments-qa',{body});
    if(error||data?.qa_only!==true)throw Error();
    if(data.state==='sandbox_ready'&&new URL(data.url).origin==='https://www.mercadopago.com.pe'){
      el('payment').value=data.provider_order_id;link.href=data.url;link.hidden=false;output.textContent='La orden de prueba vence 15 minutos después de crearla.';
    }else output.textContent=data.state==='sandbox_approved'?'Pago de prueba verificado. El pedido sigue sin cambios.':'Pago sin confirmar.';
   }catch{output.textContent='Prueba no disponible. Revisa la cuenta, las credenciales de prueba y el estado del pedido.';}
   finally{lock(false);}
  }
  el('start').onclick=()=>invoke('checkout');el('verify').onclick=()=>invoke('verify');
 }catch{output.textContent='Inicia sesión con una cuenta de cliente de prueba y vuelve a esta página.';}
})();
