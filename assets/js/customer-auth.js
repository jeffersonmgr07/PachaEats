(function(){
  'use strict';
  const $=id=>document.getElementById(id),page=document.body.dataset.authPage;
  const next=new URLSearchParams(location.search).get('next');const afterLogin=next==='orders'?'../seguimiento-pedido.html':next==='addresses-cart'?'direcciones.html?from=cart':next==='addresses'?'direcciones.html':'perfil.html';
  const status=message=>{$('auth-status').textContent=message;};
  const redirect='https://pachaeats.com/preview/clientes/login.html';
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
  async function seedName(u){const meta=u.user_metadata||{},n=String(meta.first_names||meta.given_name||'').trim(),a=String(meta.last_names||meta.family_name||'').trim(),full=String(meta.full_name||meta.name||'').trim();const parts=full.split(/\s+/);const first=(n||parts[0]||'').slice(0,60),last=(a||parts.slice(1).join(' ')).slice(0,60);if(!first||!last)return;const existing=await db.rpc('pe_customer_details_qa');if(existing.error||existing.data?.display_name)return;await db.rpc('pe_customer_details_qa',{p_data:{first_names:first,last_names:last}});}
  async function finish(u){if(u){try{await seedName(u);}catch{}location.replace(afterLogin);}}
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
      await finish(u);
    });});
    (async()=>{await window.PESocialAuth?.complete(db,status);try{await finish(await customer());}catch{await db.auth.signOut({scope:'local'});status('Esta cuenta no tiene acceso al portal de clientes.');}})();
  } else if(page==='register'){
    $('register-submit').disabled=false;status('');
    $('register-form').addEventListener('submit',e=>{e.preventDefault();withSubmit(e.currentTarget,async()=>{
      status('Registrando…');
      const {data,error}=await db.auth.signUp({email:$('email').value.trim(),password:$('password').value,options:{emailRedirectTo:redirect,data:{first_names:$('first-names').value.trim(),last_names:$('last-names').value.trim(),full_name:($('first-names').value.trim()+' '+$('last-names').value.trim())}}});
      if(error){status(window.PEAuthErrors.message(error,true));return;}
      $('password').value='';
      if(data?.session){await finish(data.user);return;}
      status('Revisa tu bandeja de correo para confirmar tu cuenta y luego inicia sesión.');
    });});
  } else if(page==='profile'){
    let user,saved={};const form=$('profile-form'),lib=window.libphonenumber,feedback=t=>$('profile-feedback').textContent=t;
    function renderName(name){$('profile-name').textContent=name||'Cliente';$('avatar').textContent=(name||'P').trim().split(/\s+/).slice(0,2).map(s=>s.charAt(0).toUpperCase()).join('');$('profile-photo').dataset.initials=$('avatar').textContent;}
    function countries(){const codes=lib?.getCountries?.()||['PE'];const names=new Intl.DisplayNames(['es'],{type:'region'});return codes.map(c=>[c,String.fromCodePoint(...[...c].map(x=>127397+x.charCodeAt(0)))+' '+names.of(c)+' (+'+(lib?.getCountryCallingCode(c)||'51')+')']).sort((a,b)=>a[1].localeCompare(b[1],'es'));}
    function populate(){const n=(saved.display_name||'').trim().split(/\s+/);form.elements.first_names.value=saved.first_names||n[0]||'';form.elements.last_names.value=saved.last_names||n.slice(1).join(' ');form.elements.birth_date.value=saved.birth_date||'';form.elements.birth_date.max=new Date().toISOString().slice(0,10);form.elements.email.value=user.email||'';for(const k of ['phone','whatsapp']){const c=form.elements[k+'_country'];c.replaceChildren(...countries().map(([v,t])=>new Option(t,v)));c.value=saved[k+'_country']||'PE';const code=lib?.getCountryCallingCode(c.value)||'51';form.elements[k].value=(saved[k]||'').replace(new RegExp('^\\+'+code),'');}form.elements.promotions.checked=saved.promotions===true;}
    $('edit-profile-menu').onclick=()=>{populate();feedback('');$('profile-dialog').showModal();};$('edit-profile-card').onclick=$('edit-profile-menu').onclick;$('close-profile').onclick=()=>$('profile-dialog').close();
    async function init(){$('retry-profile').hidden=true;status('Verificando sesión…');try{user=await customer();if(!user){location.replace('login.html');return;}await seedName(user);const r=await db.rpc('pe_customer_details_qa');if(r.error)throw Error(r.error.message);saved=r.data;renderName(saved.display_name);$('profile-data').hidden=false;await window.PECashback?.load(db);if(new URLSearchParams(location.search).get('edit')==='profile')$('edit-profile-menu').click();if(new URLSearchParams(location.search).get('edit')==='photo')document.querySelector('[data-photo-edit]')?.click();status('');try{const r=await db.rpc('pe_list_orders_qa',{p_business:null});if(!r.error&&Array.isArray(r.data)){$('active-count').textContent=String(r.data.filter(o=>!['delivered','rejected','cancelled'].includes(o.status)).length);$('order-count').textContent=String(r.data.length);}}catch{}}catch{status('No pudimos cargar el perfil. Comprueba tu conexión y reintenta.');$('retry-profile').hidden=false;}}
    form.addEventListener('submit',e=>{e.preventDefault();withSubmit(form,async()=>{try{const current=await customer();if(!current||current.id!==user?.id)throw Error('La sesión cambió.');const x=Object.fromEntries(new FormData(form));x.promotions=form.elements.promotions.checked;const email=x.email.trim();delete x.email;for(const k of ['phone','whatsapp']){const n=x[k].replace(/[\s()-]/g,'');if(n&&!lib?.getCountries)throw Error('Recarga el selector internacional antes de guardar números.');if(n&&!/^\d{4,15}$/.test(n))throw Error('Ingresa un número nacional válido.');x[k]=n?'+'+lib.getCountryCallingCode(x[k+'_country'])+n:'';}const r=await db.rpc('pe_customer_details_qa',{p_data:x});if(r.error)throw Error(r.error.message);saved=r.data;renderName(saved.display_name);let msg='Datos actualizados.';if(email.toLowerCase()!==(user.email||'').toLowerCase()){const r=await db.auth.updateUser({email},{emailRedirectTo:redirect});if(r.error){feedback('Perfil guardado; no se pudo solicitar el cambio de correo: '+r.error.message);return;}msg='Datos guardados. Confirma el cambio de correo desde tu bandeja.';}$('profile-dialog').close();status(msg);}catch(e){feedback(e.message);}});});
    $('logout').addEventListener('click',async()=>{try{try{await db.rpc('pe_push_device_qa',{p_disable:true});}catch{}try{await window.Capacitor?.Plugins?.PushNotifications?.unregister?.();}catch{}const {error}=await db.auth.signOut({scope:'local'});if(error)throw new Error();location.replace('login.html');}catch{status('No se pudo cerrar la sesión. Reintenta.');}});
    $('retry-profile').onclick=init;init();
  }
})();
