import {readFileSync} from 'node:fs';
export const projectId='pachaeats-bf627',projectNumber='1011141839125';
export function validateFirebase(config,appId){
  if(config?.project_info?.project_id!==projectId||String(config?.project_info?.project_number)!==projectNumber)throw Error('Wrong Firebase QA project');
  const matching=(config.client||[]).filter(c=>c?.client_info?.android_client_info?.package_name===appId);
  if(matching.length!==1||!matching[0].client_info.mobilesdk_app_id?.startsWith('1:'+projectNumber+':android:')||!matching[0].api_key?.some(k=>typeof k.current_key==='string'&&k.current_key.length>0))throw Error('Missing or ambiguous Firebase Android client for '+appId);
  return matching[0].client_info.mobilesdk_app_id;
}
export function readFirebase(path,appId){const raw=readFileSync(path,'utf8');validateFirebase(JSON.parse(raw),appId);return raw;}
