import {cp,mkdir,rm,readFile,stat,writeFile} from 'node:fs/promises';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {getRole,includePage} from './native-roles.mjs';
import {androidSafeViewport} from './native-system-bars.mjs';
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
  "restaurantes/pedidos-qa.html",
  "restaurantes/finanzas.html",
  "repartidores/login.html",
  "repartidores/portal.html",
  "repartidores/finanzas.html",
  "admin/login.html",
  "admin/portal.html",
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
await writeFile(join(dest,'index.html'),'<!doctype html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="refresh" content="0;url='+target+'"><link rel="manifest" href="'+app.manifest+'"><title>'+app.appName+'</title></head><body><a href="'+target+'">Abrir '+app.appName+'</a></body></html>');
}else{
const file=join(dest,'index.html');let home=await readFile(file,'utf8');home=home.replace(/<section aria-labelledby="footer-partners">[\s\S]*?<\/section>/,'').replace(/<a href="descargas\.html">[\s\S]*?<\/a>/,'');await writeFile(file,home);
}
if(process.env.PE_NATIVE_PLATFORM==='android'){
if(role!=='admin'){for(const p of pages.filter(p=>p.endsWith('.html')&&includePage(p,role))){const file=join(dest,p);const html=await readFile(file,'utf8');const script='<script src="/assets/js/native-oauth.js" data-role="'+role+'"></script>';await writeFile(file,html.replace('</head>',script+'</head>'));}}
if(role==='merchant'||role==='rider'){for(const p of pages.filter(p=>p.startsWith(role==='merchant'?'restaurantes/':'repartidores/')&&includePage(p,role))){const file=join(dest,p);let html=await readFile(file,'utf8');if(!p.endsWith('/login.html')){html=html.replace(/(<nav aria-label="[^"]+">)/,'$1<a href="/firebase-diagnostico.html">Configuración de notificaciones</a>');}await writeFile(file,html.replace('</body>','<script src="/assets/js/operational-session.js"></script><script src="/assets/js/native-push-qa.js"></script><script src="/assets/js/native-order-tap.js"></script></body>'));}}
const diagnostic=(await readFile(join(root,'firebase','diagnostico.html'),'utf8')).replace('__PE_ENTRY__',app.entry);
await writeFile(join(dest,'firebase-diagnostico.html'),diagnostic);
const own=role==='customer'?['clientes/perfil.html']:role==='admin'?['admin/portal.html']:[];
for(const p of own){const file=join(dest,p),html=await readFile(file,'utf8'),link='<aside style="position:relative;margin:12px;padding:10px;text-align:center"><a style="color:#b92312;font-weight:600" href="/firebase-diagnostico.html">Configuración de notificaciones</a></aside>';await writeFile(file,html.replace('</body>',link+'</body>'));}
}
if(process.env.PE_NATIVE_PLATFORM==='android'){
 for(const p of [...pages.filter(p=>p.endsWith('.html')&&includePage(p,role)),'firebase-diagnostico.html']){
  const file=join(dest,p),html=await readFile(file,'utf8');await writeFile(file,androidSafeViewport(html));
 }
}
const html=await readFile(join(dest,'index.html'),'utf8');if(!html.includes(app.manifest))throw Error('Wrong entry point');
if(!(await stat(join(dest,app.entry.slice(1)))).isFile())throw Error('Missing role entry');
console.log('QA bundle ready: '+role+' '+dest+' ('+pages.filter(p=>includePage(p,role)).length+' entry files)');
