const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const csv=require('../assets/js/merchant-csv');
test('importa CSV de Excel con BOM, comillas y coma decimal; conserva el local',()=>{
 const rows=csv.validate('\uFEFFnombre;descripcion;precio;categoria\r\n"Pizza";"Queso; tomate";"12,50";Pizzas',[{id:'cat',name:'Pizzas',active:true}],[],'local');
 assert.equal(rows[0].price_cents,1250);assert.equal(rows[0].business_id,'local');assert.equal(rows[0].category_id,'cat');assert.equal(rows[0].description,'Queso; tomate');assert.equal(rows[0].available,false);
});
test('rechaza archivos ambiguos, platos repetidos, categorías desconocidas y precios inválidos',()=>{
 const header='nombre;descripcion;precio;categoria\n';
 for(const bad of ['Pizza;;0;','Pizza;;abc;','Pizza;;1;Otra','Pizza;;1;\nPizza;;2;','"Pizza;;1;'])assert.throws(()=>csv.validate(header+bad,[],[],'local'));
 assert.throws(()=>csv.validate(header+'Pizza;;1;',[],[{name:'pizza'}],'local'));
});
test('los siete periodos se encuentran en ambas pantallas',()=>{
 for(const f of ['restaurantes/finanzas.html','repartidores/finanzas.html']){const x=fs.readFileSync(f,'utf8');for(const v of ['day','yesterday','week','last_week','month','last_month','all'])assert.ok(x.includes('value="'+v+'"'));assert.ok(x.includes('period-select.js'));}
});
test('el nuevo portal registra cuentas, importa CSV y permite configurar imágenes',()=>{
 const html=fs.readFileSync('restaurantes/portal.html','utf8');for(const id of ['register-form','intake-form','csv-form','commission-form','brand-form'])assert.ok(html.includes('id="'+id+'"'));assert.ok(!html.includes('Importar fotografías del catálogo'));
});

test('ambos avisos de pedidos respetan el cierre del mismo pedido',()=>{
 const native=fs.readFileSync('assets/js/native-order-tap.js','utf8'),poll=fs.readFileSync('assets/js/live-order-alert.js','utf8');
 assert.ok(native.includes('dismissed(n?.data)'));assert.ok(native.includes('dismiss(n?.data);panel.remove()'));assert.ok(native.includes('pe-dismissed-notice-'));assert.ok(poll.includes('pe-dismissed-notice-'));
});
