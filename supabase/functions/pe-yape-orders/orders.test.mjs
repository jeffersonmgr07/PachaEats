import {handle} from './orders.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
const id='00000000-0000-4000-8000-000000000001', provider='ORD01ABCDEFGHIJKLMNOPQRSTUVWX';
const config={PE_MP_PROD_PUBLIC_KEY:'APP_USR-example',PE_MP_PROD_ACCESS_TOKEN:'APP_USR-private',PE_MP_PROD_COLLECTOR_ID:'123',PE_MP_PROD_WEBHOOK_SECRET:'secret',SUPABASE_URL:'https://db.invalid',SUPABASE_SERVICE_ROLE_KEY:'service'};
const response=async (body,send,auth=true)=>handle(new Request('https://example.org',{method:'POST',headers:auth?{authorization:'Bearer example'}:{},body:JSON.stringify(body)}),k=>config[k],send);
const pay={action:'pay',request:id,phone:'900000001',token:'example123456',cents:1};
test('reject anonymous requests before database access',async()=>assert.equal((await response(pay,()=>assert.fail(),false)).status,401));
test('one charge, authoritative amount, actual API response without live_mode, server reconciliation',async()=>{
 let charged=0,confirmed=false;
 const send=async(url,opts)=>{
 const b=JSON.parse(opts.body||'{}');
 if(url.endsWith('/user'))return Response.json({id,email:'buyer@example.org',email_confirmed_at:'today'});
 if(url.endsWith('pe_yape_pickup'))return Response.json(b.p_action==='status'?{state:'confirmed',order:id}:{id,start:!charged,state:'claimed',request:id});
 if(url.endsWith('/orders')){
 charged++;
 assert.equal(b.total_amount,'3.00');assert.equal(b.transactions.payments[0].payment_method.id,'yape');
 assert.equal(opts.headers['X-Idempotency-Key'],id);
 return Response.json({id:provider});
 }
 if(url.endsWith('pe_yape_result'))return new Response(null);
 if(url.endsWith(provider))return Response.json({id:provider,type:'online',processing_mode:'automatic',currency:'PEN',country_code:'PER',user_id:'123',integration_data:{application_id:'1773989468549174'},external_reference:id,total_amount:'3.00',total_paid_amount:'3.00',status:'processed',status_detail:'accredited',transactions:{payments:[{id:'PAY123',amount:'3.00',paid_amount:'3.00',payment_method:{id:'yape'},status:'processed',status_detail:'accredited'}]}});
 if(url.endsWith('pe_live_mp_observe')){confirmed=b.p_credited;return new Response(null)}
 throw Error('Unexpected route');
 };
 await response(pay,send);await response(pay,send);
 assert.ok(confirmed);assert.equal(charged,1);
 assert.equal((await (await response({action:'status',request:id},send)).json()).order,id);
});
test('disallow unlisted customer',async()=>{
 let calls=0;
 const r=await response(pay,async url=>{calls++;return Response.json(url.endsWith('/user')?{id,email:'a@example.org',email_confirmed_at:'today'}:{state:'unavailable'})});
 assert.equal((await r.json()).state,'unavailable');assert.equal(calls,2);
});
