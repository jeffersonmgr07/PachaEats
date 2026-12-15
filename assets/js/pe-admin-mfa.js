(function(){
  'use strict';
  // Enrollment is allowed only for a server-verified password-authenticated admin.
  async function verify({db,form,status}){
    const eligible=await db.rpc('pe_admin_mfa_eligible');
    if(eligible.error||eligible.data!==true)throw Error('Cuenta sin permiso administrativo o verificación no habilitada.');
    const level=await db.auth.mfa.getAuthenticatorAssuranceLevel();
    if(level.error)throw Error('No se pudo consultar la seguridad de tu cuenta.');
    if(level.data.currentLevel==='aal2')return true;
    const factors=await db.auth.mfa.listFactors();
    if(factors.error)throw Error('No se pudieron consultar los factores de seguridad.');
    let factor=factors.data.totp.find(x=>x.status==='verified'),pending;
    if(!factor){
      // Remove only unverified TOTP enrollments left by interrupted attempts.
      for(const x of factors.data.all.filter(x=>x.factor_type==='totp'&&x.status==='unverified')){
        const result=await db.auth.mfa.unenroll({factorId:x.id});if(result.error)throw Error('No se pudo reiniciar la configuración del autenticador.');
      }
      const result=await db.auth.mfa.enroll({factorType:'totp',friendlyName:'Pacha Eats Admin'});
      if(result.error)throw Error('No se pudo configurar el autenticador.');
      pending=result.data;factor={id:pending.id};
    }
    const panel=document.createElement('section');panel.className='pe-mfa-panel';
    const title=document.createElement('h2');title.textContent=pending?'Configura tu autenticador':'Verificación en dos pasos';panel.append(title);
    const description=document.createElement('p');description.textContent=pending?'Escanea el código con Google Authenticator u otra aplicación TOTP y escribe los seis dígitos.':'Introduce los seis dígitos de tu aplicación de autenticación.';panel.append(description);
    if(pending){
      const secret=document.createElement('p');secret.textContent='Clave para configuración manual: '+pending.totp.secret;secret.style.overflowWrap='anywhere';
      const qr=document.createElement('img');qr.alt='Código QR para configurar el autenticador';qr.src=pending.totp.qr_code;qr.style.maxWidth='180px';panel.append(qr,secret);
    }
    const label=document.createElement('label');label.textContent='Código de verificación';
    const input=document.createElement('input');input.inputMode='numeric';input.autocomplete='one-time-code';input.maxLength=6;input.pattern='[0-9]{6}';label.append(input);panel.append(label);
    const button=document.createElement('button');button.type='button';button.className='primary wide';button.textContent='Verificar código';panel.append(button);
    const cancel=document.createElement('button');cancel.type='button';cancel.className='wide';cancel.textContent='Cancelar y cerrar sesión';panel.append(cancel);
    const feedback=document.createElement('p');feedback.setAttribute('role','status');panel.append(feedback);
    form.hidden=true;form.after(panel);input.focus();
    return new Promise((resolve,reject)=>{
      let busy=false;
      async function submit(){
        if(busy)return;if(!/^[0-9]{6}$/.test(input.value)){feedback.textContent='Ingresa un código de seis dígitos.';return;}
        busy=true;button.disabled=cancel.disabled=true;feedback.textContent='Verificando…';
        try{
          const r=await db.auth.mfa.challengeAndVerify({factorId:factor.id,code:input.value});
          if(r.error)throw Error('Código incorrecto o vencido. Intenta con el código actual.');
          const a=await db.auth.mfa.getAuthenticatorAssuranceLevel();
          if(a.error||a.data.currentLevel!=='aal2')throw Error('No se pudo confirmar la verificación.');
          panel.remove();resolve(true);
        }catch(e){feedback.textContent=e.message;input.value='';input.focus();}
        finally{busy=false;button.disabled=cancel.disabled=false;}
      }
      button.onclick=submit;input.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();submit();}};
      cancel.onclick=async()=>{if(busy)return;busy=true;await db.auth.signOut({scope:'local'});panel.remove();form.hidden=false;reject(Error('Sesión cancelada.'));};
    });
  }
  window.PEAdminMFA=Object.freeze({verify});
})();
