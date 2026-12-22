import {getRole} from './native-roles.mjs';
import {projectNumber,validateFirebase} from './firebase-config.mjs';
import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
const registrations={
 customer:'9cb105548cf15378dd011c',admin:'349df9ea78d57b36dd011c',
 merchant:'76104746d7276096dd011c',rider:'95d6d2c5274a13e5dd011c'
};
export function official(role){
 const qa=getRole(role);
 return {...qa,appId:qa.appId.replace(/\.qa$/,''),appName:qa.appName.replace(/ QA$/,''),firebaseId:'1:'+projectNumber+':android:'+registrations[role]};
}
export function releaseFirebase(raw,role){
 const cfg=JSON.parse(raw),app=official(role);
 const client=cfg.client.find(c=>c.client_info.android_client_info.package_name===getRole(role).appId);
 cfg.client=[{client_info:{android_client_info:{package_name:app.appId},mobilesdk_app_id:app.firebaseId},api_key:client.api_key,oauth_client:[]}];
 validateFirebase(cfg,app.appId);
 return JSON.stringify(cfg);
}
export function prepareCandidate(root,pilot=false){
 const dir=join(root,'dist/mobile/assets/js');
 const oauth=join(dir,'native-oauth.js');
 // Pilot uses the per-role redirect schemes already allowed by Supabase. Package IDs stay official.
 if(!pilot)writeFileSync(oauth,readFileSync(oauth,'utf8').replace(/(com\.pachaeats\.[a-z]+)\.qa/g,'$1'));
 const orders=join(dir,'pe-orders.js'),source=readFileSync(orders,'utf8');
 if(source.includes('pe_create_order_qa')||!source.includes('root.PECheckout.pay('))throw Error('Review checkout entry point');
 if(!pilot && process.env.PE_MOBILE_ROLE==='customer'){
  const live=readFileSync(join(dir,'pe-checkout.js'),'utf8');
  if(!live.includes("invoke('pe-yape-cart'")||/pe-checkout-qa|pe-yape-orders|ORDTST/.test(live))throw Error('Check the production cart');
  return;
 }
 if(pilot && process.env.PE_YAPE_RELEASE==='1' && process.env.PE_MOBILE_ROLE==='customer'){
  if(!readFileSync(join(dir,'pe-checkout.js'),'utf8').includes("invoke('pe-yape-orders'"))throw Error('Missing live checkout');
  return;
 }
 if(pilot){
  const js=readFileSync(join(dir,'pe-checkout.js'),'utf8');
  if(!js.includes("invoke('pe-checkout-qa'")||!js.includes('ORDTST')||!js.includes('data?.qa_only'))throw Error('Pilot requires test-only payments');
  const version=process.env.GITHUB_RUN_NUMBER;
  if(!/^[1-9][0-9]*$/.test(version))throw Error('Pilot build number required');
  if(process.env.PE_MOBILE_ROLE==='customer'){
   if(!readFileSync(join(root,'dist/mobile/clientes/registro.html'),'utf8').includes('wa-number')||!readFileSync(join(dir,'customer-whatsapp.js'),'utf8').includes('promptContact'))throw Error('Incomplete WhatsApp registration');
   const cart=join(root,'dist/mobile/checkout.html');
   writeFileSync(cart,readFileSync(cart,'utf8').replace('<main class="cart-main">','<main class="cart-main"><small style="display:block;text-align:center;color:#8e2118;padding:8px">Prueba · Sin cobro real</small>'));
  }
  return;
 }
 // Unsigned candidates cannot submit QA sales. Enable only with the production API.
 writeFileSync(join(dir,'pe-checkout.js'),"window.PECheckout={pay:async()=>{throw Error('Cobros todavía no habilitados')}};");
}
