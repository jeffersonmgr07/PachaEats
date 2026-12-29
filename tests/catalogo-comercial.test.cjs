const test=require('node:test'), assert=require('node:assert/strict');
const {selectCatalog,homeCategories}=require('../preview/assets/js/customer-home.js');
const {mapCatalog}=require('../preview/assets/js/pe-backend.js');
const {readFileSync}=require('node:fs');
const tiendas=[{id:'a',name:'Local mixto',category:'Bodega'},{id:'b',name:'Otra tienda',category:'Mercado'}];
const items=[{restaurantId:'a',name:'Papaya',category:'Juguería'},{restaurantId:'a',name:'Pan',category:'Abarrotes'},{restaurantId:'b',name:'Jugo en caja',category:'Jugos'}];
const filtrar=(f,q='',p=items)=>selectCatalog(tiendas,p,q,f);
test('los filtros están disponibles',()=>{for(const f of ['Juguerías','Bodegas','Mercado','Farmacia'])assert.equal(homeCategories.filter(x=>x.name===f).length,1)});
test('un comercio, dos filtros, sin duplicar locales',()=>{
 assert.deepEqual(filtrar('Bodegas').stores,[tiendas[0]]);
 assert.deepEqual(filtrar('Juguerías').stores,[tiendas[0]]);
 assert.deepEqual(filtrar('Mercado').stores,tiendas);
 assert.equal(filtrar('').stores.length,2);
});
test('jugos envasados y abarrotes no aparecen como preparados',()=>assert.deepEqual(filtrar('Juguerías').products,[items[0]]));
test('sin productos disponibles no aparece en Juguerías',()=>assert.equal(filtrar('Juguerías','',items.slice(1)).stores.length,0));
test('acepta categorías con y sin tilde y respeta la búsqueda',()=>{
 assert.equal(filtrar('Juguerías','papa',[{...items[0],category:'Jugueria'}]).products.length,1);
 assert.equal(filtrar('Juguerías','pan').products.length,0);
});
test('suspender una sede excluye sus productos y conserva la otra',()=>{
 const shops=['active','suspended'].map((status,id)=>({id,status,name:'Local '+id}));
 const data=mapCatalog(shops,[],shops.map(s=>({id:s.id,business_id:s.id,available:true,price_cents:500})));
 assert.deepEqual(data.restaurants.map(x=>x.id),[0]);assert.equal(data.products.length,1);
});
test('páginas públicas sin etiquetas de piloto y con avisos de límites reales',()=>{
 for(const name of ['compras','terminos','privacidad','contacto','libro-reclamaciones','admin/reclamaciones']){
 const html=readFileSync('preview/'+name+'.html','utf8');
 assert.doesNotMatch(html.replace(/<[^>]+>/g,''),/\b(piloto|pruebas?|QA)\b/i);
 if(name==='libro-reclamaciones')assert.match(html,/no constituye una reclamación formal/);
 }
});
