(function(){
'use strict';
const $=id=>document.getElementById(id),status=text=>{$('tt-status').textContent=text;};
const base='https://wxuovtlutdxudjztxqog.supabase.co/functions/v1/tiktok-auth';
const store='pe_tiktok_sandbox_pending_v1',valid=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
const hex=bytes=>Array.from(bytes,x=>x.toString(16).padStart(2,'0')).join('');
const read=()=>{try{return JSON.parse(sessionStorage.getItem(store)||'null');}catch{return null;}};
const write=v=>sessionStorage.setItem(store,JSON.stringify(v));
let pending=read(),db,busy=false;
const fromUrl=new URLSearchParams(location.hash.slice(1)).get('proof');
if(location.hash.startsWith('#proof=')){history.replaceState(null,'',location.pathname+location.search);if(valid(fromUrl)&&pending&&valid(pending.verifier)){pending={...pending,proof:fromUrl,received:Date.now()};write(pending);}else{pending=null;sessionStorage.removeItem(store);status('No encontramos el inicio de esta prueba. Inicia nuevamente desde esta pantalla.');}}
try{db=window.PEBackend.client();}catch{status('Servicio de autenticación no disponible.');return;}
function hasProof(){return pending&&valid(pending.verifier)&&valid(pending.proof)&&Date.now()-pending.received<15*60*1000;}
async function refresh(){
 if(!hasProof()){if(pending?.proof){sessionStorage.removeItem(store);pending=null;status('La prueba venció. Inicia nuevamente.');}$('tt-start').hidden=false;$('tt-verified').hidden=true;return;}
 $('tt-start').hidden=true;$('tt-verified').hidden=false;$('tt-account').hidden=true;$('tt-email-section').hidden=false;
 const {data,error}=await db.auth.getUser();if(error||!data?.user)return;
 const user=data.user;const role=await db.rpc('pe_my_role');
 if(role.error||role.data!=='customer'){status('Esta sesión no pertenece a un cliente. Utiliza otra cuenta de cliente.');return;}
 if(!user.email||!user.email_confirmed_at){status('Confirma tu correo electrónico antes de vincular TikTok.');return;}
 $('tt-account-email').textContent=user.email;$('tt-account').hidden=false;$('tt-email-section').hidden=true;status('Confirma la vinculación de ambas cuentas.');
}
$('tt-start-button').onclick=async()=>{if(busy)return;busy=true;try{const verifier=hex(crypto.getRandomValues(new Uint8Array(32)));const challenge=hex(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(verifier))));write({verifier});location.assign(base+'/start?challenge='+challenge);}catch{status('No pudimos iniciar la prueba.');busy=false;}};
$('tt-email-form').onsubmit=async e=>{e.preventDefault();if(busy||!hasProof())return;busy=true;try{const email=$('tt-email').value.trim();const {error}=await db.auth.signInWithOtp({email,options:{emailRedirectTo:'https://pachaeats.com/preview/clientes/login.html'}});status(error?'No se pudo enviar el enlace. Revisa el correo o inténtalo más tarde.':'Revisa tu correo. Abre el enlace en este navegador y vuelve a esta pestaña.');}catch{status('No se pudo enviar el enlace.');}finally{busy=false;}};
$('tt-refresh').onclick=()=>refresh().catch(()=>status('No se pudo comprobar tu sesión.'));
$('tt-link').onclick=async()=>{if(busy||!hasProof())return;busy=true;$('tt-link').disabled=true;try{const {data}=await db.auth.getSession();const session=data?.session;if(!session)throw Error('Inicia sesión y confirma tu correo.');const {data:u}=await db.auth.getUser();if(!u?.user||u.user.email!==$('tt-account-email').textContent)throw Error('La cuenta cambió. Actualiza la verificación.');const response=await fetch(base+'/link',{method:'POST',headers:{'Content-Type':'application/json',Authorization:'Bearer '+session.access_token},body:JSON.stringify({proof:pending.proof,verifier:pending.verifier}),cache:'no-store'});const result=await response.json();if(!response.ok||result.status!=='linked'){const msgs={expired:'La prueba venció. Vuelve a iniciar con TikTok.',conflict:'Esta cuenta de TikTok o de cliente ya está vinculada a otra cuenta.',customer_required:'Necesitas una cuenta de cliente con correo confirmado.',auth:'La sesión no es válida. Inicia sesión nuevamente.'};if(result.error==='expired'){sessionStorage.removeItem(store);pending=null;await refresh();}throw Error(msgs[result.error]||'No se pudo vincular TikTok. Reintenta.');}sessionStorage.removeItem(store);pending=null;location.replace('perfil.html');}catch(e){status(e.message||'No se pudo vincular TikTok.');}finally{busy=false;$('tt-link').disabled=false;}};
window.addEventListener('focus',()=>{if(!busy)refresh().catch(()=>{});});
refresh().catch(()=>status('No se pudo comprobar tu sesión.'));
})();
