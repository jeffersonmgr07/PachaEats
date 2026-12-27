'use strict';
const VERSION='20261226-webpush';
function classifyRequest(request,scope){const u=new URL(request.url),s=new URL(scope);if(request.method!=='GET'||u.origin!==s.origin||!u.pathname.startsWith(s.pathname)||request.headers?.get('authorization'))return 'ignore';if(request.mode==='navigate')return 'navigate';const p=u.pathname.slice(s.pathname.length);return !u.search&&(/^assets\/pwa\/icon-(192|180|512|512-maskable)\.png$/.test(p)||p==='offline.html')?'shell':'ignore';}
if(typeof module!=='undefined'&&module.exports)module.exports={classifyRequest};
else{
const scope=self.registration.scope,ns='pacha-eats-shell:'+new URL(scope).pathname+':',name=ns+VERSION,offline=new URL('offline.html',scope).href;
const shell=['offline.html','assets/pwa/icon-192.png','assets/pwa/icon-512.png','assets/pwa/icon-512-maskable.png','assets/pwa/icon-180.png'].map(p=>new URL(p,scope).href);
self.addEventListener('install',e=>e.waitUntil(caches.open(name).then(c=>c.addAll(shell.map(url=>new Request(url,{cache:'reload'})))).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil((async()=>{for(const k of await caches.keys())if(k.startsWith(ns)&&k!==name)await caches.delete(k);await self.clients.claim();})()));
self.addEventListener('message',e=>{if(e.data?.type==='PE_ACTIVATE_UPDATE')e.waitUntil(self.skipWaiting());});
self.addEventListener('fetch',e=>{const k=classifyRequest(e.request,scope);if(k==='navigate')e.respondWith((async()=>{try{return await fetch(e.request);}catch{return (await (await caches.open(name)).match(offline))||new Response('Sin conexión. Intenta de nuevo.',{status:503,headers:{'Content-Type':'text/plain; charset=utf-8'}});}})());else if(k==='shell')e.respondWith((async()=>{const c=await caches.open(name);return (await c.match(e.request))||fetch(e.request);})());});

const inbox={"customer":"clientes/notificaciones.html","merchant":"restaurantes/pedidos-qa.html","rider":"repartidores/portal.html","admin":"admin/portal.html?view=orders"};
self.addEventListener('push',e=>{let p={};try{p=e.data?.json()||{};}catch{}const role=Object.hasOwn(inbox,p.role)?p.role:'customer';e.waitUntil(self.registration.showNotification('Pacha Eats',{body:({merchant:'Nuevo pedido pendiente de confirmar.',rider:'Hay un servicio disponible cerca de ti.',order:'Tu pedido tiene una actualización.',admin:'Hay un nuevo pedido.',notice:'Tienes una actualización en tu cuenta.'})[p.kind]||'Abre la aplicación para ver las novedades.',icon:new URL('assets/pwa/icon-192.png',scope).href,tag:'pe-notice-'+role+'-'+(p.event||''),data:{role}}));});
self.addEventListener('notificationclick',e=>{e.notification.close();const role=e.notification.data?.role,target=new URL(Object.hasOwn(inbox,role)?inbox[role]:inbox.customer,scope).href;e.waitUntil((async()=>{const wins=await self.clients.matchAll({type:'window',includeUncontrolled:true});const w=wins.find(x=>x.url===target);return w?w.focus():self.clients.openWindow(target);})());});
}