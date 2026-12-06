(function(){
  'use strict';
  const $=id=>document.getElementById(id),page=document.body.dataset.authPage;
  const next=new URLSearchParams(location.search).get('next');const afterLogin=next==='orders'?'../seguimiento-pedido.html':next==='addresses-cart'?'direcciones.html?from=cart':next==='addresses'?'direcciones.html':'perfil.html';
  const status=message=>{$('auth-status').textContent=message;};
  let db;
  try{db=window.PEBackend.client();}catch{status('Servicio de autenticación no disponible. Reintenta más tarde.');return;}
  async function customer(){
    const {data,error}=await db.auth.getUser();
    if(error||!data?.user) return null;
    const role=await db.rpc('pe_my_role');
    if(role.error||role.data!=='customer') throw new Error('Acceso reservado a clientes');
    return data.user;
  }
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
      try{if(!await customer())throw new Error();}catch{await db.auth.signOut({scope:'local'});status('No se pudo verificar una cuenta de cliente.');return;}
      location.replace(afterLogin);
    });});
    customer().then(u=>{if(u)location.replace(afterLogin);}).catch(()=>status('Esta cuenta no tiene acceso al portal de clientes.'));
  } else if(page==='register'){
    $('register-submit').disabled=false;status('');
    $('register-form').addEventListener('submit',e=>{e.preventDefault();withSubmit(e.currentTarget,async()=>{
      status('Registrando…');
      const {data,error}=await db.auth.signUp({email:$('email').value.trim(),password:$('password').value,options:{emailRedirectTo:new URL('login.html',location.href).href}});
      if(error){status(window.PEAuthErrors.message(error,true));return;}
      $('password').value='';
      if(data?.session){location.replace(afterLogin);return;}
      status('Si el registro está disponible, recibirás un correo para confirmar tu cuenta. Después inicia sesión.');
    });});
  } else if(page==='profile'){
    let user,savedName='';
    function renderName(name){savedName=name||'';$('profile-name').textContent=savedName||'Cliente';$('display-name').value=savedName;$('avatar').textContent=(savedName||'P').trim().split(/\s+/).slice(0,2).map(s=>s.charAt(0).toUpperCase()).join('');}
    function edit(){ $('display-name').value=savedName;$('profile-feedback').textContent='';$('profile-dialog').showModal();}
    $('edit-profile').onclick=edit;$('edit-profile-menu').onclick=edit;$('close-profile').onclick=()=>$('profile-dialog').close();
    async function init(){
      try{user=await customer();if(!user){location.replace('login.html');return;}
      const {data,error}=await db.from('pe_profiles').select('display_name').eq('id',user.id).single();
      if(error||!data)throw new Error();
      $('profile-email').textContent=user.email||'';
      renderName(data.display_name||'');
      $('profile-data').hidden=false;status('');
      try{const r=await db.rpc('pe_list_orders_qa',{p_business:null});if(!r.error&&Array.isArray(r.data)){$('active-count').textContent=String(r.data.filter(o=>!['delivered','rejected','cancelled'].includes(o.status)).length);$('order-count').textContent=String(r.data.length);}}catch{}
      }catch{status('No pudimos verificar el perfil. Vuelve a iniciar sesión.');}
    }
    $('profile-form').addEventListener('submit',e=>{e.preventDefault();withSubmit(e.currentTarget,async()=>{
      const current=await customer();if(!current||current.id!==user?.id)throw new Error();
      const name=$('display-name').value.trim();if(!name){status('Ingresa un nombre.');return;}
      const {data,error}=await db.from('pe_profiles').update({display_name:name}).eq('id',current.id).select('display_name').single();
      if(error||!data){$('profile-feedback').textContent='No se pudo guardar el nombre.';return;}renderName(data.display_name);$('profile-dialog').close();status('Datos actualizados.');
    });});
    $('logout').addEventListener('click',async()=>{try{const {error}=await db.auth.signOut({scope:'local'});if(error)throw new Error();location.replace('login.html');}catch{status('No se pudo cerrar la sesión. Reintenta.');}});
    init();
  }
})();