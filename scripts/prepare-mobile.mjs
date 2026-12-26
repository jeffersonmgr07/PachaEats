import {cp,mkdir,rm,readFile,stat,writeFile} from 'node:fs/promises';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {getRole,includePage} from './native-roles.mjs';
import {androidSafeViewport} from './native-system-bars.mjs';
import {ringBytes} from './native-ring.mjs';
import {soundSettings,addNativeSettings,settingsHome,settingsMenu,increaseOperationalFonts} from './native-ui.mjs';
const role=process.env.PE_MOBILE_ROLE||'customer';const app=getRole(role);
const root=fileURLToPath(new URL('../',import.meta.url)),dest=resolve(root,'dist/mobile');
const pages=[
  "index.html",
  "descargas.html",
  "productos.html",
  "restaurantes.html",
  "checkout.html",
  "legal.html",
  "libro-reclamaciones.html",
  "seguimiento-pedido.html",
  "clientes/direcciones.html",
  "clientes/favoritos.html",
  "clientes/login.html",
  "clientes/notificaciones.html",
  "clientes/perfil.html",
  "clientes/politicas.html",
  "clientes/registro.html",
  "clientes/soporte.html",
  "restaurantes/portal.html",
  "restaurantes/capacitacion.html",
  "restaurantes/notificaciones.html",
  "restaurantes/pedidos-qa.html",
  "restaurantes/finanzas.html",
  "repartidores/login.html",
  "repartidores/portal.html",
  "repartidores/capacitacion.html",
  "repartidores/notificaciones.html",
  "repartidores/finanzas.html",
  "admin/login.html",
  "admin/portal.html",
  "admin/capacitacion.html",
  "admin/cobertura.html",
  "admin/programa-resultados.html",
  "admin/entidades.html",
  "admin/finanzas.html",
  "admin/politicas.html",
  "admin/repartidores-qa.html",
  "admin/soporte.html",
  "admin/reclamaciones.html",
  "instalar.html",
  "instalar-merchant.html",
  "instalar-rider.html",
  "instalar-admin.html",
  "offline.html",
  "manifest-customer.webmanifest",
  "manifest-merchant.webmanifest",
  "manifest-rider.webmanifest",
  "manifest-admin.webmanifest",
  "sw.js"
];
await rm(dest,{recursive:true,force:true});await mkdir(dest,{recursive:true});
for(const name of pages.filter(p=>includePage(p,role))){const from=join(root,name),to=join(dest,name);if(!(await stat(from)).isFile())throw Error('Missing '+name);await mkdir(dirname(to),{recursive:true});await cp(from,to);}
await cp(join(root,'assets'),join(dest,'assets'),{recursive:true,filter:path=>!/(^|[\\/])\.git([\\/]|$)/.test(path)});
if(role!=='customer'){
const target=app.entry.slice(1);
await writeFile(join(dest,'index.html'),'<!doctype html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="refresh" content="0;url='+target+'"><link rel="manifest" href="'+app.manifest+'"><title>'+app.appName.replace(/ QA$/,'')+'</title></head><body><a href="'+target+'">Abrir '+app.appName.replace(/ QA$/,'')+'</a></body></html>');
}else{
const file=join(dest,'index.html');let home=await readFile(file,'utf8');home=home.replace(/<section aria-labelledby="footer-partners">[\s\S]*?<\/section>/,'').replace(/<a href="descargas\.html">[\s\S]*?<\/a>/,'');await writeFile(file,home);
}
if(process.env.PE_NATIVE_PLATFORM==='android'){
if(role!=='admin'){for(const p of pages.filter(p=>p.endsWith('.html')&&includePage(p,role))){const file=join(dest,p);const html=await readFile(file,'utf8');const script='<script src="/assets/js/native-oauth.js" data-role="'+role+'"></script>';await writeFile(file,html.replace('</head>',script+'</head>'));}}
// Remove in-app installer links and move Configuración de notificaciones into the role menu/settings.
for(const p of pages.filter(p=>p.endsWith('.html')&&includePage(p,role))){
 const file=join(dest,p);let html=addNativeSettings(await readFile(file,'utf8'),role,p);
 if(!html.includes('pacha-select.js'))html=html.replace('</head>','<link rel="stylesheet" href="/assets/css/pacha-select.css"><script defer src="/assets/js/pacha-select.js"></script></head>');
 if(role==='customer'&&['clientes/perfil.html','clientes/favoritos.html','clientes/notificaciones.html','clientes/politicas.html','clientes/soporte.html','clientes/direcciones.html'].includes(p)){
  html=html.replace('</head>','<link rel="stylesheet" href="/assets/css/customer-review.css?v=20261217-ui3"></head>').replace('</body>','<script src="/assets/js/customer-reviews.js?v=20261217-ui3"></script><script>PEReviews.startReminder(false)</script></body>');
 }
 if((role==='merchant'||role==='rider')&&p.startsWith(role==='merchant'?'restaurantes/':'repartidores/')){
  // Inbox and learning pages must also handle taps, but must not acquire an operational session.
  if(!/\/(capacitacion|notificaciones)\.html$/.test(p))html=html.replace('</body>','<script src="/assets/js/operational-session.js"></script><script src="/assets/js/native-onboarding.js"></script><script src="/assets/js/native-push-qa.js"></script></body>');
  html=html.replace('</body>','<script src="/assets/js/native-order-tap.js"></script></body>');
 }
 if((role==='customer'||role==='admin')&&!/\/(login|registro)\.html$/.test(p)){
  if(html.includes('pe-backend.js')&&!html.includes('native-push-qa.js'))html=html.replace('</body>','<script src="/assets/js/native-push-qa.js"></script></body>');
  if(!html.includes('native-order-tap.js'))html=html.replace('</body>','<script src="/assets/js/native-order-tap.js"></script></body>');
 }
 await writeFile(file,html);
}
const menuSources={customer:'clientes/perfil.html',merchant:'restaurantes/portal.html',rider:'repartidores/portal.html',admin:'admin/portal.html'};
const source=menuSources[role],menu=settingsMenu(await readFile(join(dest,source),'utf8'),source,role);
const diagnostic=(await readFile(join(root,'firebase','diagnostico.html'),'utf8')).replaceAll('__PE_ENTRY__',settingsHome[role]).replace('__PE_ROLE__',role==='admin'?'superadmin':role).replace('__PE_MENU__',menu).replace('__PE_PROFILE_SETTINGS__','').replace('__PE_SOUND__',soundSettings);
await writeFile(join(dest,'assets','pe_order_ring.wav'),ringBytes());
await writeFile(join(dest,'firebase-diagnostico.html'),diagnostic.replace('</head>','<link rel="stylesheet" href="/assets/css/pacha-select.css?v=20261217-ui3"><script defer src="/assets/js/pacha-select.js?v=20261217-ui3"></script></head>'));
if(role==='merchant'||role==='rider'){
 for(const name of ['orders.css','rider.css','merchant.css','merchant-dialogs.css','module-nav.css','login-refined.css']){
  const file=join(dest,'assets','css',name);await writeFile(file,increaseOperationalFonts(await readFile(file,'utf8')));
 }
}

}
if(process.env.PE_NATIVE_PLATFORM==='android'){
 for(const p of [...pages.filter(p=>p.endsWith('.html')&&includePage(p,role)),'firebase-diagnostico.html']){
  const file=join(dest,p),html=await readFile(file,'utf8');await writeFile(file,androidSafeViewport(html));
 }
}
const html=await readFile(join(dest,'index.html'),'utf8');if(!html.includes(app.manifest))throw Error('Wrong entry point');
if(!(await stat(join(dest,app.entry.slice(1)))).isFile())throw Error('Missing role entry');
console.log('QA bundle ready: '+role+' '+dest+' ('+pages.filter(p=>includePage(p,role)).length+' entry files)');


if(role==='customer'&&process.env.PE_MP_CARD_BOM&&process.env.PE_NATIVE_PLATFORM==='android'){
 const script=join(dest,'assets/js/pe-checkout.js');
 const source=await readFile(script,'utf8');
 const from=source.indexOf('   const url=new URL(data.url);'),to=source.indexOf('  }finally{opened=false;}',from);
 if(from<0||to<0)throw Error('Unknown checkout flow');
 await writeFile(script,source.slice(0,from)+"   throw Error('El pago externo está desactivado en Pagos 4.');\n"+source.slice(to));
 const file=join(dest,'checkout.html');
 const html=await readFile(file,'utf8');
 await writeFile(file,html.replace('<head>','<head><meta name="pe-card-only" content="4">').replace('Consultar pago','Reintentar verificación').replace('>Confirmar pedido</button>','>Elegir pago · QA 4</button>'));
}


