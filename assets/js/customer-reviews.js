(function(root){
'use strict';
const reviewDate=value=>{const d=new Date(value);if(Number.isNaN(+d))return '';const date=new Intl.DateTimeFormat('es-PE',{day:'numeric',month:'short',timeZone:'America/Lima'}).format(d).replace(/\./g,'');const time=new Intl.DateTimeFormat('es-PE',{hour:'numeric',minute:'2-digit',hour12:true,timeZone:'America/Lima'}).format(d);return date+' · '+time;};
const canReview=o=>o?.status==='delivered'&&(!o.restaurant_rating||(o.rider_assigned&&!o.rating));
const completedAt=o=>[...(o.history||[])].reverse().find(e=>e.status==='delivered')?.at||o.updated_at||o.created_at;
const nextReview=(rows,now,snoozed)=>rows.filter(o=>canReview(o)&&(!snoozed(o.id)||snoozed(o.id)<=now)).sort((a,b)=>new Date(completedAt(b))-new Date(completedAt(a)))[0];
if(typeof module!=='undefined'&&module.exports){module.exports={canReview,completedAt,nextReview,reviewDate};return;}
const assetRoot=document.currentScript?.src?new URL('../../',document.currentScript.src):new URL('https://pachaeats.com/preview/');
const node=(tag,cls,text)=>{const n=document.createElement(tag);if(cls)n.className=cls;if(text!==undefined)n.textContent=text;return n;};
const key=id=>'pe_review_later_v1:'+id;
function snooze(id,ms=6*3600000){try{localStorage.setItem(key(id),String(Date.now()+ms));}catch{}}
function snoozed(id){try{return Number(localStorage.getItem(key(id))||0);}catch{return 0;}}
let dialog=null,checking=false,hiddenAt=0,lastCheck=0;
function open(order,onSaved=()=>{}){
 if(!canReview(order)||dialog?.open||document.querySelector('dialog[open]'))return false;
 const d=node('dialog','pe-review-sheet');dialog=d;d.setAttribute('aria-labelledby','pe-review-title');
 const form=node('form','pe-review-form'),head=node('div','pe-review-head'),title=node('h2','','¿Cómo fue tu experiencia?');title.id='pe-review-title';
 const close=node('button','pe-review-close','×');close.type='button';close.setAttribute('aria-label','Cerrar');head.append(title,close);form.append(head);
 const brand=node('div','pe-review-brand'),logo=node('span','pe-review-logo',String(order.business_name||'Pacha Eats').trim().slice(0,1).toUpperCase());logo.setAttribute('aria-label',order.business_name||'Restaurante');const url=String(order.business_logo||'');
 if(url.startsWith('https://')||(/^assets\/img\//.test(url)&&!url.includes('..'))){const image=node('img','pe-review-logo-img');image.src=url.startsWith('https://')?url:new URL(url,assetRoot).href;image.alt=order.business_name||'Restaurante';image.onerror=()=>image.remove();image.onload=()=>{logo.textContent='';logo.append(image);};}
 brand.append(logo,node('span','pe-review-date',reviewDate(completedAt(order))));form.append(brand);
 const values={restaurant:null,rider:null},comments={};
 function group(role,label,existing){
  const field=node('fieldset','pe-review-group');field.append(node('legend','',label));
  if(existing){field.append(node('p','pe-review-rated','★ '+existing+' / 5 · Valoración enviada'));form.append(field);return;}
  const stars=node('div','pe-review-stars');stars.setAttribute('role','group');stars.setAttribute('aria-label',label);
  const comment=node('textarea','pe-review-comment');comment.placeholder='Déjanos tus comentarios (opcional)';comment.maxLength=500;comment.setAttribute('aria-label','Comentarios: '+label);comment.hidden=true;comments[role]=comment;
  for(let i=1;i<=5;i++){const b=node('button','pe-review-star');b.append(node('span','pe-star-shape'));b.type='button';b.setAttribute('aria-label',i+(i===1?' estrella':' estrellas'));b.setAttribute('aria-pressed','false');b.onclick=()=>{values[role]=i;Array.from(stars.children).forEach((s,j)=>{s.classList.toggle('is-filled',j<i);s.setAttribute('aria-pressed',String(j===i-1));});comment.hidden=i>3;if(i>3)comment.value='';save.disabled=false;};stars.append(b);}
  field.append(stars,comment);form.append(field);
 }
 group('restaurant','Restaurante',order.restaurant_rating);if(order.rider_assigned)group('rider','Repartidor',order.rating);
 const feedback=node('p','pe-review-feedback');feedback.setAttribute('role','status');const save=node('button','pe-review-submit','Enviar valoración');save.type='submit';save.disabled=true;const later=node('button','pe-review-later','En otro momento');later.type='button';form.append(feedback,save,later);d.append(form);document.body.append(d);
 let saving=false,sent=false;
 function postpone(){if(!saving)d.close();}
 close.onclick=postpone;later.onclick=postpone;d.addEventListener('cancel',e=>{if(saving)e.preventDefault();});d.addEventListener('close',()=>{if(!sent)snooze(order.id);d.remove();dialog=null;});
 form.onsubmit=async e=>{e.preventDefault();if(saving||(!values.restaurant&&!values.rider))return;saving=true;save.disabled=true;close.disabled=true;later.disabled=true;
  try{const r=await PEBackend.client().rpc('pe_customer_review_qa',{p_order:order.id,p_restaurant:values.restaurant,p_rider:values.rider,p_restaurant_comment:comments.restaurant?.value.trim()||null,p_rider_comment:comments.rider?.value.trim()||null});if(r.error||!r.data?.ok)throw Error(r.error?.message||'No se guardó la valoración');sent=true;snooze(order.id);d.close();onSaved();}catch(e){feedback.textContent='No pudimos guardar tu valoración. Intenta de nuevo.';save.disabled=false;}finally{saving=false;close.disabled=false;later.disabled=false;}
 };d.showModal();return true;
}
async function checkReminder(){
 if(checking||Date.now()-lastCheck<30000||document.visibilityState!=='visible'||document.querySelector('dialog[open]'))return;
 checking=true;lastCheck=Date.now();try{const db=PEBackend.client(),u=await db.auth.getUser();if(!u.data?.user||u.error)return;const role=await db.rpc('pe_my_role');if(role.error||role.data!=='customer')return;
 const rows=await db.rpc('pe_list_orders_qa',{p_business:null});if(rows.error||!Array.isArray(rows.data))return;const order=nextReview(rows.data,Date.now(),snoozed);if(order)open(order);
 }catch{}finally{checking=false;}
}
function startReminder(initial=true){
 // Check at home entry and when returning to the app, not on every status poll.
 if(initial)setTimeout(checkReminder,1000);
 document.addEventListener('visibilitychange',()=>{if(document.hidden)hiddenAt=Date.now();else if(Date.now()-hiddenAt>30000)checkReminder();});
 window.addEventListener('pageshow',e=>{if(e.persisted)checkReminder();});
}
function celebrate(o,onSaved){
 const key='pe_celebrated_v1:'+o.id;try{if(localStorage.getItem(key))return;localStorage.setItem(key,'1');}catch{}
 snooze(o.id,15*60000); // Let the customer eat; manual rating remains available immediately.
 const popup=node('section','pe-delivery-celebration');popup.setAttribute('role','status');const inner=node('div','pe-celebration-card');
 inner.append(node('span','pe-celebration-check','✓'),node('h2','','¡Disfruta tu pedido!'),node('p','','Gracias por elegir Pacha Eats.'));
 const rate=node('button','pe-review-submit','Calificar mi experiencia'),dismiss=node('button','pe-review-later','Continuar');rate.type=dismiss.type='button';if(canReview(o))inner.append(rate);inner.append(dismiss);popup.append(inner);document.body.append(popup);
 const colors=['#e21f0c','#e5a900','#15803d','#2563eb','#ec4899'];if(!matchMedia('(prefers-reduced-motion: reduce)').matches)for(let n=0;n<34;n++){const bit=node('i','pe-confetti');bit.style.setProperty('--x',((n*37)%100)+'%');bit.style.setProperty('--delay',((n%10)*45)+'ms');bit.style.setProperty('--spin',(n%2?1:-1)*(150+n*23)+'deg');bit.style.background=colors[n%colors.length];popup.append(bit);}
 const clear=()=>{clearTimeout(timer);popup.remove();};rate.onclick=()=>{clear();open(o,onSaved);};dismiss.onclick=clear;const timer=setTimeout(clear,12000);
}
root.PEReviews={canReview,open,startReminder,celebrate};
})(typeof window==='undefined'?globalThis:window);
