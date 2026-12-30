import vm from 'node:vm';
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {handle} from '../supabase/functions/pe-yape-cart/orders.mjs';
const id='1d59cce1-5fb7-415d-ad92-adaa81aa5326',restaurantId='eaf03000-0000-4000-8000-000000000001';
test('La excepción del carrito se limita a una porción de Jijunas',()=>{
 const window={};
 vm.runInNewContext(fs.readFileSync('preview/assets/js/pe-checkout.js','utf8'),{window});
 const x={line:{qty:1,id,extraIds:[]},product:{id,priceCents:200,restaurantId,singleOffer:true}};
 const s={restaurantId,lines:[x],cents:200};
 const ok=window.PECheckout.eligible;
 assert.ok(ok(s));
 assert.ok(!ok({...s,restaurantId:crypto.randomUUID()}));
 assert.ok(!ok({...s,lines:[x,x]}));
 x.line.qty=2;assert.ok(!ok({...s,cents:400}));
 x.product.singleOffer=false;assert.ok(!ok(s));
});
test('Mercado Pago solo habilita S/ 2 para las papas con recojo y cotización',async()=>{
 const cart={p_address:'00000000-0000-4000-8000-000000000000',p_business:restaurantId,p_expected:200,p_lines:[{id,qty:1,extraIds:[]}]};
 const env=k=>k.endsWith('_ID')?'123':'APP_USR-fixture';
 const send=async url=>{if(url.endsWith('/user'))return Response.json({id:crypto.randomUUID(),email:'fixture@example.org',email_confirmed_at:true});assert.ok(url.endsWith('pe_cart_quote'));return Response.json(crypto.randomUUID())};
 const run=async()=> (await handle(new Request('https://example.org',{method:'POST',headers:{Authorization:'Bearer fixture'},body:JSON.stringify({action:'config',cart,request:crypto.randomUUID()})}),env,send)).json();
 assert.equal((await run()).state,'ready');
 cart.p_address=crypto.randomUUID();assert.equal((await run()).state,'unavailable');
});
