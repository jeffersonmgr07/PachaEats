const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const {selectCatalog}=require('../assets/js/customer-home.js'),{categories}=require('../assets/js/merchant-registration.js'),{videoId}=require('../assets/js/pe-academy.js'),{polygon}=require('../assets/js/pe-coverage.js');
test('market and pharmacy intake categories; customer filter uses establishment, not arbitrary product text',()=>{
 for(const v of ['Mercado','Minimarket','Bodega','Farmacia','Botica'])assert(categories.includes(v));
 const stores=[{id:'a',category:'Chifa'},{id:'b',category:'Minimarket'},{id:'c',category:'Botica'}];
 const items=[{id:'1',restaurantId:'a',name:'Combo mercado',available:true},{id:'2',restaurantId:'b',name:'Leche',available:true},{id:'3',restaurantId:'c',name:'Jabón',available:true},{id:'4',restaurantId:'c',name:'Agotado',available:false}];
 assert.deepEqual(selectCatalog(stores,items,'','Mercado').products.map(x=>x.id),['2']);
 assert.deepEqual(selectCatalog(stores,items,'','Farmacia').products.map(x=>x.id),['3']);
 assert.equal(selectCatalog(stores,items,'leche','Farmacia').products.length,0);
});
test('academy allows only canonical YouTube videos, never arbitrary links',()=>{
 const id='aBcdEFgh_12';for(const u of [id,'https://youtu.be/'+id,'https://www.youtube.com/watch?v='+id,'https://youtube.com/shorts/'+id])assert.equal(videoId(u),id);
 for(const u of ['https://example.org/watch?v='+id,'https://youtube.com.evil.invalid/watch?v='+id,'javascript:alert(1)','http://youtu.be/'+id,'https://user@youtube.com/watch?v='+id,'https://youtu.be/short',''])assert.equal(videoId(u),null);
});
test('coverage converts map coordinates to closed GeoJSON and refuses malformed input',()=>{
 assert.deepEqual(polygon([[-12,-76],[-12.1,-76],[-12.1,-76.1]]),{type:'Polygon',coordinates:[[[-76,-12],[-76,-12.1],[-76.1,-12.1],[-76,-12]]]});
 for(const p of [null,[],[[1,2],[1,2],[2,4]],[[0,0],[1,2],[91,3]],[[0,0],[1,2],[NaN,3]]])assert.equal(polygon(p),null);
});
test('new pages are packaged only for the authorized role and link to existing portals',async()=>{
 const {includePage}=await import('../scripts/native-roles.mjs');
 const pages={'admin/capacitacion.html':'admin','admin/cobertura.html':'admin','restaurantes/capacitacion.html':'merchant','restaurantes/notificaciones.html':'merchant','repartidores/capacitacion.html':'rider','repartidores/notificaciones.html':'rider'};
 const prep=fs.readFileSync('scripts/prepare-mobile.mjs','utf8');
 for(const [p,role] of Object.entries(pages)){assert(fs.existsSync(p));assert(prep.includes('"'+p+'"'));for(const other of ['admin','merchant','rider','customer'])assert.equal(includePage(p,other),other===role);}
});
test('new SQL keeps pharmacy activation locked and coverage in drafts',()=>{
 const m=fs.readFileSync('supabase/migrations/20261218000100_merchant_verticals_and_inbox_qa.sql','utf8');
 assert.match(m,/new.status='active' and new.category in \('Farmacia','Botica'\)/);
 const c=fs.readFileSync('supabase/migrations/20261218000300_coverage_demand_drafts_qa.sql','utf8');
 assert.match(c,/d.customers>=5/);assert.match(c,/'manchay','Manchay \(sin cobertura\)',true/);assert(!c.includes('pe_quote_delivery_qa'));
 for(const p of ['pe-academy.js','pe-coverage.js','pe-application-inbox.js'])new Function(fs.readFileSync('assets/js/'+p,'utf8'));
});
test('results-program example never increases noneligible commission or charges per click',()=>{
 const {evaluate}=require('../assets/js/pe-performance-program.js');
 assert.deepEqual(evaluate({baselineCents:10000,salesCents:29999,eligibleCents:10000}),{hit:false,rateBps:1000,commissionCents:3000});
 assert.deepEqual(evaluate({baselineCents:10000,salesCents:30000,eligibleCents:10000}),{hit:true,rateBps:1500,commissionCents:3500});
 assert.equal(evaluate({baselineCents:0,salesCents:30000,eligibleCents:10000}),null);
 assert.equal(evaluate({baselineCents:10000,salesCents:10000,eligibleCents:20000}),null);
});
