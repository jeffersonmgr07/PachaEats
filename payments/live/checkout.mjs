// Supply the cart's existing submit button and a server-backed payment session.
export function attachCheckout(button, session) {
  button.textContent = 'Pagar';
  const dialog = document.createElement('dialog');
  dialog.setAttribute('aria-label','Medio de pago');
  dialog.style.cssText='border:none;border-radius:22px;padding:22px;width:min(88vw,420px);box-sizing:border-box;color:#222';
  dialog.innerHTML = `<button type="button" aria-label="Cerrar" style="float:right;border:0;border-radius:50%;background:#e21f0c;color:white;font-size:22px;width:38px;height:38px">×</button>
    <h2 style="margin:0 0 12px">¿Cómo quieres pagar?</h2>
    <strong></strong><div style="display:grid;gap:12px;margin:20px 0">
    <button type="button" data-method="yape">Yape</button>
    <button type="button" data-method="card">Tarjeta</button></div>
    <section></section><p role="status" aria-live="polite"></p>`;
  const area=dialog.querySelector('section'), message=dialog.querySelector('p');
  const choices=dialog.querySelectorAll('[data-method]');
  let busy=false;
  function lock(value) {
    busy=value;
    for(const b of choices) b.disabled=value;
    dialog.querySelector('button').disabled=value;
  }
  dialog.oncancel=e=>{if(busy)e.preventDefault()};
  dialog.querySelector('button').onclick=()=>{if(!busy)dialog.close()};
  document.body.append(dialog);
  for (const b of choices) {
    b.style.cssText='background:white;color:#231f20;border:1px solid #ddd;border-radius:16px;font:600 17px system-ui;text-align:left;padding:17px';
    b.onclick=async()=>{
      if(busy)return;
      lock(true);
      message.textContent='Preparando el pago…';
      try {
        const result=await session.open(b.dataset.method,area,text=>message.textContent=text);
        if(result.state==='confirmed' && result.orderId) {
          dialog.close();
          return session.confirmed(result.orderId);
        }
        if(result.state==='declined'||result.state==='cancelled') {
          message.textContent=result.state==='declined'?'Pago rechazado. Elige un medio de pago.':'';
        } else {
          dialog.close();
          return session.resume();
        }
      } catch {
        dialog.close();
        return session.resume();
      } finally {area.replaceChildren();lock(false)}
    };
  }
  button.onclick=async()=>{
    if(busy||dialog.open||button.disabled)return;
    button.disabled=true;
    try {
      const quote=await session.quote();
      for(const b of choices) b.hidden=b.dataset.method!=='yape' && quote.cardsEnabled!==true;
      if(quote.pending)return await session.resume();
      if(!Number.isSafeInteger(quote.cents)||quote.cents<300)throw Error('Invalid quote');
      dialog.querySelector('strong').textContent='Total S/ '+(quote.cents/100).toFixed(2);
      message.textContent='';
      dialog.showModal();
    }catch{session.notice('No pudimos verificar el carrito. Vuelve a intentarlo.')}
    finally{button.disabled=false}
  };
  return ()=>{button.onclick=null;dialog.remove()};
}
export async function tokenizeYape(mp, phoneNumber, otpInput) {
  const otp=otpInput.value.trim();
  otpInput.value='';
  if(!/^9\d{8}$/.test(phoneNumber)||!/^\d{6}$/.test(otp))throw Error('Revisa el celular y el código');
  const {id}=await mp.yape({phoneNumber,otp}).create();
  if(!id)throw Error('Código no válido');
  return {phone:phoneNumber,token:id};
}

