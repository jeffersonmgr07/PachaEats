(function(){
  'use strict';
  const $=id=>document.getElementById(id),page=document.body.dataset.authPage;
  // Keep analytics scripts off account pages. Flush only on a consented catalog visit.
  function record(name,method='email'){
    try{
      if(location.hostname!=='pachaeats.com'||localStorage.getItem('pe_ga_consent_v1')!=='yes')return;
      const key='pe_ga_actions_v1',rows=JSON.parse(sessionStorage.getItem(key)||'[]');
      rows.push([name,method,Date.now()]);
      sessionStorage.setItem(key,JSON.stringify(rows.slice(-12)));
    }catch{}
  }
  const target=new URLSearchParams(location.search).get('section');
  const section=['cashback','promos'].includes(target)?target:'';
  const suffix=section?'?section='+section:'';
  if(section)document.querySelectorAll('a[href="registro.html"],a[href="login.html"]').forEach(a=>a.href+=suffix);
  const next=new URLSearchParams(location.search).get('next');const afterLogin=next==='orders'?'../seguimiento-pedido.html':next==='addresses-cart'?'direcciones.html?from=cart':next==='addresses'?'direcciones.html':'perfil.html'+suffix;
  const status=message=>{$('auth-status').textContent=message;};
  const redirect='https://pachaeats.com/preview/clientes/login.html'+suffix;
  let db;
  try{db=window.PEBackend.client();}catch{status('Servicio de autenticación no disponible. Reintenta más tarde.');return;}
  async function customer(){
    if(page==='profile'){const session=await db.auth.getSession();if(session.error)throw session.error;if(!session.data?.session)return null;}
    const {data,error}=await db.auth.getUser();
    if(page==='profile'&&error)throw error;
    if(error||!data?.user) return null;
    const role=await db.rpc('pe_my_role');
    if(role.error||role.data!=='customer') throw new Error('Acceso reservado a clientes');
    return data.user;
  }
  async function finish(u){
    if(!u)return;
    try{await PEWhatsApp.ensure(db,u);location.replace(afterLogin);}
    catch{status('No se pudo comprobar tu WhatsApp. Reintenta el acceso.');}
  }
  if(page==='login'||page==='register')window.PESocialAuth?.mount({form:$(page==='login'?'login-form':'register-form'),db,role:'customer',status});
  async function withSubmit(form,fn){
    const button=form.querySelector('button[type=submit]');button.disabled=true;
    try{await fn();}catch{status('No pudimos completar la operación. Comprueba tus datos y conexión.');}finally{button.disabled=false;}
  }
  if(page==='login'){
    $('login-submit').disabled=false;status('');
    $('login-form').addEventListener('submit',e=>{e.preventDefault();withSubmit(e.currentTarget,async()=>{
      status('Iniciando sesión…');
      const {error}=await db.auth.signInWithPassword({email:$('email').value.trim(),password:$('password').value});
      if(error){status(window.PEAuthErrors.message(error));return;}
      $('password').value='';
      let u;try{u=await customer();if(!u)throw new Error();}catch{await db.auth.signOut({scope:'local'});status('No se pudo verificar una cuenta de cliente.');return;}
      record('login');await finish(u);
    });});
    (async()=>{await window.PESocialAuth?.complete(db,status);try{const u=await customer();
      if(u?.app_metadata?.provider==='google'&&Date.now()-Date.parse(u.last_sign_in_at)<120000){
        try{
          const stamp=String(Date.parse(u.last_sign_in_at));
          if(sessionStorage.getItem('pe_ga_google_visit')!==stamp&&localStorage.getItem('pe_ga_consent_v1')==='yes'){
            sessionStorage.setItem('pe_ga_google_visit',stamp);
            record(Math.abs(Date.parse(u.created_at)-Number(stamp))<10000?'sign_up':'login','google');
          }
        }catch{}
      }
      await finish(u);}catch{await db.auth.signOut({scope:'local'});status('Esta cuenta no tiene acceso al portal de clientes.');}})();
  } else if(page==='register'){
    PEWhatsApp.setup($('wa-country'),$('wa-number'));$('register-submit').disabled=false;status('');
    $('register-form').addEventListener('submit',e=>{e.preventDefault();withSubmit(e.currentTarget,async()=>{
      let whatsapp;
      try{whatsapp=PEWhatsApp.number($('wa-number').value,$('wa-country').value);}
      catch(e){status(e.message);$('wa-number').focus();return;}
      status('Registrando…');
      const {data,error}=await db.auth.signUp({email:$('email').value.trim(),password:$('password').value,options:{emailRedirectTo:redirect,data:{signup_app:'customer',signup_whatsapp:whatsapp,signup_country:$('wa-country').value,first_names:$('first-names').value.trim(),last_names:$('last-names').value.trim(),full_name:($('first-names').value.trim()+' '+$('last-names').value.trim())}}});
      if(error){status(window.PEAuthErrors.message(error,true));return;}
      $('password').value='';
      if(data?.session){record('sign_up');await finish(data.user);return;}
      if(data?.user?.identities?.length)record('registration_requested');window.PEConfirmEmail($('email').value.trim());status('Revisa tu bandeja de correo para confirmar tu cuenta y luego inicia sesión.');
    });});
  } else if(page==='profile'){
    let user,saved={};const form=$('profile-form'),lib=window.libphonenumber,feedback=t=>$('profile-feedback').textContent=t;
    function renderName(name){$('profile-name').textContent=name||'Cliente';$('avatar').textContent=(name||'P').trim().split(/\s+/).slice(0,2).map(s=>s.charAt(0).toUpperCase()).join('');$('profile-photo').dataset.initials=$('avatar').textContent;}
    function countries(){const codes=lib?.getCountries?.()||['PE'];const names=new Intl.DisplayNames(['es'],{type:'region'});return codes.map(c=>[c,String.fromCodePoint(...[...c].map(x=>127397+x.charCodeAt(0)))+' '+names.of(c)+' (+'+(lib?.getCountryCallingCode(c)||'51')+')']).sort((a,b)=>a[1].localeCompare(b[1],'es'));}
    function altPhone(){
      const different=$('different-phone').checked;
      $('alt-phone').hidden=!different;form.elements.phone.required=different;
    }
    $('different-phone').onchange=altPhone;
    function populate(){const n=(saved.display_name||'').trim().split(/\s+/);form.elements.first_names.value=saved.first_names||n[0]||'';form.elements.last_names.value=saved.last_names||n.slice(1).join(' ');form.elements.birth_date.value=saved.birth_date||'';form.elements.birth_date.max=new Date().toISOString().slice(0,10);form.elements.email.value=user.email||'';for(const k of ['phone','whatsapp']){const c=form.elements[k+'_country'];c.replaceChildren(...countries().map(([v,t])=>new Option(t,v)));c.value=saved[k+'_country']||'PE';const code=lib?.getCountryCallingCode(c.value)||'51';form.elements[k].value=(saved[k]||'').replace(new RegExp('^\\+'+code),'');}$('different-phone').checked=!!saved.phone&&saved.phone!==saved.whatsapp;altPhone();form.elements.promotions.checked=saved.promotions===true;}
    $('edit-profile-menu').onclick=()=>{populate();feedback('');$('profile-dialog').showModal();};$('edit-profile-card').onclick=$('edit-profile-menu').onclick;$('close-profile').onclick=()=>$('profile-dialog').close();
    const promos=$('promos-dialog'), entry=$('entry-dialog'),action=$('entry-action'),message=$('entry-message');
    let returnToPromo=false,entered=false;
    for(const d of [promos,entry])d.querySelector('[data-dismiss]').onclick=()=>d.close();
    async function participation(join){
      const r=await db.rpc('pe_launch_promo',{p_join:join});
      if(r.error||!['entered','incomplete','ready'].includes(r.data))throw Error();
      if(r.data==='entered'){if(join&&!entered)record('promo_entry');
        entered=true;
        $('promo-entry').textContent='¡Ya estás participando!';
        $('promo-register').disabled=true;
        $('promo-register').style.cursor='default';
      }
      return r.data;
    }
    $('open-promos').onclick=()=>{
      promos.showModal();
      participation(false).catch(()=>{$('promo-entry').textContent='Consulta tu participación al registrarte.'});
    };
    $('promo-register').onclick=()=>{
      if(entered)return;
      action.textContent='Participar';
      message.textContent='Para registrarte solo necesitas completar tu perfil. Participa por un combo de hamburguesas y alitas.';
      entry.showModal();
    };
    action.onclick=async()=>{
      if(entered){entry.close();return}
      if(action.textContent==='Completar mi perfil'){
        entry.close();promos.close();returnToPromo=true;$('edit-profile-menu').click();return;
      }
      action.disabled=true;
      try{
        const result=await participation(true);
        if(result==='entered'){message.textContent='¡Ya estás participando!';action.textContent='Entendido';}
        else{message.textContent='Completa tu perfil con tus nombres, apellidos, correo y WhatsApp para participar.';action.textContent='Completar mi perfil';}
      }catch{message.textContent='No pudimos confirmar tu inscripción. Vuelve a intentarlo.';action.textContent='Reintentar';}
      finally{action.disabled=false;}
    };
    $('profile-dialog').addEventListener('close',()=>{if(returnToPromo){returnToPromo=false;$('open-promos').click()}});
    async function init(){$('retry-profile').hidden=true;status('Verificando sesión…');try{user=await customer();if(!user){location.replace('login.html'+suffix);return;}saved=await PEWhatsApp.ensure(db,user);renderName(saved.display_name);$('profile-data').hidden=false;await window.PECashback?.load(db);if(section&&!location.search.includes("edit="))$("open-"+section).click();if(new URLSearchParams(location.search).get('edit')==='profile')$('edit-profile-menu').click();if(new URLSearchParams(location.search).get('edit')==='photo')document.querySelector('[data-photo-edit]')?.click();status('');try{const r=await db.rpc('pe_list_orders_qa',{p_business:null});if(!r.error&&Array.isArray(r.data)){$('active-count').textContent=String(r.data.filter(o=>!['delivered','rejected','cancelled'].includes(o.status)).length);$('order-count').textContent=String(r.data.length);}}catch{}}catch{status('No pudimos cargar el perfil. Comprueba tu conexión y reintenta.');$('retry-profile').hidden=false;}}
    form.addEventListener('submit',e=>{e.preventDefault();withSubmit(form,async()=>{try{const current=await customer();if(!current||current.id!==user?.id)throw Error('La sesión cambió.');const x=Object.fromEntries(new FormData(form));x.promotions=form.elements.promotions.checked;const email=x.email.trim();delete x.email;x.whatsapp=PEWhatsApp.number(x.whatsapp,x.whatsapp_country);
    if($('different-phone').checked){x.phone=PEWhatsApp.number(x.phone,x.phone_country);}
    else{x.phone=x.whatsapp;x.phone_country=x.whatsapp_country;}
    const r=await db.rpc('pe_customer_details_qa',{p_data:x});if(r.error)throw Error(r.error.message);saved=r.data;renderName(saved.display_name);let msg='Datos actualizados.';if(email.toLowerCase()!==(user.email||'').toLowerCase()){const r=await db.auth.updateUser({email},{emailRedirectTo:redirect});if(r.error){feedback('Perfil guardado; no se pudo solicitar el cambio de correo: '+r.error.message);return;}msg='Datos guardados. Confirma el cambio de correo desde tu bandeja.';}$('profile-dialog').close();status(msg);}catch(e){feedback(e.message);}});});
    $('logout').addEventListener('click',async()=>{try{try{await db.rpc('pe_push_device_qa',{p_disable:true});}catch{}try{await window.Capacitor?.Plugins?.PushNotifications?.unregister?.();}catch{}const {error}=await db.auth.signOut({scope:'local'});if(error)throw new Error();location.replace('login.html');}catch{status('No se pudo cerrar la sesión. Reintenta.');}});
    $('retry-profile').onclick=init;init();
  }
})();
