(function(root){'use strict';
async function mount(db,host){
 const form=host.querySelector('form'),input=form.querySelector('input'),img=host.querySelector('img'),status=host.querySelector('[role=status]'),button=form.querySelector('button');
 const bucket=db.storage.from('pe-profile-images');
 const show=async path=>{img.hidden=true;if(path){const r=await bucket.createSignedUrl(path,3600);if(r.error)throw r.error;img.src=r.data.signedUrl;img.hidden=false;}status.textContent=path?'Foto guardada.':'Aún no tienes foto de perfil.';};
 const restore=async()=>{try{const r=await db.rpc('pe_profile_photo_qa');if(r.error)throw r.error;await show(r.data);}catch(e){status.textContent='No se pudo consultar la foto. Reintenta.';}};
 form.onsubmit=async e=>{e.preventDefault();const file=input.files[0];if(!file)return;button.disabled=true;try{if(file.size>2097152)throw Error('La imagen debe pesar hasta 2 MB.');const [ext,mime]=root.PEMerchantImages.format(await file.arrayBuffer());const u=await db.auth.getUser();if(u.error||!u.data?.user)throw Error('Inicia sesión.');const path=u.data.user.id+'/'+crypto.randomUUID()+'.'+ext;const uploaded=await bucket.upload(path,file,{contentType:mime,upsert:false});if(uploaded.error)throw uploaded.error;const r=await db.rpc('pe_profile_photo_qa',{p_path:path});if(r.error)throw r.error;await show(r.data);form.reset();}catch(e){status.textContent=e.message||'No se pudo guardar la foto.';}finally{button.disabled=false;}};
 await restore();db.auth.onAuthStateChange(e=>{if(e==='SIGNED_IN')setTimeout(restore,0);if(e==='SIGNED_OUT'){img.hidden=true;img.removeAttribute('src');}});
}
root.PEProfilePhoto={mount};
function init(){const host=document.getElementById('profile-photo');if(!host||!root.PEBackend)return;try{mount(root.PEBackend.client(),host);}catch{host.querySelector('[role=status]').textContent='Inicia sesión para guardar tu foto.';}}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();
})(window);
