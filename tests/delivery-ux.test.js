const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs');
const U=require('../assets/js/delivery-ux.js');
test('customer checkpoints preserve every real status without inventing intermediate events',()=>{
 const all=['pending_restaurant','accepted','preparing','ready','picked_up','on_the_way','delivered'];
 assert.deepEqual(all.map(U.stepIndex),[0,1,1,2,2,3,4]);
 for(const status of all){assert(U.STATUS[status]);const p=U.customerProgress({status});assert.equal(p.filter(x=>x.current).length,status==='delivered'?0:1);if(status==='delivered')assert(p.every(x=>x.done));}
 assert.equal(U.stepIndex('cancelled'),-1);assert.equal(U.stepIndex('rejected'),-1);
});
test('rider map target locks delivery location until the confirmed pickup',()=>{
 const pickup={latitude:-12.2,longitude:-76.9},destination={latitude:-12.3,longitude:-76.8},position={latitude:-12.25,longitude:-76.85};
 for(const status of ['accepted','preparing','ready']){const o={status,pickup,destination};assert.equal(U.mapPoints(o,position,true).target,pickup);assert.equal(U.riderPhase(o).target,'pickup');}
 for(const status of ['picked_up','on_the_way']){const o={status,pickup,destination};assert.equal(U.mapPoints(o,position,true).target,destination);assert.equal(U.riderPhase(o).target,'destination');assert.equal(U.mapPoints(o,position,false).target,pickup);}
 assert.equal(U.mapPoints({status:'ready',pickup:{}},position,false).target,null);
 assert.equal(U.mapPoints({status:'ready',pickup},{latitude:null,longitude:0},true).location,null);
});
test('pickup receipt only on an observed transition for the same order',()=>{
 const ready={id:'a',status:'ready'},picked={id:'a',status:'picked_up'};
 assert(U.pickupTransition(ready,picked));assert(!U.pickupTransition(picked,picked));assert(!U.pickupTransition(null,picked));assert(!U.pickupTransition(ready,{...picked,id:'b'}));assert(!U.pickupTransition(ready,{id:'a',status:'ready'}));
});
test('OpenStreetMap default, Google hosted map opt-in, support for live map slot and actual rider PIN flow',()=>{
 const customer=fs.readFileSync('assets/js/customer-tracking.js','utf8'),rider=fs.readFileSync('assets/js/rider-portal.js','utf8'),orders=fs.readFileSync('assets/js/orders-page.js','utf8');
 assert.match(customer,/PE_CONFIG\?\.googleMapsEnabled===true/);assert.match(customer,/card.querySelector\('\.pe-tracking-slot'\)/);assert.match(orders,/PEDeliveryUX.customerHeader/);assert.match(rider,/UX.pickupTransition\(previousAssignment,f.assigned\)/);assert.match(rider,/o.pickup_verified_by_merchant/);assert.match(rider,/R.nextAction\(o\)/);assert.doesNotMatch(rider,/setInterval\([^)]*countdown/i);
});
