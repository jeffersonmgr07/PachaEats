// Run with node tests/pe-analytics.cjs. No network or customer data.
const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const dir=fs.existsSync('assets/js/pe-analytics.js')?'assets/js/':'preview/assets/js/';
const source=fs.readFileSync(dir+'pe-analytics.js','utf8'),B=require('../'+dir+'pe-basket.js');
const p={id:'p1',restaurantId:'r1',price:12,name:'Pizza',category:'Pizzas'},store={id:'r1',name:'Local',isOpen:true};
const cart=[{id:p.id,qty:2,extraIds:[]}],s=B.summary(cart,[p]);
assert.equal(s.cents,2400);
function boot(consent='yes',mem=new Map(),shared=new Map()){
 const scripts=[],listeners={},el=()=>({style:{},setAttribute(){},append(){},addEventListener(n,f){this[n]=f}});
 const hero=el(),observers=[],target={querySelector:()=>({dataset:{favorite:p.id}})};
 class IO{constructor(cb){observers.push(cb)}observe(){}disconnect(){}unobserve(){}}
 const window={addEventListener(n,f){listeners[n]=f},PE:{data:{products:[p],restaurants:[store]}},PEBasket:B,PEAddresses:{districts:['Lurín']},IntersectionObserver:IO};
 const ctx=vm.createContext({window,IntersectionObserver:IO,URL,URLSearchParams,
   location:new URL('https://pachaeats.com/preview/?utm_source=test&order=SECRET#offers-section'),
   localStorage:{getItem:k=>k==='pe_ga_consent_v1'?consent:k==='pe_clarity_v1'?'no':shared.get(k)||null,setItem:(k,v)=>shared.set(k,v),removeItem:k=>shared.delete(k)},
   sessionStorage:{setItem:(k,v)=>mem.set(k,v),getItem:k=>mem.get(k)||null,removeItem:k=>mem.delete(k)},
   document:{referrer:'https://example.org/private/SECRET',head:{append:x=>scripts.push(x.src)},body:el(),createElement:el,addEventListener(){},querySelectorAll:()=>[target],getElementById:k=>k==='home-slide'?hero:null},
   setTimeout:f=>f(),clearTimeout(){}});
 vm.runInContext(source,ctx);vm.runInContext(source,ctx);
 const events=n=>(window.dataLayer||[]).filter(e=>e[0]==='event'&&e[1]===n).map(e=>e[2]);
 return {a:window.PEStats,events,window,scripts,hero,show:()=>observers.forEach(cb=>cb([{target,isIntersecting:true,intersectionRatio:.7}])),revoke:()=>{consent='no';listeners.storage()}};
}
for(const consent of ['no',null]){
 const {a,window,scripts}=boot(consent);a.menu(store);a.search('pizza',1);a.view(p);a.checkout(s,{});a.payment('card');a.confirmed('1');
 assert.equal(scripts.length,0);assert.equal(window.dataLayer,undefined);
}
const mem=new Map([['pe_ga_actions_v1',JSON.stringify([['sign_up','email',Date.now()],['promo_entry','email',Date.now()]])]]);
const {a,events,window,scripts,hero,show,revoke}=boot('yes',mem);
assert.deepEqual(scripts,['https://www.googletagmanager.com/gtm.js?id=GTM-NW924TZH']);
assert.equal(events('sign_up').length,1);assert.equal(events('promo_entry').length,1);
a.slide('cashback');show();show();hero.click();a.store(store);a.menu(store);a.filter('Pizza');
a.search('SECRET 123456789 pizza',0);a.search('SECRET',2);a.favorite(p,true);a.select(p);a.view(p);a.add(p,2,()=>[]);
a.changes(cart,[]);a.cart(s);a.cart(s);a.area('SECRET',false,'unavailable');a.area('Lurín',true,'estimated');
a.checkout(s,{pickup:true});a.payment('yape');a.attempt('yape');a.issue('yape_declined');a.issue('checkout_error');
a.checkout(s,{pickup:true});a.payment('card');a.issue('cancelled');
a.checkout(s,{pickup:true});a.payment('card');a.issue('pending');
for(const n of ['view_section','view_promotion','select_promotion','select_restaurant','view_restaurant','select_content','view_item_list','search_no_results','add_to_wishlist','select_item','view_item','add_to_cart','remove_from_cart','view_cart','begin_checkout','payment_attempt','payment_error','payment_cancelled','payment_pending'])assert.equal(events(n).length,1,n);
assert.equal(events('add_payment_info').length,3);assert.equal(events('purchase').length,0);
assert.equal(events('remove_from_cart')[0].value,24);
assert.equal(events('search')[0].search_term,'pizza');assert.equal(events('service_area_check')[1].service_area,'Lurín');
assert(!JSON.stringify(window.dataLayer).includes('SECRET'));
const row={id:'test',status:'accepted',subtotal_cents:2400,delivery_cents:0,items:[{name:p.name,line_cents:2400,qty:2}]};
a.confirmed('test');const follow=boot('yes',mem);
follow.a.purchase([]);follow.a.purchase([row]);follow.a.purchase([row]);
assert.equal(follow.events('purchase').length,1);
const sale=follow.events('purchase')[0];assert.equal(sale.value,24);assert.equal(sale.items[0].item_id,p.id);assert.equal(sale.payment_type,'card');
assert.equal(boot('yes',mem).events('sign_up').length,0);
a.confirmed('test');a.purchase([{...row,status:'cancelled'}]);a.purchase([row]);assert.equal(events('purchase').length,0);
a.confirmed('test');revoke();a.view(p);assert.equal(events('view_item').length,1);assert(!mem.has('pe_ga_purchase'));
console.log('OK: consent, privacy, catalog, campaigns, checkout, recovery, purchase and deduplication');

async function verifyPurchases(){
 const shared=new Map(),m=new Map(),one=boot('yes',m,shared);
 const order={id:'delivery-test',status:'delivered',address:{service:'delivery'},subtotal_cents:300,delivery_cents:190,total_cents:490,
   items:[{id:'fries',name:'Papas',line_cents:300,unit_cents:300,qty:1}]};
 one.a.confirmed(order.id,'yape');
 const two=boot('yes',new Map(m),shared);
 let chain=Promise.resolve();
 const locks={request:(key,fn)=>chain=chain.then(fn)};
 for(const t of [one,two])t.window.navigator={locks};
 await Promise.all([one.a.purchase([order]),two.a.purchase([order])]);
 const hits=()=>[...one.events('purchase'),...two.events('purchase')];
 assert.equal(hits().length,1);
 const hit=hits()[0];
 assert.equal(hit.value,3);assert.equal(hit.shipping,1.9);assert.equal(hit.currency,'PEN');
 assert.equal(hit.items[0].item_id,'fries');assert.equal(hit.payment_type,'yape');
 assert.equal(hit.transaction_id,order.id);assert.equal(hit.shipping_tier,'delivery');
 one.a.confirmed(order.id);await one.a.purchase([order]);
 assert.equal(hits().length,1);
 const reload=boot('yes',new Map(),shared);
 reload.a.confirmed(order.id);reload.a.purchase([order]);assert.equal(reload.events('purchase').length,0);
 const pickup={...order,id:'pickup-test',address:{service:'pickup'},delivery_cents:0,total_cents:300};
 two.a.confirmed(pickup.id,'card');
 for(const bad of [{status:'pending'},{total_cents:301},{subtotal_cents:301},{items:[]},{delivery_cents:-1},{items:[{...order.items[0],qty:2}]}]){
   await two.a.purchase([{...pickup,...bad}]);assert.equal(hits().length,1);
 }
 await two.a.purchase([pickup]);assert.equal(hits().length,2);
 assert.equal(hits()[1].payment_type,'card');assert.equal(hits()[1].shipping,0);
 assert.equal(hits()[1].shipping_tier,'pickup');
 const rejected={...order,id:'rejected-test',status:'rejected'};
 two.a.confirmed(rejected.id);await two.a.purchase([rejected]);assert.equal(hits().length,2);
 two.revoke();assert.equal(shared.size,0);
 console.log('OK: simultaneous tabs, retries, reload, pickup, delivery, rejected orders, amounts and consent');
}
verifyPurchases().catch(e=>{console.error(e);process.exitCode=1});
