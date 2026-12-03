const test=require('node:test');const assert=require('node:assert/strict');const {resolveMenu,selectCatalog}=require('../assets/js/customer-home.js');
const rs=[{id:'a',slug:'jijunas',name:'Jijunas'},{id:'b',slug:'pacha-wok',name:'Pacha Wok'}];
const ps=[{id:'1',restaurantId:'a',category:'Alitas',name:'Alitas BBQ',available:true},{id:'2',restaurantId:'a',category:'Hamburguesas',name:'Cheese Burger',available:true},{id:'3',restaurantId:'b',category:'Chifa',name:'Arroz Chaufa',available:true},{id:'4',restaurantId:'a',category:'Alitas',available:false}];
test('selección por slug',()=>assert.equal(resolveMenu(rs,ps,'jijunas').store.id,'a'));
test('selección por UUID/ID',()=>assert.equal(resolveMenu(rs,ps,'b').store.slug,'pacha-wok'));
test('menú aislado y sin agotados',()=>assert.deepEqual(resolveMenu(rs,ps,'a').menu.map(p=>p.id),['1','2']));
test('categorías propias',()=>assert.deepEqual(resolveMenu(rs,ps,'a').categories,['Alitas','Hamburguesas']));
test('local desconocido',()=>assert.deepEqual(resolveMenu(rs,ps,'x'),{store:null,menu:[],categories:[]}));
test('búsqueda y categoría dentro del menú',()=>{const r=resolveMenu(rs,ps,'a');assert.deepEqual(selectCatalog([r.store],r.menu,'cheese','Hamburguesas').products.map(p=>p.id),['2']);});
