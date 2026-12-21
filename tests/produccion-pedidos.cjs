const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const test=require('node:test');
const PEOrders=require('../assets/js/pe-orders.js');
const src=fs.readFileSync('assets/js/orders-page.js','utf8');
for(const role of ['customer','merchant'])test(role+' lista, historial, actualización y recojo',async()=>{
 class Element{
  constructor(tag){this.tag=tag;this.children=[];this.dataset={};this.classList={add(){}};}
  querySelectorAll(){return []} setAttribute(){} addEventListener(){} remove(){}
  replaceChildren(...children){this.children=children} append(...children){this.children.push(...children)}
  get links(){return [this.href,...this.children.flatMap(c=>c?.links||[])].filter(Boolean)}
 }
 const elements={},get=id=>elements[id]??=new Element(id);
 const body=new Element('body');body.dataset.ordersRole=role;
 const db={auth:{getUser:async()=>({data:{user:{}}})},rpc:async name=>({data:name==='pe_my_role'?'customer':[{business_id:'a'}]}),from:()=>({select:()=>({in:()=>({order:async()=>({data:[{id:'a',name:'Local'}]})})})})};
 const row=(id,status,day)=>({id,code:id,status,items:[],business_name:'Local',created_at:'2026-12-'+day+'T15:00:00Z',pickup_local:true,address:{latitude:-12.2,longitude:-76.9,service:'pickup'}});
 const rows=[row('old','cancelled',10),row('recent','rejected',12)];
 const events={};let requests=0;
 const ctx={document:{body,getElementById:get,createElement:t=>new Element(t),addEventListener:(t,cb)=>events[t]=cb},location:{search:''},URLSearchParams,PEBackend:{client:()=>db},window:{PEOrders:{...PEOrders,list:async()=>{requests++;return rows}},addEventListener(){}},PEDeliveryUX:{customerHeader:o=>o.code},setInterval(){}};
 await vm.runInNewContext(src,ctx);
 const ids=()=>get('order-list').children.map(c=>c.dataset.orderId);
 assert.deepEqual(ids(),['recent','old'],get('status').textContent);
 assert.equal(get('order-list').links.length,0);
 rows.push(row('new','ready',13));await get('refresh').onclick();
 assert.deepEqual(ids(),['new']);
 assert.equal(get('order-list').links.length,role==='merchant'?0:1);
 get('order-view-toggle').onclick();await new Promise(setImmediate);
 assert.deepEqual(ids(),['recent','old']);
 await get('refresh').onclick();assert.deepEqual(ids(),['recent','old']);
 rows.push(row('next','ready',14));await get('refresh').onclick();
 assert.deepEqual(ids(),['new','next']);
 ctx.scrollY=0;const before=requests;
 const pull=()=>{events.touchstart({target:{closest:()=>null},touches:[{clientX:1,clientY:5}]});return events.touchend({changedTouches:[{clientX:3,clientY:110}]})};
 await Promise.all([pull(),pull()]);assert.equal(requests,before+1);
});
test('recojo nunca inicia despacho propio',()=>{
 for(const pickup of [{pickup_local:true},{address:{service:'pickup'}}]){
 const order={...pickup,status:'ready',fulfillment:'own'};
 assert.equal(PEOrders.actions(order)[0][0],'deliver');
 assert(!PEOrders.actions({...order,status:'preparing',can_request_rider:true}).some(([a])=>a==='request_rider'));
 assert.deepEqual(PEOrders.actions({...order,pin_locked:true}),[]);
 }
});
