(function(root){
'use strict';
function videoId(input){
 const s=String(input||'').trim();if(!s)return null;
 if(/^[A-Za-z0-9_-]{11}$/.test(s))return s;
 try{
  const u=new URL(s);if(u.protocol!=='https:'||u.username||u.password||u.port)return null;
  const host=u.hostname.toLowerCase(),parts=u.pathname.split('/').filter(Boolean);
  let id=null;
  if(host==='youtu.be'&&parts.length===1)id=parts[0];
  else if(['youtube.com','www.youtube.com','m.youtube.com'].includes(host)){
   if(u.pathname==='/watch')id=u.searchParams.get('v');
   else if(parts.length===2&&['shorts','embed','live'].includes(parts[0]))id=parts[1];
  }
  return typeof id==='string'&&/^[A-Za-z0-9_-]{11}$/.test(id)?id:null;
 }catch{return null;}
}
if(typeof module!=='undefined'&&module.exports){module.exports={videoId};return;}
const $=id=>document.getElementById(id),el=(tag,text)=>{const x=document.createElement(tag);if(text!==undefined)x.textContent=text;return x;};
const admin=document.body.dataset.audience==='admin';
const db=root.PEBackend?.client();let busy=false,seq=0;
const status=msg=>{$('academy-status').textContent=msg;};
function audience(){return admin?$('academy-audience').value:document.body.dataset.audience;}
async function request(args={}){
 const r=await db.rpc('pe_academy_qa',{p_audience:audience(),...args});if(r.error)throw Error(r.error.message);return r.data;
}
function paint(rows){
 const out=$('academy-list');out.replaceChildren();
 if(!admin){const ready=rows.filter(x=>x.published);$('academy-progress').textContent=ready.length?ready.filter(x=>x.completed).length+' de '+ready.length+' lecciones disponibles completadas':'Los videos se publicarán próximamente.';}
 for(const l of rows){
  const card=el('article');card.append(el('h2',l.title),el('p',l.description));
  if(admin){
   const form=el('form'),label=el('label','Enlace de YouTube'),input=el('input');input.type='url';input.placeholder='https://www.youtube.com/watch?v=…';input.value=l.youtube_id?'https://www.youtube.com/watch?v='+l.youtube_id:'';label.append(input);
   const checkLabel=el('label'),check=el('input');check.type='checkbox';check.checked=l.published;checkLabel.className='pe-academy-check';checkLabel.append(check,document.createTextNode(' Publicar para los usuarios'));
   const b=el('button','Guardar');b.className='primary';form.append(label,checkLabel,b);
   form.onsubmit=async e=>{e.preventDefault();const id=videoId(input.value);if((input.value.trim()&&!id)||(check.checked&&!id)){status('Ingresa un enlace válido de YouTube antes de publicar.');return;}await mutate({p_mode:'save',p_lesson:l.id,p_youtube:id,p_publish:check.checked},b);};
   card.append(el('small',l.published?'Publicado':'Borrador'),form);
  }else if(l.published&&videoId(l.youtube_id)){
   const a=el('a','Ver video en YouTube');a.href='https://www.youtube.com/watch?v='+l.youtube_id;a.target='_blank';a.rel='noopener noreferrer';a.className='primary pe-academy-link';
   const b=el('button',l.completed?'Completada ✓':'Marcar como completada');b.type='button';b.disabled=l.completed;b.onclick=()=>mutate({p_mode:'complete',p_lesson:l.id},b);card.append(a,b);
  }else card.append(el('small','Próximamente'));
  out.append(card);
 }
}
async function mutate(args,button){
 if(busy)return;busy=true;button.disabled=true;const current=audience();if(admin)$('academy-audience').disabled=true;
 try{const rows=await request(args);if(audience()===current)paint(rows);status(args.p_mode==='save'?'Cambios guardados.':'Progreso registrado.');}catch(e){status(e.message);}finally{busy=false;button.disabled=false;if(admin)$('academy-audience').disabled=false;}
}
async function load(){
 const now=++seq;$('academy-list').replaceChildren();status('Cargando…');
 try{const rows=await request();if(now!==seq)return;paint(rows);status('');}catch(e){if(now===seq)status(e.message);}
}
if(admin)$('academy-audience').onchange=load;
$('academy-refresh').onclick=load;
load();
})(typeof window==='undefined'?globalThis:window);
