import {readFile,writeFile,rename} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';
const roles=[
 ['customer','Clientes','pwa/icon-192.png','index.html',''],
 ['merchant','Restaurantes','native-launcher/merchant.webp','restaurantes/portal.html','-merchant'],
 ['rider','Repartidores','native-launcher/rider.webp','repartidores/login.html','-rider'],
 ['admin','Administración','native-launcher/admin.webp','admin/login.html','-admin']
];
const esc=value=>String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const fmt=new Intl.DateTimeFormat('es-PE',{day:'2-digit',month:'2-digit',year:'numeric',hour:'numeric',minute:'2-digit',hour12:true,timeZone:'America/Lima'});
function valid(r,key){
 if(!r||r.role!==key||r.channel!=='production'||r.verified!==true||r.draft!==false||r.prerelease!==false)return false;
 if(!Number.isSafeInteger(r.versionCode)||r.versionCode<1||!/^\d+\.\d+(\.\d+){0,2}$/.test(r.version)||!Number.isFinite(Date.parse(r.publishedAt))||!r.publishedAt.endsWith('Z')||Date.parse(r.publishedAt)>Date.now())return false;
 if(!/^[a-f0-9]{64}$/i.test(r.sha256)||!/^https:\/\/github\.com\/jeffersonmgr07\/PachaEats\/releases\/download\/[\w.-]+\/[\w.-]+\.apk$/.test(r.url))return false;
 return !/(piloto|pilot|[-_.\/]qa|test|debug|beta|sandbox|demo)/i.test(r.url);
}
// The release verifier supplies the signed APK metadata and last known good records.
export function portal({credit,records,previous=[]}){
 if(typeof credit!=='string'||!credit.trim())throw Error('Falta autoría');
 const seen=new Set();
 const cards=roles.map(([key,name,img,web,suffix])=>{
  const r=[...previous,...records].filter(x=>valid(x,key)).sort((a,b)=>b.versionCode-a.versionCode)[0];
  if(!r||seen.has(r.url)||seen.has(r.sha256))throw Error('Revisar publicación de '+key);
  seen.add(r.url);seen.add(r.sha256);
  const date=fmt.format(new Date(r.publishedAt)).replace(',',' a las');
  return `<article><img alt="" width="60" height="60" src="assets/${img}"><h2>Pacha Eats ${name}</h2>
  <p>Versión ${r.version} · <time datetime="${esc(r.publishedAt)}">Publicada el ${esc(date)}</time> (Lima)</p>
  <a class="apk" href="${esc(r.url)}">Descargar para Android</a><a href="${web}">Abrir en la web</a>
  <a href="instalar${suffix}.html">Instalar aplicación web</a></article>`;
 }).join('');
 return `<!doctype html><html lang="es-PE"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
 <base href="https://pachaeats.com/preview/"><title>Descarga Pacha Eats</title><style>
 *{box-sizing:border-box}body{margin:auto;max-width:960px;padding:32px 18px;color:#251d1c;background:#fff9f7;font:16px/1.45 system-ui}
 header,footer{text-align:center;margin:20px auto 32px;max-width:610px}h1{font-size:clamp(1.8rem,5vw,3rem);margin:12px 0;letter-spacing:-.04em}
 main{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,345px),1fr));gap:18px}
 article{border:1px solid #f3dfda;border-radius:22px;background:white;padding:24px;display:flex;flex-direction:column;gap:10px}
 img{border-radius:15px}h2{font-size:1.28rem;margin:4px 0}p{color:#605453;margin:0 0 12px}article p{font-size:.94rem;flex:1}
 a{color:#b61c0c}article a{border-radius:12px;display:block;padding:13px;text-align:center;background:#fff3ef;text-decoration:none;font-weight:650}
 .apk{color:white;background:#cc1e0d}article a:last-child{background:white}a:hover{text-decoration:underline}footer{font-size:.92rem}
 </style></head><body><header><img src="assets/pwa/icon-192.png" width="72" height="72" alt=""><h1>Descarga Pacha Eats</h1>
 <p>Aquí podrás descargar la última versión de cada aplicación de Pacha Eats o usarla desde tu navegador</p></header><main>${cards}</main>
 <footer>Contacto de Pacha Eats · <a href="mailto:contact@pachaeats.com">contact@pachaeats.com</a><br>Desarrollado por ${esc(credit)}</footer></body></html>`;
}
if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
 const [, ,input,out]=process.argv;
 const html=portal(JSON.parse(await readFile(input,'utf8')));
 await writeFile(out+'.tmp',html);await rename(out+'.tmp',out);
}
