const assert=require('node:assert/strict'),test=require('node:test'),fs=require('node:fs'),vm=require('node:vm');
const source=fs.readFileSync('assets/js/pe-checkout.js','utf8');
const key='pe.live.pickup.customer';
function scenario(check){
 const data=new Map([[key,'first']]),calls=[],window={};
 const localStorage={getItem:k=>data.get(k),removeItem:k=>data.delete(k)};
 const invoke=async(_, {body})=>{calls.push(body);return {data:await check(data)}};
 vm.runInNewContext(source,{localStorage,window,PEBackend:{client:()=>({functions:{invoke}})}});
 return {calls,data,recover:window.PECheckout.recover};
}
test('reabrir consulta el intento anterior sin enviar un cobro',async()=>{
 const {recover,calls,data}=scenario(()=>({state:'confirmed',order:'o1'}));
 assert.equal(await recover('another'),null);
 assert.equal((await recover('customer')).order,'o1');
 assert.equal(calls.length,1);assert.equal(calls[0].action,'status');assert.equal(calls[0].request,'first');
 assert(!data.has(key));
});
test('sin red, en revisión o respuesta incompleta conserva el identificador',async()=>{
 for(const state of ['offline','review','pending','confirmed']){
  const {recover,data}=scenario(()=>{if(state==='offline')throw Error();return {state}});
  await recover('customer');assert.equal(data.get(key),'first');
 }
});
test('rechazo permite reintentar y la comprobación simultánea se descarta',async()=>{
 const {recover,calls,data}=scenario(()=>({state:'declined'}));
 const [r,second]=await Promise.all([recover('customer'),recover('customer')]);
 assert.equal(second,null);assert.equal(r.state,'declined');assert(!data.has(key));assert.equal(calls.length,1);
});
test('una respuesta anterior no borra un intento más reciente',async()=>{
 const {recover,data}=scenario(store=>{store.set(key,'next');return {state:'confirmed',order:'o1'}});
 assert.equal((await recover('customer')).state,'changed');assert.equal(data.get(key),'next');
});
test('carrito acepta complementos y separa el mínimo de los gastos de entrega',()=>{
 const window={};const ctx={window};
 vm.runInNewContext(source,ctx);
 vm.runInNewContext(fs.readFileSync('assets/js/pe-orders.js','utf8'),ctx);
 const s={restaurantId:'shop',cents:2250,lines:[{line:{qty:2,extraIds:['one']}}],count:2};
 const q={status:'estimated',fee_cents:690,is_open:true,delivery_configured:true};
 const valid=window.PEOrders.canSubmit;
 assert(valid(s,q));assert(!valid({...s,cents:1999},q));
 assert(!valid(s,{...q,is_open:false}));assert(!valid(s,{...q,fee_cents:0}));
 assert(valid(s,{...q,pickup:true,fee_cents:0}));
 assert(!valid(s,{...q,pickup:true}));
});

test('precio especial limitado al producto del local',()=>{
 const window={};vm.runInNewContext(source,{window});
 const x={line:{id:'p',qty:1,extraIds:[]},product:{id:'p',restaurantId:'b',priceCents:300,singleOffer:true}},s={restaurantId:'b',lines:[x],cents:300};
 assert(window.PECheckout.eligible(s));assert(!window.PECheckout.eligible({...s,restaurantId:'otro'}));
 assert(!window.PECheckout.eligible({...s,lines:[x,x]}));assert(!window.PECheckout.eligible({...s,cents:299}));
 x.product.singleOffer=false;assert(!window.PECheckout.eligible(s));
});
