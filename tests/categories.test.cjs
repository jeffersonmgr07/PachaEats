const {test}=require('node:test');
const assert=require('node:assert/strict');
const {selectCatalog,homeCategories}=require('../preview/assets/js/customer-home.js');
const stores=['Alitas','Chifa','Pizzería','Hamburguesería','Juguería','Combos','Supermercado','Botica','Mini market'].map((category,id)=>({category,id}));
const items=stores.map(r=>({restaurantId:r.id,name:'Producto',category:'Carta'}));
for(const [id,c] of homeCategories.entries()){
 test(c.name,()=>{
   const result=selectCatalog(stores,items,'',c.name);
   assert.deepEqual(result.stores,[stores[id]]);
   assert.deepEqual(result.products,[items[id]]);
   assert.deepEqual(selectCatalog([{id,category:'Restaurante'}],[{restaurantId:id,category:c.name}],'',c.name).stores.map(x=>x.id),[id]);
 });
}
test('Nombre del producto, búsqueda, visibilidad y menú del local',()=>{
 const all=[{restaurantId:0,name:'Chaufa de pollo',category:'Fondos'},{restaurantId:0,name:'Pizza',available:false}, {restaurantId:9,name:'Pizza'}];
 assert.equal(selectCatalog(stores,all,'pollo','Chifas').stores.length,1);
 assert.equal(selectCatalog(stores,all,'','Pizzas').stores.length,0);
 assert.equal(selectCatalog(stores,all,'','Alitas',true).products.length,0);
 assert.equal(selectCatalog(stores,all,'','Fondos',true).products.length,1);
});
