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
 writeFileSync(oauth,readFileSync(oauth,'utf8').replace(/(com\.pachaeats\.[a-z]+)\.qa/g,'$1'));
 const orders=join(dir,'pe-orders.js'),source=readFileSync(orders,'utf8');
 if(source.includes('pe_create_order_qa')||!source.includes('root.PECheckout.pay('))throw Error('Review checkout entry point');
 if(pilot){
  const js=readFileSync(join(dir,'pe-checkout.js'),'utf8');
  if(!js.includes("invoke('pe-checkout-qa'")||!js.includes('ORDTST')||!js.includes('data?.qa_only'))throw Error('Pilot requires test-only payments');
  return;
 }
 // Unsigned candidates cannot submit QA sales. Enable only with the production API.
 writeFileSync(join(dir,'pe-checkout.js'),"window.PECheckout={pay:async()=>{throw Error('Cobros todavía no habilitados')}};");
}
