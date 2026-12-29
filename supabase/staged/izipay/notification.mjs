// Solo servidor. El secreto de IPN REST procede del entorno del servidor.
// La referencia compacta se genera al crear la solicitud de tarjeta.
const enc=new TextEncoder();
export function reference(id){
 if(!/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/.test(id))throw Error('Referencia inválida');
 return 'pec-'+id.replaceAll('-','');
}
export async function receive(raw,{password,lookup,record,review}){
 if(typeof raw!=='string'||raw.length>200000||!password||password.startsWith('testpassword_'))return 'invalid';
 const form=new URLSearchParams(raw);
 for(const key of ['kr-answer','kr-hash','kr-hash-key','kr-hash-algorithm']){
  if(form.getAll(key).length!==1)return 'invalid';
 }
 const answer=form.get('kr-answer'),hash=form.get('kr-hash');
 if(form.get('kr-hash-key')!=='password'||form.get('kr-hash-algorithm')!=='sha256_hmac'||!/^[a-f0-9]{64}$/i.test(hash))return 'invalid';
 const key=await crypto.subtle.importKey('raw',enc.encode(password),{name:'HMAC',hash:'SHA-256'},false,['verify']);
 if(!await crypto.subtle.verify('HMAC',key,Uint8Array.from(hash.match(/../g),x=>parseInt(x,16)),enc.encode(answer)))return 'invalid';
 let p;
 try{p=JSON.parse(answer)}catch{return 'invalid'}
 const d=p?.orderDetails;
 if(d?.mode!=='PRODUCTION'||!/^pec-[a-f0-9]{32}$/.test(d.orderId))return 'invalid';
 const r=await lookup(d.orderId);
 if(!r||reference(r.id)!==d.orderId)return 'unmatched';
 const t=Array.isArray(p.transactions)&&p.transactions.length===1?p.transactions[0]:null;
 if(p.orderCycle!=='CLOSED'||p.orderStatus!=='PAID'||t?.status!=='PAID'||t.paymentMethodType!=='CARD'||
    String(p.shopId)!==r.shop||String(t.shopId)!==r.shop||t.currency!=='PEN'||d.orderCurrency!=='PEN'||
    !Number.isSafeInteger(r.cents)||t.amount!==r.cents||d.orderTotalAmount!==r.cents||d.orderEffectiveAmount!==r.cents||
    typeof t.uuid!=='string'||!/^[a-f0-9]{32}$/i.test(t.uuid)){
  await review(r.id,'check_provider');return 'review';
 }
 return record(r.id,r.shop,r.cents,t.currency,t.paymentMethodType,d.mode,t.uuid.toLowerCase());
}
