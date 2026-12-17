const {chromium}=require(process.env.PE_PLAYWRIGHT_CORE||'playwright-core');
const fs=require('node:fs'),assert=require('node:assert/strict'),path=require('node:path');
const leafletRoot=process.env.PE_LEAFLET_ROOT||path.dirname(require.resolve('leaflet/package.json'));
const tile=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jR2cAAAAASUVORK5CYII=','base64');
const css=['assets/css/orders.css','assets/css/rider.css','assets/css/module-nav.css','assets/css/delivery-ux.css'];
async function base(page,file){
 const errors=[];page.on('pageerror',e=>{errors.push(e.message);console.error('BROWSER:',e.message);});
 const html=fs.readFileSync(file,'utf8').replace(/<script\b[^>]*>[\s\S]*?<\/script>/g,'').replace(/<link\b[^>]*>/g,'');
 await page.route('https://pacha-fixture.test/**',r=>r.fulfill({status:200,contentType:'text/html',body:html}));
 await page.route('https://tile.openstreetmap.org/**',r=>r.fulfill({status:200,contentType:'image/png',body:tile}));
 await page.goto('https://pacha-fixture.test/'+file);
 for(const s of css)await page.addStyleTag({path:s});
 await page.addStyleTag({path:path.join(leafletRoot,'dist/leaflet.css')});await page.addScriptTag({path:path.join(leafletRoot,'dist/leaflet.js')});
 await page.addScriptTag({path:'assets/js/delivery-ux.js'});
 return errors;
}
(async()=>{const browser=await chromium.launch({headless:true,args:['--no-sandbox']});try{
 const c=await browser.newPage({viewport:{width:390,height:844}}),ce=await base(c,'seguimiento-pedido.html');
 await c.evaluate(()=>{
  window.PE_CONFIG={};window.fixture={id:'customer-order',code:'PE-QA1234',business_name:'Jijunas',status:'preparing',fulfillment:'platform',rider_assigned:true,created_at:new Date().toISOString(),items:[{qty:1,name:'Alitas',line_cents:2590,options:[]}],delivery_cents:600,total_cents:3190,address:{address:'Dirección de prueba',district:'Pachacámac',latitude:-12.21,longitude:-76.87},pin:'1234',history:[]};
  const channel={on(){return this;},subscribe(fn){fn();return this;}};
  const db={auth:{getUser:async()=>({data:{user:{id:'test'}}})},rpc:async name=>({data:name==='pe_my_role'?'customer':[structuredClone(window.fixture)]}),from:()=>({select(){return this},eq(){return this},async maybeSingle(){return {data:{latitude:-12.205,longitude:-76.88,last_seen:new Date().toISOString()}}}}),channel:()=>channel,removeChannel:()=>{}};
  window.PEBackend={client:()=>db};
 });
 for(const s of ['pe-orders','customer-tracking','orders-page'])await c.addScriptTag({path:'assets/js/'+s+'.js'});
 await c.getByText('Están preparando tu pedido',{exact:true}).waitFor();
 assert.equal(await c.locator('.pe-journey-progress li').count(),5);assert.equal(await c.locator('.pe-journey-progress [aria-current=step] .pe-progress-label').innerText(),'Cocina');
 assert.equal(await c.locator('.pe-delivery-map').count(),0);
 await c.evaluate(()=>{window.fixture.status='on_the_way'});await c.locator('#refresh').click();
 await c.getByText('Tu pedido va en camino',{exact:true}).waitFor();await c.locator('.pe-delivery-map .pe-tracking-marker').waitFor();assert.equal(await c.locator('.pe-delivery-map .pe-map-home').count(),1);assert.equal(await c.locator('iframe').count(),0);
 assert(await c.evaluate(()=>document.querySelector('.pe-journey-progress').compareDocumentPosition(document.querySelector('.pe-delivery-map'))&Node.DOCUMENT_POSITION_FOLLOWING));
 assert(await c.evaluate(()=>document.querySelector('.pe-delivery-map').compareDocumentPosition(document.querySelector('.order-pin'))&Node.DOCUMENT_POSITION_FOLLOWING));
 assert.equal(await c.locator('.order-pin strong').innerText(),'••••');
 await c.getByText('Ver código',{exact:true}).click();assert.equal(await c.locator('.order-pin strong').innerText(),'1234');
 await c.getByText('Ver productos',{exact:true}).click();await c.locator('#refresh').click();await c.locator('.pe-customer-journey').waitFor();assert(await c.locator('[data-order-details=products]').evaluate(e=>e.open));
 await c.setViewportSize({width:320,height:760});assert(await c.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
 await c.evaluate(()=>window.fixture.status='delivered');await c.locator('#refresh').click();await c.getByText('No tienes pedidos activos.').waitFor();assert.equal(await c.locator('.pe-delivery-map').count(),0);
 assert.deepEqual(ce,[]);
 console.log('PASS cliente: etapas reales, mapa OSM con marcadores, PIN, productos, móvil y fin del seguimiento');
 const r=await browser.newPage({viewport:{width:390,height:844}}),re=await base(r,'repartidores/portal.html');r.on('dialog',d=>d.accept());
 await r.evaluate(()=>{
  const pickup={address:'Recojo de prueba',district:'Pachacámac',latitude:-12.2,longitude:-76.9};
  window.fixtureOffer={id:'rider-order',code:'PE-QA5678',business_name:'Jijunas',status:'ready',fee_cents:600,distance_m:950,district:'Lurín',pickup};
  window.fixtureFeed={online:true,completed:1,gross_cents:600,rider_radius_m:7000,rider_position:{latitude:-12.201,longitude:-76.89},assigned:null,offers:[window.fixtureOffer]};
  const db={auth:{getUser:async()=>({data:{user:{id:'test'}}}),getSession:async()=>({data:{session:{}}}),signOut:async()=>({})},rpc:async(name,params)=>{
    if(name==='pe_rider_me_qa')return {data:{name:'Repartidor QA',role:'rider',status:'approved',vehicle:'bike'}};
    if(name==='pe_rider_feed_qa')return {data:structuredClone(window.fixtureFeed)};
    if(name==='pe_rider_action_qa'){const a=params.p_action;if(a==='accept'){window.fixtureFeed.assigned={...window.fixtureOffer,destination:{district:'Lurín'},pickup_verified_by_merchant:true,pickup_pin:'7381',items:[{qty:1,name:'Alitas',options:[]}],pin_locked:false};window.fixtureFeed.offers=[];}else if(a==='dispatch'){window.fixtureFeed.assigned.status='on_the_way';}else if(a==='deliver'){window.fixtureFeed.assigned=null;}return {data:{ok:true}};}throw Error(name);
  }};
  window.PEBackend={client:()=>db};
 });
 for(const s of ['pe-orders','pe-riders','rider-portal'])await r.addScriptTag({path:'assets/js/'+s+'.js'});
 await r.locator('.rider-offer').waitFor();await r.locator('.pe-rider-map-canvas .pe-job-marker').first().waitFor();
 assert.equal(await r.locator('.pe-job-marker').count(),2);assert(await r.getByText('Dirección exacta disponible después del recojo.').isVisible());
 await r.getByRole('button',{name:'Aceptar pedido',exact:true}).click();await r.getByText('Pedido listo para recoger',{exact:true}).waitFor();assert.equal(await r.locator('.pe-rider-pin-value').innerText(),'7381');
 assert.equal(await r.getByRole('button',{name:'Confirmar recojo',exact:true}).count(),0);
 await r.evaluate(()=>{window.fixtureFeed.assigned.status='picked_up';window.fixtureFeed.assigned.destination={address:'Entrega de prueba',district:'Lurín',latitude:-12.23,longitude:-76.88};window.dispatchEvent(new Event('pe-presence-change'));});
 await r.locator('#pickup-receipt[open]').waitFor();assert.equal(await r.locator('#pickup-receipt-code').innerText(),'PE-QA5678');assert(!(await r.locator('#pickup-receipt').innerText()).includes('7381'));
 await r.locator('#pickup-receipt-close').click();assert(await r.getByText('Entrega de prueba',{exact:false}).isVisible());await r.getByRole('button',{name:'Iniciar entrega',exact:true}).click();await r.getByText('En camino al cliente',{exact:true}).waitFor();assert.equal(await r.locator('#pickup-receipt[open]').count(),0);
 await r.setViewportSize({width:320,height:760});assert(await r.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
 await r.getByRole('button',{name:'Confirmar entrega con PIN',exact:true}).click();await r.locator('#pin-dialog[open]').waitFor();await r.locator('#pin').fill('1234');await r.locator('#pin-submit').click();await r.locator('#assigned').waitFor({state:'hidden'});assert.deepEqual(re,[]);
 console.log('PASS repartidor: oferta, mapa, privacidad, PIN del restaurante, confirmación única, navegación y entrega');
 }finally{await browser.close();}})().catch(e=>{console.error(e.stack||e);process.exitCode=1});
