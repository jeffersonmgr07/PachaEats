/* Home cliente: catálogo demo explícito, navegación y dirección local. */
(function () {
  'use strict';
  const normalize = value => String(value || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const matches = (value, term) => normalize(value).includes(normalize(term));
  const homeCategories=Object.freeze([
    ['Alitas','Alitas.png'], ['Chifas','chifas.webp'], ['Pizzas','pizzas.webp'],
    ['Hamburguesas','Hamburguesas.png'], ['Jugos','jugos.webp'], ['Combos','Familiares.png'],
    ['Mercado','mercado.webp'], ['Farmacia','farmacia.webp'], ['Bodegas','bodegas.webp']
  ].map(([name,file])=>({name,image:'assets/img/categorias/'+file})));
  const categoryAliases={
    Alitas:/\balitas?\b/,
    Chifas:/\b(chifas?|chaufas?|wok|aeropuerto|wantan|wanton|chijaukay|tipakay|tallarin saltado|comida china)\b/,
    Pizzas:/\b(pizzas?|pizzerias?)\b/,
    Hamburguesas:/\b(hamburguesas?|hamburgueserias?|burgers?)\b/,
    Jugos:/\b(jugos?|batidos?|smoothies?|juguerias?)\b/,
    Combos:/\b(combos?|banquetes?|familiar(es)?|duos?)\b/,
    Mercado:/\b(mercados?|abarrotes?|supermercados?|markets?)\b/,
    Farmacia:/\b(farmacias?|boticas?)\b/,
    Bodegas:/\b(bodegas?|minimarkets?)\b/
  };
  function categoryMatch(value,filter){
    const label=normalize(value).replace(/\bmini[ -]+market/g,'minimarket');
    return Object.hasOwn(categoryAliases,filter)?categoryAliases[filter].test(label):matches(label,filter);
  }
  function selectCatalog(restaurants, products, term, filter, menuOnly=false) {
    const byId = new Map(restaurants.map(r => [r.id, r]));
    const active = products.filter(p => byId.has(p.restaurantId) && p.available !== false);
    const stocked = new Set(active.map(p=>p.restaurantId));
    const chosen = active.filter(p => {
      const r=byId.get(p.restaurantId);
      if(!matches([p.name,p.category,p.description,r.name,r.category].join(' '),term))return false;
      if(!filter)return true;
      if(menuOnly)return normalize(p.category)===normalize(filter);
      if(filter==='prime')return p.primeDeal;
      if(categoryMatch([r.category,...(r.tags||[]),p.category].join(' '),filter))return true;
      if(['Mercado','Farmacia','Bodegas'].includes(filter))return false;
      return categoryMatch([p.name,p.description].join(' '),filter);
    });
    const related = new Set(chosen.map(p=>p.restaurantId));
    const stores = restaurants.filter(r => related.has(r.id) || stocked.has(r.id) && (!filter && matches([r.name,r.category,r.address,...(r.tags||[])].join(' '),term)));
    return {stores,products:chosen};
  }
  function resolveMenu(restaurants,products,key){
    const store=restaurants.find(r=>r.id===key||r.slug===key)||null;
    const menu=store?products.filter(p=>p.restaurantId===store.id&&p.available!==false):[];
    const positions=new Map(menu.map(p=>[p.category,p.categoryOrder||0]));
    return {store:menu.length?store:null,menu,categories:[...new Set(menu.map(p=>p.category).filter(Boolean))].sort((a,b)=>positions.get(a)-positions.get(b)||a.localeCompare(b,'es',{sensitivity:'base'}))};
  }
  // Match the visible basket even if a previous offer remains in storage.
  function otherStore(summary,restaurantId){
    return summary.count>0 && summary.restaurantId!==restaurantId;
  }
  if (typeof module !== 'undefined' && module.exports) { module.exports = { normalize, selectCatalog, resolveMenu, homeCategories, otherStore }; return; }
  const $ = id => document.getElementById(id);
  const storageKey = 'pe_customer_address_v1';
  const live=window.PEBackend?.live===true;
  const params=new URLSearchParams(location.search);
  const selectedStore=params.get('local');
  const isMenu=live&&!!selectedStore;

  if(isMenu){$('home-hero').hidden=true;$('home-categories').hidden=true;$('restaurants-section').hidden=true;$('home-search').placeholder='Buscar en el menú';$('menu-more').hidden=true;}
  const state = {term:'',filter:'',slide:0,coordinates:null};
  const slides = [
    ['cashback','Recibe 1% de cashback. Ver mis recompensas','clientes/perfil.html?section=cashback'],
    ['sorteo','Gana un combo de hamburguesas y alitas. Registrarme','clientes/perfil.html?section=promos'],
    ['restaurantes','Únete a la familia Pacha Eats. Afiliar mi restaurante','restaurantes/portal.html?registro=1']
  ];
  function node(tag,cls,content) {
    const el = document.createElement(tag);
    if(cls) el.className=cls;
    if(content !== undefined) el.textContent=content;
    return el;
  }
  function image(src,cls,alt='') {
    const el=node('img',cls); el.addEventListener('error',()=>{el.src='assets/img/logos/Logo1.png';el.classList.add('pe-image-fallback');},{once:true}); el.src=src; el.alt=alt; el.loading='lazy'; el.decoding='async'; return el;
  }
  if(!isMenu){
    const link=$('home-slide'),dots=$('slide-controls'),toggle=$('pause-slides');
    const motion=window.matchMedia('(prefers-reduced-motion: reduce)');
    let moving=false;
    let timer,paused=window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const schedule=()=>{
      clearTimeout(timer);
      if(!moving&&!paused&&!document.hidden&&document.activeElement!==link)
        timer=setTimeout(()=>showSlide((state.slide+1)%slides.length),3000);
      toggle.textContent=paused?'▶':'Ⅱ';
      toggle.setAttribute('aria-label',paused?'Reanudar promociones':'Pausar promociones');
    };
    function showSlide(i){
      if(moving)return;
      const previous=link.children[state.slide],next=link.children[i];
      state.slide=i;
      link.href=slides[i][2];window.PEStats?.slide?.(slides[i][0]);
      [...dots.children].forEach((b,j)=>b.setAttribute('aria-pressed',String(i===j)));
      next.hidden=false;
      if(previous===next)return;
      if(motion.matches||!next.animate){previous.hidden=true;schedule();return}
      moving=true;
      clearTimeout(timer);
      previous.setAttribute('aria-hidden','true');
      previous.style.cssText='position:absolute;inset:0;pointer-events:none';
      const timing={duration:520,easing:'cubic-bezier(.42,0,.22,1)',fill:'both'};
      const outgoing=previous.animate([{transform:'translateX(0)'},{transform:'translateX(-100%)'}],timing);
      const incoming=next.animate([{transform:'translateX(100%)'},{transform:'translateX(0)'}],timing);
      Promise.allSettled([outgoing.finished,incoming.finished]).then(()=>{
        previous.hidden=true;
        previous.removeAttribute('aria-hidden');
        previous.style.cssText='';
        outgoing.cancel();incoming.cancel();
        moving=false;schedule();
      });
    }
    slides.forEach(([key,title],i)=>{
      if(i){
        const picture=node('picture'), source=node('source'), img=node('img');
        source.media='(max-width: 720px)';source.srcset='assets/img/banners/'+key+'-movil.webp';
        img.alt=title;picture.hidden=true;picture.append(source,img);link.append(picture);
        img.src='assets/img/banners/'+key+'-pc.webp';
      }
      const b=node('button');b.type='button';b.setAttribute('aria-label',title);
      b.onclick=()=>{showSlide(i);schedule()};dots.append(b);
    });
    toggle.onclick=()=>{paused=!paused;schedule()};
    link.addEventListener('focus',schedule);link.addEventListener('blur',schedule);
    document.addEventListener('visibilitychange',schedule);
    showSlide(0);schedule();
  }
  let noticeTimer;
  function notice(message) {
    $('home-message').textContent=message;
    clearTimeout(noticeTimer); noticeTimer=setTimeout(()=>$('home-message').textContent='',4500);
  }
  function openAddress(){location.href='clientes/direcciones.html';}
  $('address-open').addEventListener('click',openAddress);
  if(live&&window.PEAddresses)PEAddresses.selected().then(a=>{$('address-label').textContent=a?.label||'Elige tu dirección';}).catch(()=>{});
  function filterButton(name,value,category) {
    const b=node('button',category?'pe-category':'pe-filter');b.type='button';
    b.dataset.filter=value;b.setAttribute('aria-pressed',String(state.filter===value));
    if(category)b.append(image(category.image,''));
    b.append(node('span','',name));
    b.addEventListener('click',()=>{state.filter=state.filter===value?'':value;window.PEStats?.filter?.(state.filter);
      render();
      if(category)$('restaurants-section').scrollIntoView({block:'nearest',behavior:window.matchMedia('(prefers-reduced-motion: reduce)').matches?'instant':'smooth'});});
    return b;
  }
  function storeCard(r) {
    const a=node('a','pe-store');a.href=live?'index.html?local='+encodeURIComponent(r.id)+'#store-detail':'restaurante.html?id='+encodeURIComponent(r.id);
    a.append(image(r.cover,'pe-store-cover'));
    const info=node('div','pe-store-info'),heading=node('div','pe-store-heading');
    heading.append(image(r.logo,'pe-store-logo'),node('h3','',r.name));info.append(heading);
    info.append(node('p','',r.category),node('p','pe-store-meta',(r.isOpen?'Abierto':'Cerrado')+(live?' · '+(PE.data.services?.[r.id]?.pickup?(PE.data.services[r.id].delivery?'Delivery y recojo':'Solo recojo en local'):'Delivery'):' · '+r.deliveryTime+' · '+PE.money(r.deliveryFee))));
    a.addEventListener('click',()=>window.PEStats?.store?.(r));a.append(info);return a;
  }
  const productDialog=$('product-dialog');
  let currentProduct=null,qty=1,editingKey=null;
  function selectedExtras(){return Array.from($('product-extras').querySelectorAll('input:checked'),el=>el.value).filter(Boolean);}
  function updateProduct(){
    const q=window.PEBasket.quote(currentProduct,selectedExtras());
    $('product-qty').textContent=String(qty);
    $('qty-minus').disabled=qty<=1;$('qty-plus').disabled=qty>=99;
    $('product-add').disabled=!q;
    $('product-add').textContent=q?(editingKey?'Guardar · ':'Agregar · ')+PE.money(q.unitCents*qty/100):'Completa las opciones requeridas';
  }
  function openProduct(p,line=null){
    currentProduct=p;qty=line?.qty||1;editingKey=line?.key||null;$('product-error').textContent='';
    $('product-title').textContent=p.name;$('product-image').src=p.image;$('product-image').alt=p.name;
    $('product-description').textContent=p.description||'';
    const extras=$('product-extras');extras.replaceChildren();
    for(const g of p.optionGroups||[]){const field=node('fieldset','pe-option-group');const legend=node('legend','',g.label);field.append(legend,node('p','pe-option-hint',g.kind==='variant'?'Elige una presentación · Obligatorio':g.min===0?'Opcional · Elige hasta '+g.max:g.min===g.max?'Obligatorio · Elige '+g.min:'Elige de '+g.min+' a '+g.max));for(const [i,o] of g.options.entries()){const label=node('label','pe-extra-row');const check=node('input');check.type=g.max===1?'radio':'checkbox';check.name='group-'+g.id;check.value=o.id;if(g.max===1&&g.min===1&&i===0)check.checked=true;if(line)check.checked=(line.extraIds||[]).includes(o.id);check.addEventListener('change',()=>{if(g.max>1&&Array.from(field.querySelectorAll('input:checked')).length>g.max)check.checked=false;updateProduct();});const name=node('span','pe-choice-name',o.label);if(typeof o.description==='string'&&o.description.trim())name.append(node('small','pe-choice-description',o.description));label.append(check,name,node('strong','',o.price_cents?'+ '+PE.money(o.price_cents/100):'Incluido'));field.append(label);}if(g.max===1&&g.min===0){const none=node('label','pe-extra-row');const radio=node('input');radio.type='radio';radio.name='group-'+g.id;radio.value='';radio.checked=line?!g.options.some(o=>(line.extraIds||[]).includes(o.id)):true;radio.addEventListener('change',updateProduct);none.append(radio,node('span','','Sin selección'));field.append(none);}extras.append(field);} 
    if(p.extras?.length){
      extras.append(node('h3','','Complementos opcionales'));
      for(const e of p.extras){const label=node('label','pe-extra-row');const check=node('input');check.type='checkbox';check.value=e.id;check.checked=!!line?.extraIds?.includes(e.id);check.addEventListener('change',updateProduct);label.append(check,node('span','',e.label),node('strong','',PE.money(e.priceCents/100)));extras.append(label);}
    }
    updateProduct();productDialog.showModal();if(!line)window.PEStats?.view(p);productDialog.querySelector(".pe-product-scroll").scrollTop=0;
  }
  $('product-close').addEventListener('click',()=>productDialog.close());
  $('qty-minus').addEventListener('click',()=>{if(qty>1)qty--;updateProduct();});
  $('qty-plus').addEventListener('click',()=>{if(qty<99)qty++;updateProduct();});
  $('product-form').addEventListener('submit',e=>{
    e.preventDefault();
    if(!currentProduct)return;
    let ok;if(editingKey){const next=window.PEBasket.replaceLine(PE.cart,editingKey,currentProduct,qty,selectedExtras(),PE.data.products,PE.data.restaurants);ok=!!next;if(next){window.PEStats?.changes?.(PE.cart,next);PE.cart=next;PE.saveCart();window.dispatchEvent(new CustomEvent('pe:cart'));}}else ok=PE.add(currentProduct.id,qty,selectedExtras());if(!ok){$('product-error').textContent='Revisa el carrito: solo se permite un local y hasta 99 unidades por configuración.';return;}
    if(!editingKey)window.PEStats?.add(currentProduct,qty,selectedExtras);productDialog.close();if(editingKey){location.href='checkout.html';return;}
  });
  let favoriteIds=new Set(),favoriteUser=false;const heartMarkup="<svg viewBox=\"0 0 24 24\" aria-hidden=\"true\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M12 20.5 4.7 13.4C.7 9.6 3.2 4.6 7.3 4.6c2 0 3.6 1.1 4.7 2.5 1.1-1.4 2.7-2.5 4.7-2.5 4.1 0 6.6 5 2.6 8.8Z\"/></svg>";function syncHeart(b){const on=favoriteIds.has(b.dataset.favorite);b.innerHTML=heartMarkup;b.setAttribute('aria-pressed',String(on));b.setAttribute('aria-label',(on?'Quitar ':'Guardar ')+(b.dataset.productName||'producto')+' de favoritos');}
  async function loadFavorites(){if(!live)return;try{const db=PEBackend.client(),u=await db.auth.getUser();if(u.error||!u.data?.user)return;const r=await db.rpc('pe_product_favorites_qa');if(r.error)return;favoriteUser=true;favoriteIds=new Set(r.data.saved.map(x=>x.id));document.querySelectorAll('[data-favorite]').forEach(b=>{syncHeart(b);});}catch{}}
  function productCard(p) {
    const r=PE.data.restaurants.find(x=>x.id===p.restaurantId);
    const card=node('article','pe-product');card.append(image(p.image,'',p.name));if(live){const heart=node('button','pe-product-favorite');heart.type='button';heart.dataset.favorite=p.id;heart.dataset.productName=p.name;syncHeart(heart);heart.onclick=async()=>{if(!favoriteUser){location.href='clientes/login.html';return;}heart.disabled=true;try{const r=await PEBackend.client().rpc('pe_product_favorites_qa',{p_product:p.id,p_save:!favoriteIds.has(p.id)});if(r.error)throw Error(r.error.message);favoriteIds=new Set(r.data.saved.map(x=>x.id));window.PEStats?.favorite?.(p,favoriteIds.has(p.id));document.querySelectorAll('[data-favorite]').forEach(syncHeart);}catch(e){notice(e.message);}finally{heart.disabled=false;}};card.append(heart);}
    const info=node('div','pe-product-info');
    const link=node('a');link.href=live?'index.html?local='+encodeURIComponent(p.restaurantId)+'#offers-section':'restaurante.html?id='+encodeURIComponent(p.restaurantId);link.append(node('h3','',p.name));link.addEventListener('click',()=>window.PEStats?.select?.(p));
    info.append(link,node('p','',isMenu?(p.description||''):r?.name||''));
    const row=node('div','pe-price-row'),button=node('button','','+');button.type='button';button.setAttribute('aria-label','Agregar '+p.name+' al carrito');button.disabled=!r?.isOpen;
    button.addEventListener('click',()=>{
      const other=otherStore(window.PEBasket.summary(PE.cart,PE.data.products),p.restaurantId);
      if(other){window.PEStats?.block?.('other_store');notice('Tu carrito contiene productos de otro local. Revísalo antes de agregar.');return;}
      if(live){window.PEStats?.select?.(p);openProduct(p);return;}
      if(PE.add(p.id)===false)notice('No se pudo agregar el producto.');
    });
    row.append(node('strong','',PE.money(p.price)),button);info.append(row);card.append(info);return card;
  }
  function fill(id,items,make,empty) {
    const el=$(id);el.replaceChildren(...(items.length?items.map(make):[node('p','pe-empty',empty)]));if(id==='products')window.PEStats?.observe();
  }
  function renderStoreDetail(store) {
    const el=$('store-detail');el.hidden=false;el.replaceChildren();
    const back=node('a','pe-store-back','← Todos los locales');back.href='index.html#restaurants-section';el.append(back);
    if(!store){el.append(node('p','pe-empty','Este local no está disponible.'));return;}
    el.append(image(store.cover,'pe-detail-cover'));
    const card=node('div','pe-detail-info');
    const row=node('div','pe-detail-title');
    row.append(image(store.logo,'pe-detail-logo'),node('h1','',store.name));card.append(row);
    card.append(node('p','',store.category),node('p','pe-detail-status',(store.isOpen?'Abierto':'Cerrado')+' · Envío por calcular'));
    if(store.address)card.append(node('p','',store.address));
    el.append(card);document.title=store.name+' · Pacha Eats';
  }
  function render() {
    const data=PE.data;
    if(isMenu){
      const {store,menu}=resolveMenu(data.restaurants,data.products,selectedStore);
      const result=selectCatalog(store?[store]:[],menu,state.term,state.filter,true);
      $('offers-title').textContent=store && ['Mercado','Farmacia','Bodegas'].some(k=>categoryMatch(store.category,k))?'Catálogo del local':'Menú del local';
      window.PEStats?.search?.(state.term,result.products.length);fill('products',result.products,productCard,store?'No encontramos productos disponibles.':'Este local no está disponible.');
      document.querySelectorAll('[data-filter]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.filter===state.filter)));
      return;
    }
    const result=selectCatalog(data.restaurants,data.products,state.term,state.filter);
    $('restaurants-title').textContent=state.filter?state.filter+' en Pachacámac':'Restaurantes en Pachacámac';
    fill('restaurants',result.stores,storeCard,state.filter&&!state.term?'Aún no hay locales disponibles en esta categoría.':'No encontramos locales con esos filtros.');
    const featured=!live&&!state.term&&!state.filter?result.products.filter(p=>p.primeDeal):result.products;
    window.PEStats?.search?.(state.term,featured.length+result.stores.length);fill('products',featured,productCard,'No encontramos productos disponibles.');
    document.querySelectorAll('[data-filter]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.filter===state.filter)));
  }
  function updateBasketBar(){const bar=$('basket-bar');if(!PE.data.products){bar.hidden=true;return;}const s=window.PEBasket.summary(PE.cart,PE.data.products);bar.hidden=s.count===0;document.body.classList.toggle('has-basket',s.count>0);$('basket-count').textContent=s.count+' '+(s.count===1?'producto':'productos');$('basket-subtotal').textContent=PE.money(s.cents/100);const r=PE.data.restaurants.find(x=>x.id===s.restaurantId);$('basket-local').textContent=r?.name||'';}
  window.addEventListener('pe:cart',updateBasketBar);
  async function load() {
    $('home-error').hidden=true;
    try {
      await PE.load();
      PE.data.restaurants=PE.data.restaurants.map(r=>({...r,name:r.name.replace(/\s*\(prueba\)\s*$/i,'')}));
      if(live){$('offers-title').textContent='Productos disponibles';}
      $('categories').replaceChildren(...homeCategories.map(c=>{
        const original=c.image.endsWith('.png') && PE.data.categories.find(x=>normalize(x.name)===normalize(c.name)&&x.image&&!x.image.includes('Logo1.png'));
        return filterButton(c.name,c.name,original||c);
      }));
      if(isMenu){
        const {store,categories}=resolveMenu(PE.data.restaurants,PE.data.products,selectedStore);
        renderStoreDetail(store);window.PEStats?.menu(store);$('menu-filters').hidden=false;
        $('menu-filters').replaceChildren(...[['Todos',''],...categories.map(c=>[c,c])].map(([n,v])=>filterButton(n,v)));
      }
      render();updateBasketBar();loadFavorites();const chosen=new URLSearchParams(location.search).get('product');if(chosen){const p=PE.data.products.find(x=>x.id===chosen);if(p&&PE.data.restaurants.find(x=>x.id===p.restaurantId)?.isOpen)openProduct(p);}const editKey=new URLSearchParams(location.search).get('edit');if(editKey){const line=PE.cart.find(x=>x.key===editKey),product=line&&PE.data.products.find(x=>x.id===line.id),store=product&&PE.data.restaurants.find(x=>x.id===product.restaurantId);if(product&&store?.isOpen)openProduct(product,line);else notice('Esta configuración no está disponible para editar.');}
    } catch {
      ['categories','restaurants','products'].forEach(id=>$(id).replaceChildren());$('home-error').hidden=false;
    }
  }
  $('all-stores').addEventListener('click',()=>{
    state.filter='';state.term='';$('home-search').value='';
    if(PE.data.products)render();
  });
  $('home-search').addEventListener('input',e=>{state.term=e.target.value;if(PE.data.products&&PE.data.restaurants)render();});
  $('home-retry').addEventListener('click',load);
  load();
})();

