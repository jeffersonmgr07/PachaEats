const {periodBounds,actions,reviewReasons,modality}=require('../assets/js/admin-qa.js');
const test=require('node:test'),assert=require('node:assert/strict');
const dates=(key,iso)=>periodBounds(key,null,null,new Date(iso));
test('Lima antes y después de medianoche',()=>{
 assert.deepEqual(dates('today','2027-01-01T04:59:59Z'),['2026-12-31','2026-12-31']);
 assert.deepEqual(dates('yesterday','2027-01-01T05:00:00Z'),['2026-12-31','2026-12-31']);
 assert.deepEqual(dates('today','2027-01-01T05:00:00Z'),['2027-01-01','2027-01-01']);
});
test('semana desde lunes con cruce de año y domingo',()=>{
 assert.deepEqual(dates('week','2027-01-04T04:59:59Z'),['2026-12-28','2027-01-03']);
 assert.deepEqual(dates('lastWeek','2027-01-04T05:00:00Z'),['2026-12-28','2027-01-03']);
});
test('meses completos, febrero bisiesto y todo',()=>{
 assert.deepEqual(dates('month','2028-02-11T13:00:00Z'),['2028-02-01','2028-02-29']);
 assert.deepEqual(dates('lastMonth','2027-01-11T13:00:00Z'),['2026-12-01','2026-12-31']);
 assert.deepEqual(periodBounds('all'),[null,null]);
});
test('rango no acepta fechas inválidas ni invertidas',()=>{
 assert.throws(()=>periodBounds('range','2026-02-29','2026-03-01'));
 assert.throws(()=>periodBounds('range','2026-10-30','2026-10-29'));
 assert.deepEqual(periodBounds('range','2026-11-30','2026-12-01'),['2026-11-30','2026-12-01']);
});
test('recojo no ofrece liberar un repartidor aunque haya datos inconsistentes',()=>{
 const o={pickup_local:true,rider_assigned:true,status:'ready'};
 assert.equal(modality(o),'Recojo en local');assert.equal(actions(o).length,1);
 assert.equal(actions({...o,pickup_local:false}).length,2);
});
test('alertas separadas, sin confundir reseña ausente con puntuación baja',()=>{
 assert.deepEqual(reviewReasons({merchant_stars:null,rider_stars:4}),[]);
 assert.equal(reviewReasons({pin_locked:true,payment_review:true,rider_stars:2}).length,3);
});
test('la tarifa respeta el límite dentro de la cobertura y el redondeo elegido',()=>{
 const {validPrice}=require('../assets/js/admin-qa.js');
 const c={fee:690,extra:100,included:3000,radius:5000,mode:'started'};
 assert(validPrice(c));assert(!validPrice({...c,extra:1500}));
 assert(validPrice({...c,extra:1500,mode:'flat'}));assert(!validPrice({...c,mode:'otro'}));
 assert(validPrice({...c,extra:1500,radius:4500,mode:'proportional'}));
});

test('tramos iniciados de 500 m y límite de tarifa',()=>{
 const {validPrice}=require('../assets/js/admin-qa.js');
 const c={mode:'half_started',radius:3500,fee:2950,included:3000,extra:100};
 assert(validPrice(c));assert(!validPrice({...c,radius:3501}));
 assert(!validPrice({...c,fee:690,extra:101}));
 assert(validPrice({...c,fee:690,radius:5000}));
});
