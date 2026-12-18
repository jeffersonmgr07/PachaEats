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
export function prepareCandidate(root){
 const dir=join(root,'dist/mobile/assets/js');
 const oauth=join(dir,'native-oauth.js');
 writeFileSync(oauth,readFileSync(oauth,'utf8').replace(/(com\.pachaeats\.[a-z]+)\.qa/g,'$1'));
 // Keep the direct, unpaid QA checkout out of unsigned production candidates.
 const orders=join(dir,'pe-orders.js'),source=readFileSync(orders,'utf8');
 const direct="rpc('pe_create_order_qa',{...payload,p_request:a.id})";
 if(!source.includes(direct))throw Error('Review checkout entry point');
 writeFileSync(orders,source.replace(direct,"Promise.reject(new Error('Pago aún no disponible'))"));
}
