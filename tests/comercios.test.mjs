import {PGlite} from '@electric-sql/pglite';
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const db=new PGlite();
const query=async(q,args=[])=> (await db.query(q,args)).rows[0];
const sql=name=>readFileSync('supabase/staged/izipay/'+name+'.sql','utf8');
await db.exec(`create schema private;
create table public.pe_businesses(id uuid primary key,name text,status text);
create table private.pe_merchant_applications_qa(business_id uuid,review_status text);
create table private.pe_test_shops(business_id uuid);
create table private.pe_cart_quotes(customer_id uuid,request_id uuid,nonce uuid,business_id uuid,expires_at timestamptz,cents bigint,snapshot jsonb);
create table private.pe_live_attempts(customer_id uuid,request_id uuid,provider_id text,order_id uuid,state text,cents bigint);
create table private.pe_live_mp_events(provider_id text,credited boolean,needs_review boolean,amount_cents bigint);
create table private.pe_orders_qa(customer_id uuid,request_id uuid,id uuid,created_at timestamptz,status text,subtotal_cents bigint,delivery_cents bigint);
create table private.pe_checkout_qa_reservations(customer_id uuid,request_id uuid);
create table private.pe_izipay_cart_qa_reservations(customer_id uuid,request_id uuid);`+sql('merchant')+sql('cutover'));
const id=()=>crypto.randomUUID();
async function make(name,status='active',review='approved',internal=false){
 const b=id(),args=[id(),id(),id()];
 await query('insert into public.pe_businesses values($1,$2,$3)',[b,name,status]);
 await query('insert into private.pe_merchant_applications_qa values($1,$2)',[b,review]);
 if(internal)await query('insert into private.pe_test_shops values($1)',[b]);
 await query(`insert into private.pe_cart_quotes values($1,$2,$3,$4,now()+interval '30 seconds',2690,'{"items":[{}],"fee":690,"subtotal":2000}')`,[...args,b]);
 return {reserve:async()=> (await query('select pe_cards.reserve($1,$2,$3) rid',args)).rid,
 mp:()=>query('insert into private.pe_live_attempts(customer_id,request_id) values($1,$2)',args.slice(0,2))};
}
const credit=async(rid,tx,mode='PRODUCTION',amount=2690)=>(await query("select pe_cards.record_credit($1,'12345678',$2,'PEN','CARD',$3,$4) s",[rid,amount,mode,tx])).s;
test('apagado por defecto',async()=>{await assert.rejects((await make('Local')).reserve,/no rows/);await db.exec("update pe_cards.settings set enabled=true,shop='12345678'")});
for(const name of ['Jijunas','Pacha Fresh','Local nuevo'])test(name+' con aprobación ficticia',async()=>{
 const a=await make(name),rid=await a.reserve();assert.equal(await a.reserve(),rid);await assert.rejects(a.mp,/reservada/);
 const tx=id();assert.equal(await credit(rid,tx),'credited');assert.equal(await credit(rid,tx),'credited');
 assert.equal((await query("select count(*) n from pe_cards.events where reservation=$1",[rid])).n,1);
 assert.equal(await credit(rid,id()),'review');
});
test('suspendido, pendiente e interno quedan fuera',async()=>{
 for(const opts of [['suspended'],['active','pending'],['active','approved',true]])await assert.rejects((await make('Local',...opts)).reserve,/no habilitado/);
});
test('intento previo en MP',async()=>{const a=await make('B');await a.mp();await assert.rejects(a.reserve,/existente/)});
test('entorno o importe distinto',async()=>{
 for(const [mode,amount] of [['TEST',2690],['PRODUCTION',100]])assert.equal(await credit(await (await make('Local')).reserve(),id(),mode,amount),'review');
});
test('corte excluye histórico conservando las filas',async()=>{
 await db.exec(`insert into private.pe_orders_qa values(null,null,'00000000-0000-4000-8000-000000000001','2026-12-01','delivered',300,0);
 insert into private.pe_live_attempts values(gen_random_uuid(),gen_random_uuid(),'mock','00000000-0000-4000-8000-000000000001','confirmed',300);
 insert into private.pe_live_mp_events values('mock',true,false,300);`);
 for(const [d,n] of [['2026-11-01',1],['2026-12-29',0],['2026-11-01',1]])assert.equal((await query("execute pe_sales_since('"+d+" 00:00-05')")).pedidos,n);
});
import {createHmac} from 'node:crypto';
import {reference,receive} from '../supabase/staged/izipay/notification.mjs';
test('IPN simulada verificada hasta PostgreSQL sin crear dos eventos',async()=>{
 const rid=await (await make('Ejemplo')).reserve(),password='fixture-only',shop='12345678';
 const data={shopId:shop,orderCycle:'CLOSED',orderStatus:'PAID',orderDetails:{orderId:reference(rid),mode:'PRODUCTION',orderCurrency:'PEN',orderTotalAmount:2690,orderEffectiveAmount:2690},transactions:[{status:'PAID',shopId:shop,currency:'PEN',amount:2690,uuid:id().replaceAll('-',''),paymentMethodType:'CARD'}]};
 function form(){
  const raw=JSON.stringify(data);
  return new URLSearchParams({'kr-answer':raw,'kr-hash-key':'password','kr-hash-algorithm':'sha256_hmac','kr-hash':createHmac('sha256',password).update(raw).digest('hex')}).toString();
 }
 const ctx={password,lookup:async()=>query('select id,shop,cents from pe_cards.reservation where id=$1',[rid]),review:async()=>{},record:async(...args)=>(await query('select pe_cards.record_credit($1,$2,$3,$4,$5,$6,$7) s',args)).s};
 assert.equal(await receive(form()+'&kr-answer=duplicate',ctx),'invalid');
 assert.equal(await receive(form(),{...ctx,password:'other'}),'invalid');
 data.orderDetails.mode='TEST';assert.equal(await receive(form(),ctx),'invalid');
 data.orderDetails.mode='PRODUCTION';data.transactions[0].paymentMethodType='YAPE';
 assert.equal(await receive(form(),ctx),'review');
 data.transactions[0].paymentMethodType='CARD';
 for(let i=0;i<2;i++)assert.equal(await receive(form(),ctx),'credited');
 assert.equal((await query('select count(*) n from pe_cards.events where reservation=$1',[rid])).n,1);
});
