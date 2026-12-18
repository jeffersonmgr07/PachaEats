const assert=require('node:assert/strict'),http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const {chromium}=require(process.env.PE_PLAYWRIGHT_CORE||'playwright-core');
const root=path.resolve(__dirname,'..');
const mime={'.html':'text/html','.js':'application/javascript','.css':'text/css','.png':'image/png'};
const server=http.createServer((req,res)=>{const p=path.resolve(root,'.'+new URL(req.url,'http://localhost').pathname);if(!p.startsWith(root+path.sep)||!fs.existsSync(p)||!fs.statSync(p).isFile()){res.writeHead(404);res.end();return;}res.setHeader('Content-Type',mime[path.extname(p)]||'application/octet-stream');fs.createReadStream(p).pipe(res);});
const backend=`window.supabase={createClient:()=>({auth:{getUser:async()=>({data:{user:{id:"synthetic"}}})},rpc:async(name,args={})=>{
 if(name==="pe_my_role")return {data:location.pathname.includes("repartidores")?"customer":"merchant"};
 if(name==="pe_rider_me_qa")return {data:{status:"pending"}};
 if(name==="pe_evidence_qa"){
  if(args.p_action==="upload"){
   if(args.p_kind!=='rider'||args.p_revision!==1||!args.p_image.startsWith('/9j/'))throw Error('Imagen inválida');
   window.sent=true;
  }
  return {data:{open:true,options:['Identidad'],items:[{subject:'Identidad',state:window.sent?'sent':'requested',revision:window.sent?2:1,note:window.sent?null:'Enviar imagen de prueba'}]}};
 }
 if(name==="pe_notifications_qa")return {data:[{id:"mock",message:"Tu solicitud fue aprobada.",created_at:"2026-12-18T12:00:00Z",read_at:args.p_read?"2026-12-18T12:00:00Z":null}]};
 if(name==="pe_academy_qa")return {data:[{id:"merchant-start",title:"Primeros pasos",description:"Configuración",published:!!args.p_publish||!location.pathname.includes("admin"),youtube_id:args.p_youtube||"aBcdEFgh_12",completed:args.p_mode==="complete"}]};
 if(name==="pe_coverage_planning_qa")return {data:[{id:"pachacamac-cercado",name:"Pachacámac Cercado",excluded:false,boundary:args.p_boundary||null,orders_30d:null},{id:"manchay",name:"Manchay (sin cobertura)",excluded:true,boundary:null,orders_30d:null}]};
 return {error:{message:"Unexpected RPC"}};
 }})};`;
const leaflet=`window.L={map:(id)=>{let click;const node=document.getElementById(id);node.addEventListener("click",e=>click?.({latlng:{lat:-12-e.offsetY/10000,lng:-76-e.offsetX/10000}}));return{setView(){return this},on(_,f){click=f},fitBounds(){}}},tileLayer:()=>({addTo(){}}),polygon:()=>({addTo(){return this},remove(){}}),polyline:()=>({addTo(){return this},remove(){}})};`;
(async()=>{
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 let browser;
 try{
  browser=await chromium.launch({headless:true,...(process.env.PE_CHROMIUM?{executablePath:process.env.PE_CHROMIUM}:{}),args:['--no-sandbox']});
  const page=await browser.newPage({viewport:{width:390,height:844}}),errors=[];page.on('pageerror',e=>errors.push(e.message));
  await page.route('**/cdn.jsdelivr.net/npm/@supabase/supabase-js@*/**',r=>r.fulfill({contentType:'application/javascript',body:backend}));
  await page.route('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2.95.0',r=>r.fulfill({contentType:'application/javascript',body:backend}));
  // For UI-level tests, use a local map mock; SQL separately validates geometry.
  await page.route('https://unpkg.com/leaflet@1.9.4/dist/leaflet.js',r=>r.fulfill({contentType:'application/javascript',headers:{'access-control-allow-origin':'*'},body:leaflet}));
  await page.route('https://unpkg.com/leaflet@1.9.4/dist/leaflet.css',r=>r.fulfill({contentType:'text/css',headers:{'access-control-allow-origin':'*'},body:''}));
  // Subresource integrity correctly rejects mocked resources. Clear the integrity attributes
  // only in this fixture, never in the packaged source.
  await page.route('**/admin/cobertura.html',async r=>r.fulfill({contentType:'text/html',body:fs.readFileSync(path.join(root,'admin/cobertura.html'),'utf8').replace(/ integrity="[^"]+"/g,'')}));
  const url='http://127.0.0.1:'+server.address().port;
  async function go(p){await page.goto(url+p);await page.waitForTimeout(100);assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1),'horizontal overflow: '+p);}
  await go('/admin/capacitacion.html');await page.getByText('Primeros pasos').waitFor();await page.locator('input[type=url]').fill('https://youtu.be/aBcdEFgh_12');await page.getByText('Publicar para los usuarios').click();await page.getByRole('button',{name:'Guardar'}).click();await page.getByText('Cambios guardados.').waitFor();
  await go('/restaurantes/capacitacion.html');await page.getByRole('link',{name:'Ver video en YouTube'}).waitFor();await page.getByRole('button',{name:'Marcar como completada'}).click();await page.getByRole('button',{name:'Completada ✓'}).waitFor();
  await go('/repartidores/notificaciones.html');await page.getByText('Tu solicitud fue aprobada.').waitFor();await page.getByRole('button',{name:'Marcar leída'}).click();await page.getByRole('button',{name:'Marcar leída'}).waitFor({state:'detached'});
  const photo=await page.evaluate(()=>{const canvas=document.createElement('canvas');canvas.width=32;canvas.height=32;return canvas.toDataURL('image/png').split(',')[1];});
  await page.locator('#evidence-panel input[type=file]').setInputFiles({name:'test.png',mimeType:'image/png',buffer:Buffer.from(photo,'base64')});
  await page.getByRole('button',{name:'Enviar foto'}).click();
  await page.locator('#evidence-panel').getByText('En revisión',{exact:true}).waitFor();
  await go('/admin/cobertura.html');await page.getByText('Manchay (sin cobertura)',{exact:true}).last().waitFor();const map=page.locator('#coverage-map');for(const position of [{x:30,y:30},{x:140,y:30},{x:140,y:140}])await map.click({position});await page.locator('#coverage-reason').fill('Borrador sintético');await page.getByRole('button',{name:'Guardar borrador'}).click();await page.getByText('Borrador guardado. La cobertura operativa no ha cambiado.').waitFor();
  await page.getByRole('button',{name:'Ver Pachacámac Cercado en mapa'}).click();
  await page.locator('#demand-detail').filter({hasText:'Pachacámac Cercado · Datos insuficientes'}).waitFor();
  await go('/admin/programa-resultados.html');await page.locator('[name=baseline]').fill('100');await page.locator('[name=sales]').fill('300');await page.locator('[name=eligible]').fill('100');await page.getByRole('button',{name:'Simular'}).click();await page.getByText(/Meta alcanzada.*S\/ 35.00/).waitFor();
  assert.deepEqual(errors,[]);console.log('5 pantallas QA: flujo de publicación, capacitación, avisos, mapa simulado y ventas; sin desborde móvil.');
 }finally{await browser?.close();server.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
