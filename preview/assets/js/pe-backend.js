/* Adaptador compartido. No hay fallback automático de Supabase a JSON. */
(function(root){
  'use strict';
  const safeImage = (value, fallback) => {
    if(typeof value !== 'string') return fallback;
    if(/^assets\/img\/[\w .%()/\-\u00c0-\u024f]+$/u.test(value) && !value.includes('..')) return value;
    try { const url=new URL(value); if(url.protocol==='https:') return url.href; } catch {}
    return fallback;
  };
  function extraApplies(e,p){return e.business_id===p.business_id&&(e.scope==='all'||(e.scope==='selected'&&Array.isArray(e.product_ids)&&e.product_ids.includes(p.id)));}
  function mapCatalog(businesses,categories,products,extras=[]){
    const active=businesses.filter(b=>b.status==='active');
    const cats=categories.filter(c=>c.active).sort((a,b)=>a.name.localeCompare(b.name,'es',{sensitivity:'base'}));
    const catById=new Map(cats.map(c=>[c.id,c]));
    const ids=new Set(active.map(b=>b.id));
    const stock=products.filter(p=>p.available===true&&ids.has(p.business_id)&&(!p.category_id||(catById.has(p.category_id)&&(!catById.get(p.category_id).business_id||catById.get(p.category_id).business_id===p.business_id)))&&Number.isSafeInteger(p.price_cents)&&p.price_cents>=0);
    const stocked=new Set(stock.map(p=>p.business_id));
    const used=new Set(stock.map(p=>p.category_id));
    return {
      restaurants:active.filter(b=>stocked.has(b.id)).map(b=>({id:b.id,slug:b.slug,name:b.name,category:b.category||'Comercio',address:b.public_address||'',district:b.district,isOpen:b.is_open===true,cover:safeImage(b.cover_url,'assets/img/banners/Banner1.png'),logo:safeImage(b.logo_url,'assets/img/logos/Logo1.png'),tags:[],deliveryFee:null,deliveryTime:null})),
      categories:cats.filter(c=>used.has(c.id)).map(c=>({name:c.name,filter:c.name,image:safeImage(c.image_url,'assets/img/logos/Logo1.png')})),
      products:stock.map(p=>({id:p.id,restaurantId:p.business_id,name:p.name,category:catById.get(p.category_id)?.name||'',categoryOrder:catById.get(p.category_id)?.sort_order??0,description:p.description||'',price:p.price_cents/100,priceCents:p.price_cents,image:safeImage(p.image_url,'assets/img/logos/Logo1.png'),available:true,primeDeal:false,optionGroups:Array.isArray(p.option_groups)?p.option_groups:[],extras:extras.filter(e=>extraApplies(e,p)&&e.available===true&&Number.isSafeInteger(e.price_cents)&&e.price_cents>=0).map(e=>({id:e.id,label:e.label,priceCents:e.price_cents,available:true}))}))
    };
  }
  if(typeof module!=='undefined'&&module.exports){module.exports={mapCatalog,safeImage,extraApplies};return;}
  const config=root.PE_CONFIG;
  const live=config?.mode==='supabase';
  let instance;
  function sessionKey(){const p=root.location?.pathname||'';if(/\/restaurantes\//.test(p))return 'pe_merchant_auth_v1';if(/\/repartidores\//.test(p))return 'pe_rider_auth_v1';if(/\/admin\//.test(p))return 'pe_admin_auth_v1';return 'pe_supabase_auth_v1';}
  function client(){
    if(!live||!root.supabase?.createClient||!config.supabaseUrl||!config.supabasePublishableKey?.startsWith('sb_publishable_'))throw new Error('Conexión no configurada');
    if(!instance)instance=root.supabase.createClient(config.supabaseUrl,config.supabasePublishableKey,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true,storageKey:sessionKey()}});
    return instance;
  }
  async function readTable(table,columns,order){
    const result=[];const size=200;
    for(let start=0;;start+=size){
      const {data,error}=await client().from(table).select(columns).order(order,{ascending:true}).range(start,start+size-1);
      if(error||!Array.isArray(data))throw new Error('No se pudo leer el catálogo');
      result.push(...data);
      if(data.length<size) return result;
    }
  }
  async function loadCatalog(){
    const [b,c,p,e,h]=await Promise.all([
      readTable('pe_businesses','id,slug,name,category,public_address,district,logo_url,cover_url,status,is_open','id'),
      readTable('pe_categories','id,slug,business_id,name,image_url,active,sort_order','id'),
      readTable('pe_products','id,business_id,category_id,name,description,price_cents,image_url,available,option_groups','id'),
      readTable('pe_shared_extras','id,business_id,label,price_cents,available,scope,product_ids','id'),
      readTable('pe_business_open_state','id,is_open_now','id')
    ]);
    c.sort((a,b)=>a.name.localeCompare(b.name,'es',{sensitivity:'base'}));
    const hours=new Map(h.map(x=>[x.id,x.is_open_now===true]));
    const rank=await client().rpc('pe_ranked_businesses_qa');if(!rank.error&&Array.isArray(rank.data)){const pos=new Map(rank.data.map((id,i)=>[id,i]));b.sort((a,z)=>(pos.get(a.id)??999999)-(pos.get(z.id)??999999));}const result=mapCatalog(b.map(x=>({...x,is_open:hours.get(x.id)===true})),c,p,e);
    if(typeof location!=='undefined'&&/^\/(index.html|restaurantes.html|productos.html|restaurante.html|checkout.html|clientes\/favoritos.html)?$/.test(location.pathname.replace(/^\/preview\//,'/'))){
     const {data,error}=await client().rpc('pe_live_services');
     if(error||!data)throw Error('No se pudo comprobar la disponibilidad. Reintenta.');
     result.services=data;
     {
      result.restaurants=result.restaurants.filter(r=>data[r.id]?.delivery||data[r.id]?.pickup);
      const live=new Set(result.restaurants.map(r=>r.id));
      result.allProducts=result.products;
      result.products=result.products.filter(p=>{
       if(!live.has(p.restaurantId))return false;
       const offer=data[p.restaurantId]?.offer_id;
       if(!offer)return true;
       if(p.id!==offer||p.priceCents!==(data[p.restaurantId].offer_cents??300))return false;
       p.singleOffer=true;p.extras=[];return true;
      });
      if(!location.pathname.endsWith('checkout.html')&&!Object.values(data).some(s=>s.delivery)){
       const banner=document.createElement('p');banner.id='pickup-notice';banner.setAttribute('role','status');
       banner.style.cssText='margin:12px;padding:14px;background:#fff2df;border-radius:14px;color:#71360a;font-weight:600';
       banner.textContent=result.restaurants.length?'En estos momentos solo contamos con recojos en locales y restaurantes.':'Por ahora no hay comercios disponibles en esta zona.';
       if(!document.getElementById(banner.id))(document.querySelector('main')||document.body).prepend(banner);
      }
     }
    }
    return result;
  }
  root.PEBackend=Object.freeze({live,client,loadCatalog});
})(typeof window==='undefined'?globalThis:window);
