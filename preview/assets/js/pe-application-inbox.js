(async()=>{
'use strict';
const $=id=>document.getElementById(id),el=(tag,text)=>{const x=document.createElement(tag);if(text!==undefined)x.textContent=text;return x;};
const db=PEBackend.client(),role=document.body.dataset.audience;
let busy=false,allowed=false;
async function load(read=null){
 if(busy||!allowed)return;busy=true;$('notice-refresh').disabled=true;
 try{
  const r=await db.rpc('pe_notifications_qa',{p_read:read});if(r.error)throw Error(r.error.message);
  const rows=Array.isArray(r.data)?r.data:[];
  $('notice-list').replaceChildren(...rows.map(n=>{
   if(role==='rider')return PEPilot.notice(n,load);
   const a=el('article'),title=el('p',n.message),time=el('small',new Date(n.created_at).toLocaleString('es-PE',{timeZone:'America/Lima'}));
   a.append(title,time);if(!n.read_at){a.className='pe-notice-unread';const b=el('button','Marcar leída');b.type='button';b.onclick=()=>load(n.id);a.append(b);}return a;
  }));
  $('notice-status').textContent=rows.length?'':'Todavía no tienes avisos.';
 }catch(e){$('notice-status').textContent=e.message;}finally{busy=false;$('notice-refresh').disabled=false;}
}
try{
 const u=await db.auth.getUser(),r=await db.rpc('pe_my_role');
 if(u.error||!u.data?.user||r.error){location.replace(role==='rider'?'login.html':'portal.html');return;}
 allowed=r.data===role;
 if(!allowed&&role==='merchant'){const p=await db.rpc('pe_merchant_application_qa');allowed=!p.error&&['pending','review','approved','rejected'].includes(p.data?.review_status);}
 if(!allowed&&role==='rider'&&r.data==='customer'){
  const p=await db.rpc('pe_rider_me_qa');allowed=!p.error&&['pending','approved','rejected'].includes(p.data?.status);
 }
 if(!allowed){$('notice-status').textContent='No hay solicitud vinculada a esta cuenta.';return;}
 $('notice-refresh').onclick=()=>load();await load();
 setInterval(()=>{if(document.visibilityState==='visible')load();},15000);
}catch(e){$('notice-status').textContent=e.message;}
})();
