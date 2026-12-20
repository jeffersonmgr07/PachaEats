(async()=>{
 const $=id=>document.getElementById(id);
 const state=$('state'), start=$('start'), status=$('status'), payment=$('payment');
 const client=window.PEBackend.client();
 const key='pe-izipay-qa-last';
 let orderId=sessionStorage.getItem(key)||'', timer=null, querying=false;
 const orderPattern=/^pe-izi-qa-[a-f0-9]{32}$/;
 async function call(action,extra={}){
  const {data,error}=await client.functions.invoke('pe-izipay-qa',{body:{action,...extra}});
  if(error || data?.qa_only!==true)throw Error('QA');
  return data;
 }
 async function check(){
  if(querying||!orderPattern.test(orderId))return;
  querying=true;
  try{
   const data=await call('status',{orderId});
   if(data.status==='paid'){
    state.textContent='Pago de prueba confirmado por Izipay. No se creó un pedido.';
    clearInterval(timer);payment.hidden=true;start.disabled=false;
    sessionStorage.removeItem(key);status.disabled=true;
   }else if(data.status==='failed'){
    state.textContent='No se pudo crear la prueba.';clearInterval(timer);start.disabled=false;
   }else state.textContent='Esperando notificación segura de Izipay. Puedes consultar nuevamente.';
  }catch{state.textContent='No se pudo consultar. Verifica sesión y configuración de QA.';}
  finally{querying=false;}
 }
 function addScript(src,attrs={}){
  return new Promise((resolve,reject)=>{
   const s=document.createElement('script');s.src=src;
   for(const [name,value] of Object.entries(attrs))s.setAttribute(name,value);
   s.onload=resolve;s.onerror=reject;document.head.append(s);
  });
 }
 function beginPoll(){
  clearInterval(timer); let count=0;
  timer=setInterval(()=>{if(++count>40){clearInterval(timer);return;}void check();},3000);
 }
 status.onclick=check;
 if(orderPattern.test(orderId)){status.disabled=false;void check();}
 start.onclick=async()=>{
  start.disabled=true;status.disabled=true;state.textContent='Preparando pago de prueba…';
  try{
   const d=await call('create');
   if(!orderPattern.test(d.orderId)||d.amount!==2500||d.currency!=='PEN'||typeof d.formToken!=='string'||!/^[0-9]{8}:testpublickey_/.test(d.publicKey))throw Error('invalid');
   orderId=d.orderId; sessionStorage.setItem(key,orderId);status.disabled=false;
   const form=document.createElement('div');form.className='kr-smart-form';form.setAttribute('kr-form-token',d.formToken);
   payment.replaceChildren(form);payment.hidden=false;
   if(window.KR){await window.KR.setFormConfig({formToken:d.formToken});}
   else{
    const base='https://static.micuentaweb.pe/static/js/krypton-client/V4.0/';
    await addScript(base+'stable/kr-payment-form.min.js',{'kr-public-key':d.publicKey});
    if(typeof window.KR?.onSubmit==='function') window.KR.onSubmit(()=>{void check();return false;});
    await addScript(base+'ext/neon.js');
   }
   beginPoll();
   state.textContent='Formulario de pruebas preparado. La confirmación proviene exclusivamente del servidor.';
  }catch{state.textContent='Izipay QA no disponible. Revisa la sesión, los secretos y la configuración de prueba.';start.disabled=false;}
 };
})().catch(()=>{document.getElementById('state').textContent='Inicia sesión con la cuenta autorizada de pruebas.';document.getElementById('start').disabled=true;});
