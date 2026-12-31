const test=require('node:test');
const assert=require('node:assert/strict');
const {otherStore}=require('../preview/assets/js/customer-home.js');
const basket=require('../preview/assets/js/pe-basket.js');
const fries={id:'fries',restaurantId:'jijunas',priceCents:200};
const second={id:'soup',restaurantId:'another',priceCents:1900};
const stores=[{id:'jijunas',isOpen:true},{id:'another',isOpen:true}];
const line=id=>({id,qty:1,extraIds:[]});
test('Una oferta oculta no bloquea la cesta vacía y se reemplaza al agregar',()=>{
 const cart=[line('wings')];
 const available=[fries];
 assert.equal(otherStore(basket.summary(cart,available),fries.restaurantId),false);
 const after=basket.add(cart,fries,1,[],available,stores);
 assert.equal(after.length,1);
 assert.equal(after[0].id,fries.id);
 assert.equal(basket.summary(after,available).cents,200);
});
test('Se mantiene la restricción cuando sí hay artículos de otro local',()=>{
 const cart=[line('soup')],products=[second,fries];
 const summary=basket.summary(cart,products);
 assert.equal(otherStore(summary,fries.restaurantId),true);
 assert.equal(otherStore(summary,second.restaurantId),false);
 assert.equal(basket.add(cart,fries,1,[],products,stores),null);
});
