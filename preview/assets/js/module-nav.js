(function(){'use strict';const view=new URLSearchParams(location.search).get('view');const admin=document.getElementById('admin-view-title');const finance=document.body.dataset.finance==='rider';if(admin||finance){const allowed=admin?['summary','orders','businesses','config','audit']:['history','payout','score','benefits'];const selected=allowed.includes(view)?view:allowed[0];document.querySelectorAll('[data-view]').forEach(x=>x.hidden=x.dataset.view!==selected);if(admin)admin.textContent=({summary:'Resumen del negocio',orders:'Gestión de pedidos',businesses:'Gestión de restaurantes',config:'Configuración',audit:'Auditoría'})[selected];if(finance)document.querySelector('header h1').textContent=({history:'Mis ingresos',payout:'Datos de cobro',score:'Mi puntuación',benefits:'Beneficios'})[selected];}const rv=document.querySelectorAll('[data-rider-view]');if(rv.length){function showRiderView(){const v=new URLSearchParams(location.search).get('view'),selected=['account','vehicle','notifications'].includes(v)?v:'services';rv.forEach(x=>x.classList.toggle('pe-view-hidden',!x.dataset.riderView.split(' ').includes(selected)));document.querySelector('header h1').textContent=({services:'Mis servicios',account:'Mi perfil',vehicle:'Mi vehículo',notifications:'Notificaciones'})[selected];document.querySelectorAll('.pe-module-nav a').forEach(a=>{const u=new URL(a.href,location.href);if(u.pathname===location.pathname){if((u.searchParams.get('view')||'services')===selected)a.setAttribute('aria-current','page');else a.removeAttribute('aria-current');}});}showRiderView();document.querySelectorAll('.pe-module-nav a').forEach(a=>{const u=new URL(a.href,location.href);if(u.pathname===location.pathname)a.addEventListener('click',e=>{if(e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;e.preventDefault();history.pushState({},'',u);showRiderView();window.scrollTo(0,0);});});window.addEventListener('popstate',showRiderView);}document.querySelectorAll('.pe-module-nav').forEach(m=>{for(const a of m.querySelectorAll('a')){const u=new URL(a.href,location.href);if(u.pathname===location.pathname&&u.searchParams.get('view')===view&&u.searchParams.get('kind')===new URLSearchParams(location.search).get('kind'))a.setAttribute('aria-current','page');}m.addEventListener('click',e=>{if(e.target.closest('a,button'))m.open=false;});document.addEventListener('click',e=>{if(!m.contains(e.target))m.open=false;});document.addEventListener('keydown',e=>{if(e.key==='Escape')m.open=false;});});document.querySelectorAll('[data-session-exit]').forEach(b=>b.onclick=async()=>{try{const db=PEBackend.client();try{await db.rpc('pe_push_device_qa',{p_disable:true});}catch{}try{await window.Capacitor?.Plugins?.PushNotifications?.unregister?.();}catch{}await db.auth.signOut({scope:'local'});location.replace(b.dataset.loginUrl||'login.html');}catch{alert('No se pudo cerrar la sesión.');}});})();

// Reuse the existing links so role-specific URLs and logout handlers survive.
for (const nav of document.querySelectorAll('.pe-module-nav > nav')) {
 const group=nav.querySelector('.pe-nav-group');
 if(!group) continue;
 const link=label=>Array.from(nav.querySelectorAll('a')).find(a=>a.textContent.trim()===label);
 const add=(parent,url,title)=>{
   const a=link(title)||document.createElement('a');
   a.href=url;a.textContent=title;parent.append(a);
 };
 const exit=nav.querySelector('#logout,[data-session-exit],#settings-logout');
 const config=link('Configuración'), help=link('Ayuda y soporte');
 if(help){
   link('Explorar restaurantes')?.remove();
   if(config)group.append(config);
   group.append(help);
 }else if(link('Complementos')){
   if(config)group.append(config);
   add(group,'notificaciones.html','Notificaciones');
   add(group,'../legal.html?audience=merchant','Términos y políticas');
 }else if(link('Mi vehículo')){
   if(config)group.append(config);
   add(group,'../legal.html?audience=rider','Términos y políticas');
 }else if(link('Auditoría')){
   link('Liquidaciones')?.after(link('Auditoría'));
   const clients=link('Soporte al cliente')?.parentElement;
   if(clients)add(clients,'reclamaciones.html','Libro de reclamaciones');
   const settings=link('Tarifas y cobertura')?.parentElement;
   const heading=settings?.querySelector('strong');
   if(heading)heading.textContent='Ajustes';
   const sound=link('Notificaciones y sonido');
   if(sound)sound.textContent='Configuración';
   const learn=link('Centro de aprendizaje');
   if(learn)nav.append(learn);
 }
 if(exit){exit.textContent='Cerrar sesión';nav.append(exit);}
}

(()=>{
 if(!/\/(admin|repartidores)\/portal\.html$/.test(location.pathname))return;
 let start,pending=false;
 document.addEventListener('touchstart',e=>{
  start=!pending&&scrollY<=0&&e.touches.length===1&&!e.target.closest('input,button,form,select,textarea,dialog,details,.leaflet-container,a')?e.touches[0]:null;
 },{passive:true});
 document.addEventListener('touchcancel',()=>{start=null;});
 document.addEventListener('touchend',async e=>{
  const p=start;start=null;
  if(!p||pending||scrollY>0||document.querySelector('dialog[open]'))return;
  const t=e.changedTouches[0];
  if(!t||t.clientY-p.clientY<80||Math.abs(t.clientX-p.clientX)>40)return;
  const btn=document.getElementById('refresh');
  if(!btn?.onclick||btn.disabled||document.getElementById('dashboard')?.hidden)return;
  pending=true;
  const spin=document.createElement('div');spin.setAttribute('role','status');spin.setAttribute('aria-label','Actualizando');
  spin.style.cssText='position:fixed;top:80px;left:calc(50% - 15px);width:24px;height:24px;border-radius:50%;border:4px solid #ddd;border-top-color:#e21f0c;z-index:1000';
  document.body.append(spin);
  try{spin.animate?.([{transform:'rotate(0deg)'},{transform:'rotate(360deg)'}],{duration:800,iterations:Infinity});await btn.onclick();}
  finally{spin.remove();pending=false;}
 },{passive:true});
})();
