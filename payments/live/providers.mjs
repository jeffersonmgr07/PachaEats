// Server only. Accept reservations from the trusted price calculation, never a client total.
export function gateway(method) {
  if (method === 'card') return 'izipay';
  if (method === 'yape') return 'mercadopago';
  throw Error('Invalid payment method');
}
export function validateCart(row, grant, now = Date.now()) {
  const {lines, cents, shipping} = row;
  if (!Array.isArray(lines) || !lines.length || !Number.isSafeInteger(cents) ||
      !Number.isSafeInteger(shipping) || shipping < 0 || cents > 1000000 ||
      lines.some(l => !Number.isSafeInteger(l.line_cents) || l.line_cents <= 0) ||
      lines.reduce((n,l)=>n+l.line_cents,0)+shipping !== cents) return false;
  if (cents-shipping >= 2000) return true;
  const [l] = lines;
  return !!grant?.customer && !!grant.business && !!l.id && grant.customer === row.customer &&
    grant.business === row.business && grant.expires > now && grant.productIds.includes(l.id) &&
    row.service === 'pickup' && shipping === 0 && cents === 300 &&
    lines.length === 1 && l.qty === 1 && l.unit_cents === 300 && l.options?.length === 0;
}
export function settings(get, method = "yape") {
  gateway(method);
  const required = name => {
    const v = get('PE_'+name);
    if (!v || /^(TEST-|testpassword_)|:testpublickey_/i.test(v)) throw Error('Missing production credential '+name);
    return v;
  };
  const config = {
    seller:required('MP_PROD_COLLECTOR_ID'),
    access:required('MP_PROD_ACCESS_TOKEN'), publicKey:required('MP_PROD_PUBLIC_KEY'),
    webhook:required('MP_PROD_WEBHOOK_SECRET')
  };
  if (method==='card') {
    config.shop=required('IZI_PROD_SHOP_ID');
    config.password=required('IZI_PROD_API_PASSWORD');
    config.cardKey=required('IZI_PROD_PUBLIC_KEY');
    if (!/^\d{8}$/.test(config.shop) || !config.cardKey.startsWith(config.shop+':publickey_') ||
      !/^password_/.test(config.password) || get('PE_IZI_LIVE_ENABLED')!=='1') throw Error('Cards disabled');
  }
  if (!/^\d+$/.test(config.seller) ||
      !config.access.startsWith('APP_USR-') || !config.publicKey.startsWith('APP_USR-') ||
      get('PE_LIVE_PAYMENTS_ENABLED') !== '1') throw Error('Production disabled');
  return config;
}
export function createPayment(row, config, data) {
  const {id,cents,email,method} = row;
  if (!/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(id) ||
      !email || !Number.isSafeInteger(cents) || cents<300 || row.state!=='claimed')
    throw Error('Invalid reservation');
  const headers={'Content-Type':'application/json'};
  if (gateway(method)==='izipay') {
    headers.Authorization='Basic '+btoa(config.shop+':'+config.password);
    return {url:'https://api.micuentaweb.pe/api-payment/V4/Charge/CreatePayment',headers,
      body:{orderId:id.replaceAll('-',''),amount:cents,currency:'PEN',customer:{email},paymentMethods:['CARDS']}};
  }
  if (!/^9\d{8}$/.test(data.phone) || typeof data.token!=='string' || !data.token.trim()) throw Error('Missing Yape token');
  headers.Authorization='Bearer '+config.access;
  headers['X-Idempotency-Key']=id;
  const amount=(cents/100).toFixed(2);
  return {url:'https://api.mercadopago.com/v1/orders',headers,body:{
    type:'online',processing_mode:'automatic',external_reference:id,total_amount:amount,
    payer:{email,phone:{area_code:'51',number:data.phone}},
    transactions:{payments:[{amount,payment_method:{id:'yape',type:'debit_card',token:data.token}}]}
  }};
}
// Only call with a server-fetched order or authenticated notification.
export function paidReference(row, config, result) {
  if (!result || !row.id || !Number.isSafeInteger(row.cents) || row.cents<300) return null;
  if (gateway(row.method)==='izipay') {
    const d=result.orderDetails, t=result.transactions?.[0];
    if (String(result.shopId)!==config.shop || d?.mode!=='PRODUCTION' ||
        d.orderId!==row.id.replaceAll('-','') || d.orderCurrency!=='PEN' ||
        d.orderTotalAmount!==row.cents || d.orderEffectiveAmount!==row.cents ||
        result.orderCycle!=='CLOSED' || result.orderStatus!=='PAID' ||
        result.transactions?.length!==1 || String(t?.shopId)!==config.shop ||
        t.amount!==row.cents || t.currency!=='PEN' || t.status!=='PAID' ||
        t.paymentMethodType!=='CARD' || !/^[a-f0-9]{32}$/i.test(t.uuid)) return null;
    return 'izipay:'+t.uuid.toLowerCase();
  }
  const p=result.transactions?.payments, t=p?.[0], value=(row.cents/100).toFixed(2);
  if (!row.providerId || result.id!==row.providerId || result.live_mode!==true ||
      String(result.user_id)!==config.seller || result.external_reference!==row.id ||
      result.currency!=='PEN' || result.total_amount!==value || result.total_paid_amount!==value ||
      result.status!=='processed' || result.status_detail!=='accredited' ||
      p?.length!==1 || t?.payment_method?.id!=='yape' || t.amount!==value ||
      t.paid_amount!==value || t.status!=='processed' || t.status_detail!=='accredited' ||
      !/^PAY[A-Za-z0-9]+$/.test(t.id)) return null;
  return 'mercadopago:'+t.id;
}

// claim must call pe_live_claim using only server-validated values.
// An ambiguous provider failure leaves the claim locked for reconciliation.
export async function startOnce(row, grant, config, data, claim, send) {
  gateway(row.method);
  if (!validateCart(row,grant)) throw Error('Requote required');
  if (row.method==='yape' && (!/^9\d{8}$/.test(data?.phone) || typeof data?.token!=='string' || !data.token.trim()))
    throw Error('Missing Yape token');
  const reservation=await claim(row);
  if (reservation?.start!==true || reservation.state!=='claimed' || reservation.method!==row.method)
    return {start:false,reservation};
  const payload=createPayment({...row,id:reservation.id,state:'claimed'},config,data);
  return send(payload,reservation.id);
}

