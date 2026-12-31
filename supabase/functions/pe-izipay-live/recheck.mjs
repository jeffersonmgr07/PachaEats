import {reference} from './notification.mjs';

// A successful response with an explicit empty list is the only release path.
export function classify(data, shop, orderId) {
 const a=data?.answer;
 if(data?.status!=='SUCCESS')return /^\w{2,8}_\d+$/.test(a?.errorCode)?a.errorCode:'invalid';
 if(String(a?.shopId)!==shop||a.orderId!==orderId||!Array.isArray(a.transactions))return 'mismatch';
 return a.transactions.length?'transactions':'empty';
}
export async function recheck({rpc,shop,password,query,send=fetch}){
 const row=await rpc('pe_card_recheck',query);
 if(!row||row.shop!==shop)return false;
 const orderId=reference(row.id);
 let result='unavailable';
 try{
  const response=await send('https://api.micuentaweb.pe/api-payment/V4/Order/Get',{
   method:'POST',redirect:'error',signal:AbortSignal.timeout(7500),
   headers:{Authorization:'Basic '+btoa(shop+':'+password),'Content-Type':'application/json'},
   body:JSON.stringify({orderId})
  });
  if(response.ok)result=classify(await response.json(),shop,orderId);
 }catch{ /* Never unlock on a timeout. */ }
 return rpc('pe_card_checked',{p_id:row.id,p_checked:row.checked,p_result:result});
}
