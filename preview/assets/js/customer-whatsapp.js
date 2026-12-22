(function(root){
 'use strict';
 const lib=root.libphonenumber;
 const code=c=>c==='PE'?'51':lib?.getCountryCallingCode(c);
 function valid(value,country){
  if(!/^[+][1-9][0-9]{6,14}$/.test(value||'')||!country)return false;
  if(country==='PE'||value.startsWith('+51'))return country==='PE'&&/^[+]519[0-9]{8}$/.test(value);
  try{return !!code(country)&&value.startsWith('+'+code(country))&&lib.isValidPhoneNumber(value);}catch{return false;}
 }
 function number(raw,country){
  const clean=String(raw||'').replace(/[\s()-]/g,'');
  const n=clean.startsWith('+')?clean:'+'+code(country)+clean;
  if(!valid(n,country))throw Error(country==='PE'?'Ingresa un WhatsApp peruano de 9 dígitos que empiece en 9.':'Revisa el país y el número de WhatsApp.');
  return n;
 }
 if(typeof module!=='undefined'&&module.exports){module.exports={valid,number};return;}
 function setup(select,input,country='PE',value=''){
  const names=new Intl.DisplayNames(['es'],{type:'region'});
  const options=(lib?.getCountries()||['PE']).map(c=>new Option(names.of(c)+' +'+code(c),c)).sort((a,b)=>a.text.localeCompare(b.text,'es'));
  for(const o of options)o.text=String.fromCodePoint(...[...o.value].map(x=>127397+x.charCodeAt(0)))+' '+o.text;
  select.replaceChildren(...options);select.value=country;
  if(!select.value)select.value='PE';
  input.value=value.replace(new RegExp('^[+]'+code(select.value)),'');
  const hint=()=>input.placeholder=select.value==='PE'?'9 dígitos, por ejemplo 912345678':'Número sin código de país';
  select.onchange=hint;hint();
 }
 function promptContact(db,u,saved,first,last){
  return new Promise(resolve=>{
   const d=document.createElement('dialog');
   d.style.cssText='position:fixed;inset:0;margin:auto;width:min(92vw,400px);max-height:85dvh;overflow:auto;box-sizing:border-box;background:white;color:#222;border:0;border-radius:22px;padding:22px;font:16px system-ui;box-shadow:0 14px 64px #0004';
   d.innerHTML='<form style="display:grid;gap:12px"><strong style="font-size:22px">Completa tu cuenta</strong><span>Usaremos tu WhatsApp para coordinar las entregas. Si el celular que aparece es tu WhatsApp, confírmalo.</span><label>Nombres<input name="given" required maxlength="60" autocomplete="given-name"></label><label>Apellidos<input name="family" required maxlength="60" autocomplete="family-name"></label><label>País<select name="country"></select></label><label>WhatsApp<input type="tel" name="mobile" required maxlength="24" autocomplete="tel-national"></label><small role="alert" style="color:#a5190b"></small><button type="submit" style="background:#e21f0c;color:#fff;border:0;border-radius:14px;font:600 16px system-ui;padding:14px">Guardar y continuar</button><button type="button" style="border:0;background:white;color:#444;padding:12px">Cerrar sesión</button></form>';
   const form=d.querySelector('form'),f=form.elements,err=d.querySelector('small'),submit=form.querySelector('button'),exit=form.querySelector('[type=button]');
   for(const el of form.querySelectorAll('input,select'))el.style.cssText='display:block;width:100%;box-sizing:border-box;margin-top:4px;padding:12px;border:1px solid #bbb;border-radius:12px;background:white;color:#222;font:16px system-ui';
   f.given.value=first;f.family.value=last;
   if(first&&last){f.given.parentNode.hidden=true;f.family.parentNode.hidden=true;}
   setup(f.country,f.mobile,saved.phone_country||'PE',saved.phone||'');
   exit.onclick=async()=>{await db.auth.signOut({scope:'local'});location.replace(new URL(location.pathname.includes('/clientes/')?'login.html':'clientes/login.html',location.href));};
   form.onsubmit=async event=>{
    event.preventDefault();submit.disabled=exit.disabled=true;
    try{
     const whatsapp=number(f.mobile.value,f.country.value);
     if((await db.auth.getUser()).data.user?.id!==u.id)throw Error('La sesión cambió. Vuelve a ingresar.');
     const r=await db.rpc('pe_customer_details_qa',{p_data:{...saved,first_names:f.given.value.trim(),last_names:f.family.value.trim(),whatsapp,whatsapp_country:f.country.value}});
     if(r.error||r.data?.whatsapp!==whatsapp)throw Error(r.error?.message||'No se pudo guardar. Intenta de nuevo.');
     d.close();d.remove();resolve(r.data);
    }catch(e){err.textContent=e.message;}finally{submit.disabled=exit.disabled=false;}
   };
   d.addEventListener('cancel',e=>e.preventDefault());document.body.append(d);d.showModal();
  });
 }
 async function ensure(db,u){
  const r=await db.rpc('pe_customer_details_qa');
  if(r.error)throw Error('No se pudo consultar tu perfil.');
  const saved=r.data||{},m=u.user_metadata||{};
  if(valid(saved.whatsapp,saved.whatsapp_country))return saved;
  const parts=String(saved.display_name||m.full_name||m.name||'').trim().split(/\s+/);
  const first=String(saved.first_names||m.first_names||m.given_name||parts[0]||'').trim().slice(0,60);
  const last=String(saved.last_names||m.last_names||m.family_name||parts.slice(1).join(' ')).trim().slice(0,60);
  if(!saved.whatsapp&&first&&last&&valid(m.signup_whatsapp,m.signup_country)){
   const seed=await db.rpc('pe_customer_details_qa',{p_data:{...saved,first_names:first,last_names:last,whatsapp:m.signup_whatsapp,whatsapp_country:m.signup_country}});
   if(!seed.error&&seed.data?.whatsapp===m.signup_whatsapp)return seed.data;
  }
  return promptContact(db,u,saved,first,last);
 }
 root.PEWhatsApp={setup,number,ensure};
 if(document.body.dataset.authPage)return;
 const db=root.PEBackend.client();
 root.peContactReady=(async()=>{
  const result=await db.auth.getSession();
  const user=result.data?.session?.user;
  if(user&&(await db.rpc('pe_my_role')).data==='customer')await ensure(db,user);
  return true;
 })().catch(()=>false);
})(window);
