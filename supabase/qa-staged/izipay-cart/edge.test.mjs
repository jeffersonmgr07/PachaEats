import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {stripTypeScriptTypes} from 'node:module';
import {signature} from './izipay.mjs';
const vals={SUPABASE_URL:'https://project.example',SUPABASE_SERVICE_ROLE_KEY:'service-mock',SUPABASE_ANON_KEY:'anon-mock',PE_IZI_QA_ENABLED:'1',PE_IZI_CART_QA_ENABLED:'1',PE_IZI_QA_API_PASSWORD:'testpassword_12345678901234567890',PE_IZI_QA_SHOP_ID:'12345678',PE_IZI_QA_PUBLIC_KEY:'12345678:testpublickey_example',PE_MP_QA_CUSTOMER_ID:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'};
let handler, calls=[], state='new', user=vals.PE_MP_QA_CUSTOMER_ID, formToken=null;
const reservation='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',order='cccccccc-cccc-4ccc-8ccc-cccccccccccc';
globalThis.Deno={env:{get:k=>vals[k]},serve:fn=>handler=fn};
const json=x=>new Response(JSON.stringify(x),{headers:{'Content-Type':'application/json'}});
globalThis.fetch=async(url,init={})=>{
  calls.push({url,init});const body=init.body?JSON.parse(init.body):{};
  if(url.endsWith('/auth/v1/user'))return json({id:user});
  if(url.endsWith('/pe_izipay_cart_qa_reserve'))return json(reservation);
  if(url.endsWith('/pe_izipay_cart_qa_claim')){
    let started=false;
    if(body.p_claim&&state==='new'){state='creating';started=true;}
    if(body.p_token&&state==='creating'){state='ready';formToken=body.p_token;}
    return json({id:reservation,amount:3290,state,started,order_id:state==='confirmed'?order:null,expired:false,formToken});
  }
  if(url.endsWith('/pe_izipay_cart_qa_lookup'))return json({state:'not_found'});
  if(url.endsWith('/Charge/CreatePayment'))return json({status:'SUCCESS',answer:{formToken:'form-mock'}});
  if(url.endsWith('/pe_izipay_cart_qa_settle')){state='confirmed';return json(order);}
  throw Error('unexpected URL');
};
const src=stripTypeScriptTypes(readFileSync(new URL('./index.ts',import.meta.url),'utf8'));
writeFileSync(new URL('./cart-index.test-runtime.mjs',import.meta.url),src);
await import('./cart-index.test-runtime.mjs');
const req=(body,auth='user-jwt')=>new Request('https://project.example/functions/v1/pe-izipay-qa',{method:'POST',headers:{authorization:'Bearer '+auth,origin:'https://pachaeats.com','content-type':'application/json'},body:JSON.stringify(body)});
const cart={p_business:reservation,p_address:reservation,p_request:order,p_expected:3290,p_lines:[{id:order,qty:1,extraIds:[]}]};
const payload={shopId:vals.PE_IZI_QA_SHOP_ID,orderCycle:'CLOSED',orderStatus:'PAID',orderDetails:{mode:'TEST',orderId:'pe-izi-cart-'+reservation.replaceAll('-',''),orderCurrency:'PEN',orderTotalAmount:3290,orderEffectiveAmount:3290},transactions:[{shopId:vals.PE_IZI_QA_SHOP_ID,amount:3290,currency:'PEN',status:'PAID',uuid:'c'.repeat(32),paymentMethodType:'CARD'}]};
async function ipn(p,valid=true){const r=JSON.stringify(p),hash=valid?await signature(r,vals.PE_IZI_QA_API_PASSWORD):'0'.repeat(64);return handler(new Request('https://project.example/functions/v1/pe-izipay-qa/webhook',{method:'POST',headers:{'content-type':'application/x-www-form-urlencoded'},body:new URLSearchParams({'kr-answer':r,'kr-hash':hash,'kr-hash-key':'password','kr-hash-algorithm':'sha256_hmac'})}));}
test('cart disabled, unauthorized user, one CreatePayment and recovery',async()=>{
 vals.PE_IZI_CART_QA_ENABLED='0'; assert.equal((await handler(req({action:'cart_create',cart}))).status,503);
 vals.PE_IZI_CART_QA_ENABLED='1';user='not-tester';assert.equal((await handler(req({action:'cart_create',cart}))).status,403);
 user=vals.PE_MP_QA_CUSTOMER_ID;
 const a=await (await handler(req({action:'cart_create',cart}))).json();assert.equal(a.state,'ready');assert.equal(a.amount,3290);
 const b=await (await handler(req({action:'cart_create',cart}))).json();assert.equal(b.formToken,'form-mock');
 assert.equal(calls.filter(c=>c.url.endsWith('/Charge/CreatePayment')).length,1);
 const provider=calls.find(c=>c.url.endsWith('/Charge/CreatePayment'));assert.equal(JSON.parse(provider.init.body).amount,3290);
 const reserve=calls.find(c=>c.url.endsWith('/pe_izipay_cart_qa_reserve'));assert.equal(reserve.init.headers.authorization,'Bearer user-jwt');
 const lookup=await(await handler(req({action:'cart_status',requestId:order}))).json();assert.equal(lookup.state,'not_found');
});
test('IPN rejects invalid signature, real mode and wrong currency, settles only signed TEST',async()=>{
 const prior=calls.filter(c=>c.url.endsWith('/pe_izipay_cart_qa_settle')).length;
 assert.equal((await ipn(payload,false)).status,401);
 const p=structuredClone(payload);p.orderDetails.mode='PRODUCTION';assert.equal((await(await ipn(p)).json()).confirmed,false);
 p.orderDetails.mode='TEST';p.orderDetails.orderCurrency='USD';assert.equal((await(await ipn(p)).json()).confirmed,false);
 assert.equal(calls.filter(c=>c.url.endsWith('/pe_izipay_cart_qa_settle')).length,prior);
 assert.equal((await(await ipn(payload)).json()).confirmed,true);
 assert.equal((await(await handler(req({action:'cart_status',reservation}))).json()).order_id,order);
});
