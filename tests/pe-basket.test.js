const test=require('node:test');const assert=require('node:assert/strict');const B=require('../assets/js/pe-basket.js');
const p={id:'a',restaurantId:'r',priceCents:2490,extras:[{id:'x',priceCents:400},{id:'y',priceCents:490}]},q={id:'b',restaurantId:'s',priceCents:1800,extras:[]};const products=[p,q],stores=[{id:'r',isOpen:true},{id:'s',isOpen:true}];
test('precios de opciones y total',()=>assert.equal(B.quote(p,['x','y']).unitCents,3380));
test('rechaza opción ajena y duplicada',()=>{assert.equal(B.quote(p,['z']),null);assert.equal(B.quote(p,['x','x']),null);});
test('agrupa configuraciones iguales',()=>{const a=B.add([],p,2,['x'],products,stores);assert.equal(B.add(a,p,3,['x'],products,stores)[0].qty,5);});
test('separa configuraciones diferentes',()=>assert.equal(B.add(B.add([],p,1,[],products,stores),p,1,['x'],products,stores).length,2));
test('rechaza otro comercio y cerrado',()=>{assert.equal(B.add(B.add([],p,1,[],products,stores),q,1,[],products,stores),null);assert.equal(B.add([],p,1,[],products,[]),null);});
test('limpia datos obsoletos',()=>assert.equal(B.reconcile([{id:'a',qty:1,extraIds:['z']}],products).length,0));