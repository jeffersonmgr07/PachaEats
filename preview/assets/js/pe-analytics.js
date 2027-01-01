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
    if(r)event('view_restaurant',{restaurant_id:r.id,restaurant_name:r.name,store_status:r.isOpen?'open':'closed'});
  }
  function cart(s){
    basket=s;
    if(enabled&&!viewed&&s?.count){viewed=true;commerce('view_cart',s)}
  }
  function commerce(name,s,params={}){
    event(name,{...params,currency:'PEN',value:s.cents/100,items:s.lines.map(x=>item(x.product,x.line.qty,x.quote.unitCents/100))});
  }
  const active=()=>enabled&&read()==='yes';
  const cache='pe_ga_context_v2', actions='pe_ga_actions_v1';
  const remember=safe(data=>{if(active())sessionStorage.setItem(cache,JSON.stringify({...data,time:Date.now()}))});
  const recall=safe(()=>{
    const data=JSON.parse(sessionStorage.getItem(cache));
    return data&&Date.now()-data.time<3600000?data:null;
  });
  const ledger='pe_ga_sent_orders_v1';
  const clean=safe(()=>{
    [pending,cache,actions,'pe_ga_google_visit',ledger].forEach(k=>sessionStorage.removeItem(k));
    localStorage.removeItem(ledger);
  });
  const flush=safe(()=>{
    if(!active())return;
    const rows=JSON.parse(sessionStorage.getItem(actions)||'[]');
    sessionStorage.removeItem(actions);
    for(const [name,method,time] of rows){
      if(Date.now()-time>3600000)continue;
      if(['sign_up','login','registration_requested'].includes(name)&&['google','email'].includes(method))event(name,{method});
      if(['save_restaurant','remove_restaurant','remove_from_wishlist'].includes(name)&&typeof method==='string'&&/^[a-z0-9_-]{1,64}$/i.test(method)){
        if(name==='remove_from_wishlist')event(name,{items:[{item_id:method}]});
        else event(name,{restaurant_id:method});
      }
      if(name==='promo_entry')event(name,{promotion_id:'sorteo'});
    }
  });
  let timer,lastSearch,hero,heroVisible=false,lastZone,started=false,failed=false;
  const promotions=new Set();
  function promotion(click=false){
    if(!active()||!hero||(!click&&(!heroVisible||document.hidden||promotions.has(hero))))return;
    promotions.add(hero);
    event(click?'select_promotion':'view_promotion',{promotion_id:hero,promotion_name:hero,creative_slot:'home_hero'});
  }
  function heroSetup(){
    const el=document.getElementById('home-slide');
    if(!el||!window.IntersectionObserver)return;
    new IntersectionObserver(entries=>{
      heroVisible=entries.at(-1).intersectionRatio>=0.5;promotion();
    },{threshold:.5}).observe(el);
    document.addEventListener('visibilitychange',()=>promotion());
    el.addEventListener('click',()=>promotion(true));
  }
  function search(term,count){
    clearTimeout(timer);
    if(!active()||term.trim().length<2){lastSearch=null;return}
    // Never send free text. Group even unsuccessful searches by known food types.
    const normalized=term.toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g,'');
    const food=normalized.match(/\b(pizzas?|hamburguesas?|alitas|pollo|papas|chifa|chaufa|salchipapa|broaster|jugos?|sandwich|ceviche|anticuchos|sushi|makis|tacos|cafe|helados?|postres?|bebidas?|pastas?|pescado|menu|desayuno|pan|gaseosas?|pollo a la brasa)\b/)?.[0]||'otros';
    timer=setTimeout(()=>{
      if(lastSearch===term)return;
      lastSearch=term;
      event('search',{search_term:food,result_count:count,search_scope:restaurant?'menu':'inicio'});
      if(!count)event('search_no_results',{search_term:food});
    },800);
  }
  function area(district,pickup,status){
    const service_area=window.PEAddresses?.districts?.includes(district)?district:'otros';
    const fulfillment_type=pickup?'pickup':'delivery';
    const coverage=status==='estimated'?'available':'unavailable';
    const signature=[service_area,fulfillment_type,coverage].join('|');
    if(!active()||lastZone===signature)return;
    lastZone=signature;event('service_area_check',{service_area,fulfillment_type,coverage});
  }
  function changes(before,after){
    if(!active())return;
    const summary=lines=>window.PEBasket.summary(lines,window.PE.data.products);
    const a=summary(before),b=summary(after);
    for(const [old,now,name] of [[a,b,'add_to_cart'],[b,a,'remove_from_cart']]){
      for(const x of now.lines){
        const qty=x.line.qty-(old.lines.find(y=>y.line.key===x.line.key)?.line.qty||0);
        const price=x.quote.unitCents/100;
        if(qty>0)event(name,{currency:'PEN',value:price*qty,items:[item(x.product,qty,price)]});
      }
    }
  }
  function checkout(s,q){
    if(!active())return;
    failed=false;basket=s;
    if(!started){started=true;commerce('begin_checkout',s)}
    event('checkout_attempt',{fulfillment_type:q.pickup?'pickup':'delivery'});
    const shipping_tier=q.pickup?'pickup':'delivery';
    commerce('add_shipping_info',s,{shipping_tier});
    remember({shipping_tier,products:s.lines.map(x=>[x.product.name,x.product.id,x.product.category])});
  }
  function payment(payment_type){
    if(!active()||!basket||!['card','yape'].includes(payment_type))return;
    remember({...recall(),payment_type});
    commerce('add_payment_info',basket,{payment_type});
  }
  function issue(reason){
    if(!active()||failed)return;
    failed=true;
    event(reason==='cancelled'?'payment_cancelled':reason==='pending'?'payment_pending':'payment_error',
      {reason,payment_type:recall()?.payment_type||'unknown'});
  }
  // Serialize confirmations from tabs on this origin. GA4 also receives a stable transaction_id.
  function purchase(rows){
    if(!active()||!sessionStorage.getItem(pending))return;
    const send=safe(()=>sendPurchase(rows));
    if(window.navigator?.locks?.request)return window.navigator.locks.request(ledger,send).catch(send);
    send();
  }
  function recentOrders(storage){
    const data=safe(()=>JSON.parse(storage.getItem(ledger)))();
    return Array.isArray(data)?data.filter(x=>Array.isArray(x)&&x[1]>Date.now()-30*86400000):[];
  }
  function sendPurchase(rows){
    if(!active())return;
    const oid=sessionStorage.getItem(pending);
    if(!oid||!oid.trim())return;
    const sent=recentOrders(localStorage),tab=recentOrders(sessionStorage);
    if([...sent,...tab].some(([id])=>id===oid)){sessionStorage.removeItem(pending);return}
    const o=rows.find(r=>r.id===oid);
    if(!o)return;
    if(['cancelled','rejected'].includes(o.status)){sessionStorage.removeItem(pending);return}
    if(!['pending_restaurant','accepted','preparing','ready','rider_assigned','picked_up','on_the_way','delivered'].includes(o.status))return;
    if(!Array.isArray(o.items)||!o.items.length)return;
    const cents=n=>Number.isSafeInteger(n)&&n>=0;
    if(o.items.some(i=>!Number.isSafeInteger(i.qty)||i.qty<1||!cents(i.line_cents)||
      (i.unit_cents!=null&&i.unit_cents*i.qty!==i.line_cents)))return;
    const subtotal=o.items.reduce((sum,i)=>sum+i.line_cents,0);
    const shipping=o.delivery_cents??0;
    if(!cents(shipping)||!cents(subtotal)||subtotal===0||
       (o.subtotal_cents??subtotal)!==subtotal||(o.total_cents??subtotal+shipping)!==subtotal+shipping)return;
    const ctx=recall()||{};
    const items=o.items.map(i=>{
      const matches=ctx.products?.filter(([name])=>name===i.name)||[];
      const match=matches.length&&matches.every(m=>m[1]===matches[0][1])?matches[0]:[];
      return {item_id:i.product_id||i.id||match[1],item_category:i.category||match[2],item_name:i.name,item_brand:o.business_name,quantity:i.qty,price:i.line_cents/(100*i.qty)};
    });
    const value=subtotal/100;
    if(!Number.isFinite(value)||items.some(x=>!Number.isFinite(x.price)||!(x.quantity>0)))return;
    const entry=[oid,Date.now()];
    safe(()=>localStorage.setItem(ledger,JSON.stringify([...sent.slice(-99),entry])))();
    safe(()=>sessionStorage.setItem(ledger,JSON.stringify([...tab.slice(-99),entry])))();
    sessionStorage.removeItem(pending);sessionStorage.removeItem(cache);
    event('purchase',{transaction_id:oid,currency:'PEN',value,shipping:(o.delivery_cents||0)/100,items,
      payment_type:ctx.payment_type||'unknown',shipping_tier:['delivery','pickup'].includes(o.address?.service)?o.address.service:ctx.shipping_tier||'unknown'});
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
    // The GA4 destination in GTM sends the initial page_view.
    tag('set',{...page,allow_google_signals:false,allow_ad_personalization_signals:false});
    tag('js',new Date());
    const script=document.createElement('script');
    script.async=true;script.referrerPolicy='origin';
    script.src='https://www.googletagmanager.com/gtm.js?id=GTM-NW924TZH';
    document.head.append(script);
    flush();safe(heroSetup)();
    safe(()=>document.addEventListener('click',e=>{
      const link=e.target.closest?.('a[href]');
      if(!link)return;
      const dest=new URL(link.href,location.href);
      if(dest.protocol==='mailto:'||dest.hostname==='wa.me')event('contact_click',{method:dest.protocol==='mailto:'?'email':'whatsapp'});
      if(dest.hostname==='github.com'&&dest.pathname.endsWith('.apk'))event('app_download_click',{platform:'android'});
    }))();
    const section={'#offers-section':'productos','#restaurants-section':'restaurantes','#categories-title':'categorias'}[location.hash];
    if(section)event('view_section',{section});
    menu(restaurant);cart(basket);observe();
  }
  window.PEStats={
    menu:safe(menu),observe:safe(observe),cart:safe(cart),
    view:safe(p=>event('view_item',{currency:'PEN',value:p.price,items:[item(p)]})),
    add:safe((p,n,extras)=>{const q=window.PEBasket.quote(p,extras());event('add_to_cart',{currency:'PEN',value:q.unitCents*n/100,items:[item(p,n,q.unitCents/100)]})}),
    checkout:safe(checkout),
    confirmed:safe((oid,method)=>{
      if(!active()||typeof oid!=='string'||!oid.trim())return;
      sessionStorage.setItem(pending,oid);
      if(['card','yape'].includes(method))remember({...recall(),payment_type:method});
    }),
    purchase:safe(purchase),search:safe(search),changes:safe(changes),area:safe(area),
    attempt:safe(payment_type=>{failed=false;event('payment_attempt',{payment_type})}),
    validation:safe(()=>event('payment_error',{payment_type:'yape',reason:'validation_failed'})),
    payment:safe(payment),issue:safe(issue),slide:safe(id=>{hero=id;promotion()}),
    filter:safe(category=>event('select_content',{content_type:'category',content_id:category||'all'})),
    select:safe(p=>event('select_item',{item_list_name:restaurant?.name||'Inicio',items:[item(p)]})),
    favorite:safe((p,save)=>event(save?'add_to_wishlist':'remove_from_wishlist',{currency:'PEN',value:p.price,items:[item(p)]})),
    block:safe(reason=>event('checkout_blocked',{reason})),
    store:safe(r=>event('select_restaurant',{restaurant_id:r.id,restaurant_name:r.name,store_status:r.isOpen?'open':'closed'}))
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
  box.innerHTML='<strong>'+(more?'¿Permites también Microsoft Clarity?':'¿Nos ayudas a mejorar Pacha Eats?')+'</strong><p style="margin:6px 0 10px">Google Analytics mide visitas, categorías de búsqueda, favoritos, promociones, registros, distritos de servicio y compras. Microsoft Clarity graba la navegación del catálogo con texto oculto y crea mapas de calor. Ambas usan cookies opcionales. Cambia tu elección en <a style="color:#a31a0b" href="privacidad.html">Privacidad</a>.</p>';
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
        observer?.disconnect();clean();
      }else if(!manage){safe(start)();startClarity()}
    };
    box.append(b);
  }
  if(read()==='no')clean();
  if(manage){manage.onclick=()=>document.body.append(box);return}
  if(!read()||(catalog&&more))document.body.append(box);
  function sync(){
    if(read()!=='yes'){clean();enabled=false;window['ga-disable-'+id]=true;observer?.disconnect()}
    if(running&&(read()!=='yes'||choice()!=='yes'))revoke();
  }
  window.addEventListener('storage',sync);
  window.addEventListener('pageshow',()=>{sync();flush()});
  safe(start)();startClarity();
})();