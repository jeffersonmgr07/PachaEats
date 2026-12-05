/* Carrito de QA: solo IDs y cantidades; precios recalculados desde catálogo. No autoriza pedidos. */
(function(root){
  'use strict';
  const canonical=ids=>Array.isArray(ids)?[...new Set(ids.filter(x=>typeof x==='string'))].sort():[];
  const key=(id,ids)=>JSON.stringify([id,canonical(ids)]);
  function quote(product,ids){
    if(!product||product.available===false||!Array.isArray(ids)||ids.some(x=>typeof x!=='string')||new Set(ids).size!==ids.length)return null;
    const groups=product.optionGroups||[],choices=[];for(const g of groups){const selectedOptions=(g.options||[]).filter(o=>ids.includes(o.id));if(selectedOptions.length<g.min||selectedOptions.length>g.max)return null;choices.push(...selectedOptions.map(o=>({id:o.id,label:g.label+': '+o.label,priceCents:o.price_cents,available:true})));}const selected=canonical(ids).map(id=>choices.find(e=>e.id===id)||(product.extras||[]).find(e=>e.id===id&&e.available!==false));
    const base=product.priceCents??Math.round(product.price*100);
    if(!Number.isSafeInteger(base)||base<0||selected.some(e=>!e||!Number.isSafeInteger(e.priceCents)||e.priceCents<0))return null;
    return {unitCents:base+selected.reduce((sum,e)=>sum+e.priceCents,0),extras:selected};
  }
  function reconcile(cart,products){
    const out=[];let merchant=null;
    for(const l of Array.isArray(cart)?cart:[]){
      const p=products.find(x=>x.id===l?.id),ids=l?.extraIds??[];
      if(!p||!Number.isInteger(l.qty)||l.qty<1||l.qty>99||!quote(p,ids)||(merchant!==null&&merchant!==p.restaurantId))continue;
      merchant=p.restaurantId;
      const k=key(p.id,ids),existing=out.find(x=>x.key===k);
      if(existing)existing.qty=Math.min(99,existing.qty+l.qty);else out.push({id:p.id,qty:l.qty,extraIds:canonical(ids),key:k});
    }
    return out;
  }
  function add(cart,product,qty,ids,products,stores){
    if(!product||!Number.isInteger(qty)||qty<1||qty>99||!quote(product,ids)||!stores.find(r=>r.id===product.restaurantId)?.isOpen)return null;
    const lines=reconcile(cart,products);
    if(lines.some(l=>products.find(p=>p.id===l.id)?.restaurantId!==product.restaurantId))return null;
    const k=key(product.id,ids),existing=lines.find(l=>l.key===k);
    if(existing){if(existing.qty+qty>99)return null;existing.qty+=qty;}
    else lines.push({id:product.id,qty,extraIds:canonical(ids),key:k});
    return lines;
  }
  const api={canonical,key,quote,reconcile,add};
  if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.PEBasket=api;
})(typeof window==='undefined'?globalThis:window);
