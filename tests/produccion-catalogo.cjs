const test=require('node:test'),assert=require('node:assert/strict');
const {mapCatalog}=require('../assets/js/pe-backend.js');
const {selectCatalog,resolveMenu}=require('../assets/js/customer-home.js');
const {defaultsFor,catalogText}=require('../assets/js/merchant.js');
test('especialidades combinadas y sin duplicar',()=>{
 const names=defaultsFor({category:'Chifa y pollería'});
 for(const item of ['Chaufa','Pollo a la brasa','Sopas'])assert(names.includes(item));
 assert(!names.includes('Ceviches'));assert.equal(new Set(names).size,names.length);
});
test('rubros independientes y textos reversibles',()=>{
 for(const [business_type,expected] of [['market','Abarrotes'],['pharmacy','Medicamentos']]){
  const shop={business_type};
  assert(defaultsFor(shop).includes(expected));assert(!defaultsFor(shop).includes('Entradas'));
  assert.equal(catalogText(shop,'Personaliza tu plato'),'Personaliza este producto');
  assert.equal(catalogText(shop,'Mi carta'),'Mi catálogo');
 }
 assert.equal(catalogText({business_type:'restaurant'},'Mi carta'),'Mi carta');
});
const shops=['a','b'].map(id=>({id,status:'active',name:id}));
const categories=['fruta','pan','bebidas','oculta'].map((id,i)=>({id,name:id,business_id:'a',sort_order:4-i,active:i!==3}));
const product=(category_id,business_id='a',available=true)=>({id:category_id,category_id,name:category_id,business_id,available,price_cents:300});
test('sin locales vacíos, categorías ocultas, ajenas ni vacías y con orden local',()=>{
 const {restaurants,products,categories:cats}=mapCatalog(shops,categories,[product('fruta'),product('pan'),product('bebidas','a',false),product('oculta'),product('fruta','b')]);
 assert.deepEqual(restaurants.map(r=>r.id),['a']);assert.equal(products.length,2);assert.equal(cats.length,2);
 assert.deepEqual(resolveMenu(restaurants,products,'a').categories,['pan','fruta']);
});
test('una coincidencia por nombre no recupera locales vacíos',()=>{
 assert.equal(selectCatalog(shops,[],'b','').stores.length,0);
 assert.equal(resolveMenu(shops,[],'b').store,null);
});
