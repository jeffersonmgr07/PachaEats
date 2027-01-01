(() => {
  'use strict';
  if (window.PEStats || location.hostname !== 'pachaeats.com') return;
  const id='G-WZ4ZXD2WR5', key='pe_ga_consent_v1', pending='pe_ga_purchase';
  const safe=fn=>(...args)=>{try{return fn(...args)}catch{}};
  const read=safe(()=>localStorage.getItem(key));
  let enabled=false, restaurant, basket, viewed=false, observer;
  const seen=new Set();
  function tag(){window.dataLayer.push(arguments)}
  const event=safe((name,data={})=>{
    if(enabled && read()==='yes') tag('event',name,{...data,send_to:id});
  });
  const item=(p,quantity=1,price=p.price)=>({
    item_id:p.id,item_name:p.name,item_brand:window.PE?.data?.restaurants?.find(r=>r.id===p.restaurantId)?.name,
    item_category:p.category,price,quantity
  });
  function observe(){
    if(!enabled || !window.IntersectionObserver)return;
    observer?.disconnect();
    observer=new IntersectionObserver(entries=>{
      const items=[];
      for(const e of entries){
        if(!e.isIntersecting || e.intersectionRatio<.5)continue;
        const product=e.target.querySelector('[data-favorite]')?.dataset.favorite;
        const p=window.PE?.data?.products?.find(x=>x.id===product);
        if(!p||seen.has(product))continue;
        seen.add(product);items.push(item(p));observer.unobserve(e.target);
      }
      if(items.length)event('view_item_list',{item_list_name:restaurant?.name||'Inicio',items});
    },{threshold:.5});
    document.querySelectorAll('#products .pe-product').forEach(el=>observer.observe(el));
  }
  function menu(r){
    restaurant=r;
    if(r)event('view_restaurant',{restaurant_id:r.id,restaurant_name:r.name});
  }
  function cart(s){
    basket=s;
    if(enabled&&!viewed&&s?.count){viewed=true;commerce('view_cart',s)}
  }
  function commerce(name,s){
    event(name,{currency:'PEN',value:s.cents/100,items:s.lines.map(x=>item(x.product,x.line.qty,x.quote.unitCents/100))});
  }
  function start(){
    if(enabled||read()!=='yes')return;
    enabled=true;
    window['ga-disable-'+id]=false;
    window.dataLayer=window.dataLayer||[];
    const denied={ad_storage:'denied',ad_personalization:'denied',ad_user_data:'denied',analytics_storage:'denied'};
    tag('consent','default',denied);
    tag('consent','update',{analytics_storage:'granted'});
    const url=new URL(location.pathname,location.origin);
    for(const k of ['utm_source','utm_medium','utm_campaign']){
      const v=new URLSearchParams(location.search).get(k);
      if(v&&/^[a-z][a-z0-9_-]{0,49}$/i.test(v)&&!/\d{7}/.test(v))url.searchParams.set(k,v);
    }
    const ref=safe(()=>new URL(document.referrer).origin) || '';
    const page={page_location:url.href,page_referrer:ref,page_title:document.title};
    tag('set',page);
    tag('js',new Date());
    tag('config',id,{...page,send_page_view:false,allow_google_signals:false,allow_ad_personalization_signals:false});
    event('page_view',page);
    const script=document.createElement('script');
    script.async=true;script.referrerPolicy='origin';
    script.src='https://www.googletagmanager.com/gtag/js?id='+id;
    document.head.append(script);
    menu(restaurant);cart(basket);observe();
  }
  window.PEStats={
    menu:safe(menu),observe:safe(observe),cart:safe(cart),
    view:safe(p=>event('view_item',{currency:'PEN',value:p.price,items:[item(p)]})),
    add:safe((p,n,extras)=>{const q=window.PEBasket.quote(p,extras());event('add_to_cart',{currency:'PEN',value:q.unitCents*n/100,items:[item(p,n,q.unitCents/100)]})}),
    checkout:safe(s=>commerce('begin_checkout',s)),
    confirmed:safe(oid=>{if(enabled&&oid)sessionStorage.setItem(pending,oid)}),
    purchase:safe(rows=>{
      const oid=sessionStorage.getItem(pending);
      if(!enabled||!oid)return;
      const o=rows.find(r=>r.id===oid);
      if(!o||['cancelled','rejected'].includes(o.status))return;
      const items=o.items.map(i=>({item_name:i.name,item_brand:o.business_name,quantity:i.qty,price:i.line_cents/(100*i.qty)}));
      sessionStorage.removeItem(pending);
      event('purchase',{transaction_id:oid,currency:'PEN',value:(o.subtotal_cents??o.total_cents-o.delivery_cents)/100,shipping:o.delivery_cents/100,items});
    })
  };
  const ck='pe_clarity_v1';
  const choice=safe(()=>localStorage.getItem(ck));
  const catalog=['/preview/','/preview/index.html'].includes(location.pathname);
  let running=false;
  const startClarity=safe(()=>{
    if(!catalog||running||read()!=='yes'||choice()!=='yes')return;
    // Avoid authentication callbacks, cart edits and unknown URL parameters.
    const valid=u=>!u.username&&!u.password&&(!u.hash||/^#(restaurants-section|offers-section|store-detail|categories-title)$/.test(u.hash))&&
      [...u.searchParams].every(([k,v])=>['local','product','utm_source','utm_medium','utm_campaign','v'].includes(k)&&/^[a-z0-9_-]{1,64}$/i.test(v)&&!/^\d{9}$/.test(v));
    if(!valid(new URL(location.href)))return;
    if(document.referrer){
      const from=new URL(document.referrer);
      if(from.origin===location.origin&&(!valid(from)||!['/','/preview/','/preview/index.html','/preview/privacidad.html'].includes(from.pathname)))return;
      if(from.origin!==location.origin&&(from.search||from.hash||from.pathname!=='/'))return;
    }
    running=true;
    window.clarity=window.clarity||function(){(window.clarity.q=window.clarity.q||[]).push(arguments)};
    window.clarity('consentv2',{ad_Storage:'denied',analytics_Storage:'granted'});
    const script=document.createElement('script');
    script.async=true;script.referrerPolicy='origin';
    script.src='https://www.clarity.ms/tag/101yucwd55k';
    document.head.append(script);
  });
  const revoke=safe(()=>{
    if(running){
      window.clarity('consentv2',{ad_Storage:'denied',analytics_Storage:'denied'});
      window.clarity('stop');
    }
    for(const cookie of document.cookie.split(';')){
      const name=cookie.split('=')[0].trim();
      if(/^_cl(ck|sk)$/.test(name)||(read()!=='yes'&&/^_ga($|_)/.test(name)))
        for(const domain of ['','; Domain=pachaeats.com'])document.cookie=name+'=; Max-Age=0; Path=/'+domain;
    }
  });
  const manage=document.getElementById('pe-manage-analytics');
  const box=document.createElement('aside');
  box.setAttribute('aria-label','Preferencias de analítica');
  box.style.cssText='position:fixed;bottom:max(12px,env(safe-area-inset-bottom));left:12px;width:min(390px,calc(100% - 24px));max-height:75vh;overflow:auto;z-index:10000;background:white;color:#262626;padding:16px;box-sizing:border-box;border:1px solid #ddd;border-radius:16px;box-shadow:0 4px 24px #0002;font:15px/1.4 system-ui';
  const more=read()==='yes'&&!choice()&&!manage;
  box.innerHTML='<strong>'+(more?'¿Permites también Microsoft Clarity?':'¿Nos ayudas a mejorar Pacha Eats?')+'</strong><p style="margin:6px 0 10px">Google Analytics mide visitas y compras. Microsoft Clarity graba la navegación del catálogo con texto oculto y crea mapas de calor. Ambas usan cookies opcionales. Cambia tu elección en <a style="color:#a31a0b" href="privacidad.html">Privacidad</a>.</p>';
  const options=[['no','Rechazar ambas'],['ga','Solo Google Analytics'],['both','Aceptar ambas']];
  for(const [value,label] of options){
    const b=document.createElement('button');b.type='button';b.textContent=label;
    b.style.cssText='width:100%;margin-top:5px;padding:9px;background:white;border:1px solid #ba2516;border-radius:12px;color:#a31a0b;font:600 15px system-ui';
    b.onclick=()=>{
      box.remove();
      safe(()=>{localStorage.setItem(ck,value==='both'?'yes':'no');localStorage.setItem(key,value==='no'?'no':'yes')})();
      if(manage)manage.textContent='Cambiar preferencias · '+label;
      if(value!=='both')revoke();
      if(value==='no'){
        enabled=false;window['ga-disable-'+id]=true;
        observer?.disconnect();safe(()=>sessionStorage.removeItem(pending))();
      }else if(!manage){safe(start)();startClarity()}
    };
    box.append(b);
  }
  if(manage){manage.onclick=()=>document.body.append(box);return}
  if(!read()||(catalog&&more))document.body.append(box);
  function sync(){
    if(read()!=='yes'){enabled=false;window['ga-disable-'+id]=true;observer?.disconnect()}
    if(running&&(read()!=='yes'||choice()!=='yes'))revoke();
  }
  window.addEventListener('storage',sync);
  window.addEventListener('pageshow',sync);
  safe(start)();startClarity();
})();