import {reference} from './notification.mjs';

// A single lookup can release only an explicit empty list.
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
  const lookup=async orderId=>{
  const response=await send('https://api.micuentaweb.pe/api-payment/V4/Order/Get',{
   method:'POST',redirect:'error',signal:AbortSignal.timeout(7500),
   headers:{Authorization:'Basic '+btoa(shop+':'+password),'Content-Type':'application/json'},
   body:JSON.stringify({orderId})
  });
  return response.ok?response.json():null;
  };
  const data=await lookup(orderId);
  result=classify(data,shop,orderId);
  if(result==='PSP_010'&&data.status==='ERROR'){
   const message=String(data.answer.errorMessage||'').trim().toLowerCase();
   if(!/^transaction not found[.!]?$/.test(message)){
    result='unrecognized_not_found';
   }else{
    const control=await rpc('pe_card_control',{p_id:row.id,p_checked:row.checked});
    if(control){
     const ref=reference(control.id);
     const paid=await lookup(ref);
     const match=classify(paid,shop,ref)==='transactions'&&paid.answer.transactions.some(t=>
      t.status==='PAID'&&t.uuid===control.tx&&t.currency==='PEN'&&t.amount===control.cents);
     result=match?'empty':'control_mismatch';
    }
   }
  }
 }catch{ /* Never unlock on a timeout. */ }
 return rpc('pe_card_checked',{p_id:row.id,p_checked:row.checked,p_result:result});
}
