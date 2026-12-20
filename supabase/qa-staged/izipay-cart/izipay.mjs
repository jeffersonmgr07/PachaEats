export const AMOUNT = 2500;
export const CURRENCY = 'PEN';
export const ORDER_RE = /^pe-izi-qa-[a-f0-9]{32}$/;
export const CART_RE = /^pe-izi-cart-[a-f0-9]{32}$/;
export const TRANSACTION_RE = /^[a-f0-9]{32}$/i;
export const UUID_RE = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
export function config(get) {
  const shop = get('PE_IZI_QA_SHOP_ID') || '';
  const password = get('PE_IZI_QA_API_PASSWORD') || '';
  const publicKey = get('PE_IZI_QA_PUBLIC_KEY') || '';
  const tester = get('PE_MP_QA_CUSTOMER_ID') || '';
  if (get('PE_IZI_QA_ENABLED') !== '1' || !/^\d{8}$/.test(shop) ||
      !/^testpassword_[a-zA-Z0-9_-]{16,}$/.test(password) ||
      !publicKey.startsWith(shop + ':testpublickey_') ||
      !UUID_RE.test(tester)) return null;
  return {shop,password,publicKey,tester};
}
export async function signature(raw, secret) {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey('raw',enc.encode(secret),{name:'HMAC',hash:'SHA-256'},false,['sign']);
  return Array.from(new Uint8Array(await crypto.subtle.sign('HMAC',key,enc.encode(raw))), b=>b.toString(16).padStart(2,'0')).join('');
}
function equalHex(a,b) {
  if (!/^[a-f0-9]{64}$/i.test(a||'') || !/^[a-f0-9]{64}$/i.test(b||'')) return false;
  let diff=0; a=a.toLowerCase(); b=b.toLowerCase();
  for(let i=0;i<64;i++) diff |= a.charCodeAt(i)^b.charCodeAt(i);
  return diff===0;
}
export async function parseNotification(rawBody, secret) {
  const form = new URLSearchParams(rawBody);
  for(const name of ['kr-answer','kr-hash','kr-hash-key','kr-hash-algorithm']) if(form.getAll(name).length!==1) return null;
  const answer=form.get('kr-answer'), hash=form.get('kr-hash');
  if(!answer || form.get('kr-hash-key')!=='password' || form.get('kr-hash-algorithm')!=='sha256_hmac') return null;
  if(!equalHex(await signature(answer,secret),hash)) return null;
  try { return JSON.parse(answer); } catch { return null; }
}
export function paidTransaction(payment, shop, expectedAmount=AMOUNT, orderPattern=ORDER_RE) {
  if (!Number.isSafeInteger(expectedAmount) || expectedAmount<1) return null;
  const d=payment?.orderDetails;
  if(String(payment?.shopId)!==shop || !d || d.mode!=='TEST' || !orderPattern.test(d.orderId) ||
      d.orderCurrency!==CURRENCY || d.orderTotalAmount!==expectedAmount || d.orderEffectiveAmount!==expectedAmount ||
      payment.orderCycle!=='CLOSED' || payment.orderStatus!=='PAID' ||
      !Array.isArray(payment.transactions) || payment.transactions.length!==1) return null;
  const t=payment.transactions[0];
  if(String(t.shopId)!==shop || t.amount!==expectedAmount || t.currency!==CURRENCY || t.status!=='PAID' || !TRANSACTION_RE.test(t.uuid)) return null;
  return {orderId:d.orderId,transactionId:t.uuid.toLowerCase(),method:String(t.paymentMethodType || '').slice(0,40)};
}
