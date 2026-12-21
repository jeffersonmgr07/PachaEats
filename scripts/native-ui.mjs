// UI adjustments limited to the per-role Android package.
export const settingsPath='/firebase-diagnostico.html';
export const settingsHome=Object.freeze({customer:'/clientes/perfil.html',merchant:'/restaurantes/portal.html?view=settings',rider:'/repartidores/portal.html',admin:'/admin/portal.html'});
const settingsLink='<a href="'+settingsPath+'">Configuración</a>';
export const soundSettings=`<article class="settings-card pe-sound"><h3>Notificaciones y sonido</h3>
<label class="settings-switch" for="push-toggle">Recibir notificaciones<input type="checkbox" role="switch" id="push-toggle" disabled></label>
<p id="push-status" role="status">Consultando configuración…</p>
<p id="push-received" role="status"></p>
<button type="button" class="secondary" id="check-sound">Comprobar sonido</button>
<small id="sound-message" role="status">El volumen y el modo No molestar se ajustan en Android.</small></article>`;
export function stripInstallLinks(html){return html.replace(/<a\b[^>]*\bclass=["'][^"']*\bpe-install-menu\b[^"']*["'][^>]*>[\s\S]*?<\/a>/gi,'');}
export function addNativeSettings(html,role,page){
 let out=stripInstallLinks(html);
 if(role==='merchant'){
  if(page==='restaurantes/portal.html'){
   const heading='<div class="heading"><h2>Configuración del local</h2></div>';
   if(!out.includes(heading))throw Error('No se encontró la configuración del local');
   out=out.replace(heading,heading+soundSettings).replace('</head>','<link rel="stylesheet" href="/assets/css/settings-sound.css"></head>');
  }
 }else if(role==='admin'){
  out=out.replace(/(<div class="pe-nav-group"><strong>Configuración<\/strong>[\s\S]*?)(<\/div>)/,'$1<a href="'+settingsPath+'">Notificaciones y sonido</a>$2');
 }else{
  // Always append inside the section group (after benefits in rider menus), not above it.
  out=out.replace(/(<nav aria-label="[^"]+">\s*<div class="pe-nav-group">[\s\S]*?)(<\/div>)/, '$1'+settingsLink+'$2');
 }
 return out;
}
export function settingsMenu(html,source,role){
 const m=html.match(/<details class="pe-module-nav">[\s\S]*?<\/details>/);
 if(!m)throw Error('Settings menu missing: '+source);
 return m[0].replace(/href="([^"]+)"/g,(_,href)=>{const u=new URL(href,'https://pe.local/'+source);if(u.origin!=='https://pe.local')throw Error('External settings menu link');return 'href="'+u.pathname+u.search+u.hash+'"';})
 .replace(/<button\b[^>]*(?:id="logout"|data-session-exit)[^>]*>[\s\S]*?<\/button>/,'<button type="button" id="settings-logout">Cerrar sesión</button>')
 .replace(/href="\/firebase-diagnostico\.html"/,'href="/firebase-diagnostico.html" aria-current="page"');
}
export function increaseOperationalFonts(css){
 const bigger=n=>String(Math.round(Number(n)*1.07*100)/100)+'px';
 // Explicit sizes and the body font shorthand; preserve spacing, media queries and all customer CSS.
 return css.replace(/(font-size\s*:\s*)([^;}]+)/g,(_,prefix,value)=>prefix+value.replace(/(\d+(?:\.\d+)?)px\b/g,(_,n)=>bigger(n)))
 .replace(/(\bfont\s*:\s*)(\d+(?:\.\d+)?)px\b/g,(_,prefix,n)=>prefix+bigger(n));
}
