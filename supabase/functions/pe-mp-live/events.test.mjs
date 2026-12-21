import {receive,evidence} from './events.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import {createHmac} from 'node:crypto';
const id='ORD01ABCDEFGHIJKLMNOPQRSTUVWX', seller='1234', total='3.00';
const tx={payment_method:{id:'yape'},id:'PAYPE1234',amount:total,paid_amount:total,status:'processed',status_detail:'accredited'};
const o={id,user_id:seller,live_mode:true,processing_mode:'automatic',currency:'PEN',type:'online',
external_reference:'00000000-0000-4000-8000-000000000002',total_amount:total,total_paid_amount:total,
transactions:{payments:[tx]},status:'processed',status_detail:'accredited'};
test('reject test, foreign merchant and mismatched amount',()=>{
 assert.equal(evidence({...o,live_mode:false},id,seller),null);
 assert.equal(evidence(o,id,'4321'),null);
 assert.equal(evidence({...o,total_paid_amount:'2.00'},id,seller).p_credited,false);
});
test('unsigned notifications never call provider',async()=>{
 const r=await receive(new Request('https://example.org',{method:'POST'}),()=>null);
 assert.equal(r.status,401);
});
test('signature and independent GET precede sanitized record',async()=>{
 const ts=Date.now(), v=createHmac('sha256','fixture').update('id:'+id.toLowerCase()+';request-id:abc;ts:'+ts+';').digest('hex');
 const req=new Request('https://example.org?data.id='+id,{method:'POST',headers:{'x-request-id':'abc','x-signature':'ts='+ts+',v1='+v}});
 const events=[];
 const r=await receive(req,k=>({PE_MP_PROD_WEBHOOK_SECRET:'fixture',PE_MP_PROD_ACCESS_TOKEN:'APP_USR-fixture',PE_MP_PROD_COLLECTOR_ID:seller})[k],
 async(url,opts)=>{events.push([url,opts.body]);return Response.json(o)});
 assert.equal(r.status,200);
 assert.equal(events[0][0],'https://api.mercadopago.com/v1/orders/'+id);
 assert.equal(JSON.parse(events[1][1]).p_credited,true);
});

test('live Orders ID and app binding when live_mode is omitted',()=>{
 const real={...o,live_mode:undefined,country_code:'PER',integration_data:{application_id:'1773989468549174'}};
 assert.equal(evidence(real,id,seller).p_credited,true);
 assert.equal(evidence({...real,integration_data:{}},id,seller),null);
 for(const bad of ['ORDTST0123456789ABCDEFGHJKL','ORD01','ORD01/../../me',id+'Z'])assert.equal(evidence({...real,id:bad},bad,seller),null);
});