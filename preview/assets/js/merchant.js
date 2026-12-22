(function(){
'use strict';
function cents(v){if(!/^\d{1,7}(\.\d{1,2})?$/.test(String(v)))throw Error('Precio inválido: máximo dos decimales.');const [a,b='']=String(v).split('.');const n=Number(a)*100+Number(b.padEnd(2,'0'));if(!Number.isSafeInteger(n)||n>100000000)throw Error('Precio fuera de rango.');return n;}
function scopePayload(scope,ids,allowed){if(scope==='all')return {scope:'all',product_ids:[]};if(scope!=='selected'||!Array.isArray(ids)||!ids.length||new Set(ids).size!==ids.length||ids.some(id=>!allowed.includes(id)))throw Error('Selecciona al menos un producto válido.');return {scope:'selected',product_ids:ids};}
function validWeek(w){return Array.isArray(w)&&w.length===7&&w.every(d=>Array.isArray(d)&&d.length<=8&&new Set(d).size===d.length&&(!d.includes('24h')||d.length===1)&&d.every(s=>s==='24h'||(typeof s==='string'&&/^([01]\d|2[0-3]):[0-5]\d-([01]\d|2[0-3]):[0-5]\d$/.test(s)&&s.slice(0,5)!==s.slice(6))));}
function mapCoordinates(a,b){if(String(a??'').trim()===''||String(b??'').trim()==='')return null;const lat=Number(a),lng=Number(b);return Number.isFinite(lat)&&Number.isFinite(lng)&&Math.abs(lat)<=90&&Math.abs(lng)<=180?{lat,lng}:null;}
function groupKind(g){if(g?.min!==1||g?.max!==1)return 'custom';if(g.kind==='custom'||g.kind==='variant')return g.kind;return /tama[nñ]o|cantidad|porci[oó]n|presentaci[oó]n|versi[oó]n/i.test(g.label||'')?'variant':'custom';}
function selectionMode(g){if(g.min===1&&g.max===1)return 'required';if(g.min===0&&g.max===1)return 'optional';return 'multiple';}
function choiceLimits(kind,mode,min,max){if(kind==='variant'||mode==='required')return {min:1,max:1};if(mode==='optional')return {min:0,max:1};return {min:Number(min),max:Number(max)};}
const catalogFamilies={
 "market": [
  "Abarrotes",
  "Arroz y menestras",
  "Aceites",
  "Pastas",
  "Conservas",
  "Salsas",
  "Condimentos",
  "Azúcar",
  "Harinas",
  "Repostería",
  "Cereales",
  "Desayunos",
  "Café",
  "Infusiones",
  "Panadería",
  "Frutas",
  "Verduras",
  "Carnes",
  "Aves",
  "Pescados",
  "Mariscos",
  "Huevos",
  "Lácteos",
  "Quesos",
  "Embutidos",
  "Congelados",
  "Helados",
  "Snacks",
  "Galletas",
  "Chocolates",
  "Golosinas",
  "Aguas",
  "Gaseosas",
  "Jugos",
  "Energéticas",
  "Rehidratantes",
  "Cuidado personal",
  "Higiene bucal y femenina",
  "Cabello",
  "Bebés",
  "Pañales",
  "Papel",
  "Detergentes",
  "Limpieza",
  "Desinfectantes",
  "Lavandería",
  "Lavavajillas",
  "Útiles de limpieza",
  "Cocina",
  "Descartables",
  "Mascotas",
  "Útiles escolares",
  "Pilas",
  "Otros"
 ],
 "pharmacy": [
  "Medicamentos",
  "Genéricos",
  "Dolor y fiebre",
  "Gripe",
  "Respiratorio",
  "Digestivo",
  "Alergias",
  "Salud cardiovascular",
  "Diabetes",
  "Músculos y articulaciones",
  "Salud ocular e íntima",
  "Botiquín",
  "Primeros auxilios",
  "Vitaminas",
  "Minerales",
  "Suplementos",
  "Nutrición infantil y de adultos",
  "Mamá y bebé",
  "Pañales",
  "Lactancia",
  "Cuidado infantil",
  "Facial",
  "Corporal y capilar",
  "Dermocosmética",
  "Protección solar",
  "Higiene personal",
  "Bucal y femenina",
  "Cuidado masculino",
  "Belleza",
  "Adulto mayor",
  "Equipos médicos",
  "Ortopedia",
  "Heridas",
  "Productos sanitarios"
 ],
 "restaurant": [
  "Entradas",
  "Sopas",
  "Fondos",
  "Especialidades",
  "Menú del día",
  "Combos",
  "Adicionales",
  "Bebidas",
  "Postres"
 ],
 "pollo": [
  "Pollo a la brasa",
  "Porciones",
  "Parrillas",
  "Ensaladas",
  "Guarniciones"
 ],
 "ceviche": [
  "Ceviches",
  "Entradas",
  "Platos fríos",
  "Platos calientes",
  "Arroces",
  "Jaleas",
  "Chicharrones",
  "Leche de tigre"
 ],
 "chifa": [
  "Chaufa",
  "Tallarines",
  "Sopas",
  "Aeropuerto",
  "Combinados",
  "Especiales"
 ],
 "criolla": [
  "Entradas",
  "Guisos",
  "Saltados",
  "Fondos",
  "Menú del día"
 ],
 "burger": [
  "Hamburguesas",
  "Alitas",
  "Broaster",
  "Salchipapas",
  "Papas",
  "Sándwiches",
  "Combos"
 ],
 "pizza": [
  "Pizzas clásicas",
  "Pizzas especiales",
  "Pizzas familiares",
  "Pastas",
  "Pan al ajo"
 ],
 "parrilla": [
  "Carnes",
  "Parrillas",
  "Anticuchos",
  "Piqueos",
  "Guarniciones"
 ],
 "cafe": [
  "Cafés",
  "Bebidas frías",
  "Bebidas calientes",
  "Desayunos",
  "Sándwiches",
  "Pasteles"
 ],
 "pan": [
  "Panes",
  "Pasteles",
  "Bocaditos",
  "Empanadas"
 ],
 "jugo": [
  "Jugos",
  "Extractos",
  "Batidos",
  "Ensaladas de frutas"
 ],
 "helado": [
  "Helados",
  "Copas",
  "Paletas",
  "Milkshakes"
 ],
 "venezuela": [
  "Arepas",
  "Cachapas",
  "Tequeños",
  "Empanadas",
  "Patacones"
 ],
 "saludable": [
  "Ensaladas",
  "Bowls",
  "Wraps",
  "Platos de fondo"
 ]
};
function catalogText(shop,label){
 if(!shop||!isRetail(shop))return label;
 return label.replaceAll('Personaliza tu plato','Personaliza este producto')
  .replaceAll('la carta','el catálogo').replaceAll('carta','catálogo').replaceAll('plato','producto');
}
function isRetail(shop){
 return /^(market|pharmacy|store|drugstore|grocery|retail)$/.test(shop.business_type)||/mercado|bodega|minimarket|farmacia|botica/i.test(shop.category||'');
}
function defaultsFor(shop){
 const category=(shop.category||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
 if(shop.business_type==='pharmacy'||/botica|farmacia/.test(category))return [...catalogFamilies.pharmacy];
 if(isRetail(shop))return [...catalogFamilies.market];
 const patterns={pollo:/polleria|brasa/,ceviche:/ce[bv]iche|marisc/,chifa:/chifa|wok|china/,criolla:/crioll/,burger:/hamburg|alitas|rapida|broaster/,pizza:/pizza|pizzeria/,parrilla:/parrill|anticuch/,cafe:/cafe/,pan:/panader/,jugo:/juguer|jugos/,helado:/helad/,venezuela:/venez/,saludable:/saludable|vegetarian/};
 const list=Object.entries(patterns).filter(([,re])=>re.test(category)).flatMap(([key])=>catalogFamilies[key]);
 return [...new Set([...list,...catalogFamilies.restaurant])];
}
if(typeof module!=='undefined'&&module.exports){module.exports={catalogText,defaultsFor,cents,scopePayload,validWeek,mapCoordinates,groupKind,selectionMode,choiceLimits};return;}
const $=id=>document.getElementById(id),el=(tag,t)=>{const n=document.createElement(tag);if(t!==undefined)n.textContent=t;return n;},status=t=>$('status').textContent=t,money=c=>'S/ '+(c/100).toFixed(2);
let db,stores=[],store=null,products=[],categories=[],extras=[],edit=null,busy=false,approvalCheck=false,restoring=false;
const intakeController=window.PEMerchantRegistration.mount($('intake-form')),pickupController=window.PEMerchantRegistration.mountPickup($('location-form'));
function checked(r){if(r.error)throw Error(r.error.message||'Operación fallida');return r.data;}
function btn(t,fn){const b=el('button',t);b.type='button';b.className='secondary';b.onclick=fn;return b;}
function row(title,desc,actions){const a=el('article'),i=el('div'),b=el('div');i.className='info';b.className='actions';i.append(el('h3',title),el('p',desc));b.append(...actions);a.append(i,b);return a;}
function options(s,opts,value){s.replaceChildren();for(const [v,t] of opts){const o=el('option',t);o.value=v;s.append(o);}if(opts.some(x=>x[0]===value))s.value=value;}
function clear(){intakeController.reset();$('merchant-intake').hidden=true;$('retry-session').hidden=true;$('pickup-map-wrap').hidden=true;resetPickupMap();document.querySelectorAll('.save-feedback').forEach(x=>{x.textContent='';delete x.dataset.state;});$('payout-form').reset();$('location-form').reset();$('hours-form').reset();$('delivery-form').reset();$('weekly-hours').replaceChildren();$('payout-status').textContent='';$('gps-status').textContent='';if($('editor').open)$('editor').close();$('fields').replaceChildren();edit=null;store=null;stores=[];products=[];categories=[];extras=[];$('dashboard').hidden=true;$('logout').hidden=true;$('login').hidden=false;document.body.classList.add('merchant-login');document.body.classList.remove('merchant-restoring');}
async function auth(){const u=checked(await db.auth.getUser())?.user;if(!u){clear();return;}
 const single=await db.rpc('pe_operational_session_qa');if(!single.error&&single.data===false){sessionStorage.setItem('pe_operational_closed','1');await db.auth.signOut({scope:'local'});location.replace('portal.html');return;}const ids=checked(await db.rpc('pe_my_businesses')).map(x=>x.business_id);if(!ids.length){await intake();return;}
 stores=checked(await db.from('pe_businesses').select('id,name,slug,business_type,category,is_open').in('id',ids).order('name'));if(!stores.length)throw Error('Sin restaurantes autorizados.');
 $('merchant-intake').hidden=true;store=stores[0];setTab('products');options($('store-select'),stores.map(s=>[s.id,s.name]),store.id);$('store-label').hidden=stores.length===1;
 await load();setTab(merchantView());$('login').hidden=true;document.body.classList.remove('merchant-login','merchant-restoring');$('dashboard').hidden=false;$('logout').hidden=false;$('retry-session').hidden=true;status('');}
const initialized=new Set();
$('category-cancel').onclick=()=>$('category-remove').close();
async function initializeCategories(shop){
 if(initialized.has(shop.id))return false;
 const response=await db.rpc('pe_catalog_manage',{p_business:shop.id,p_action:'initialize',p_names:defaultsFor(shop)});
 if(response.error){
  if(store?.id===shop.id)$('category-note').textContent='No se pudieron cargar las categorías iniciales. Conservamos las existentes.';
  return false;
 }
 initialized.add(shop.id);
 return response.data>0;
}
async function changeCategory(c,action,target=null){
 if(busy||!store||c.business_id!==store.id)return;
 busy=true;
 try{
  checked(await db.rpc('pe_catalog_manage',{p_business:c.business_id,p_category:c.id,p_action:action,p_target:target}));
  await load();
  status(action==='delete'?'Categoría eliminada.':'Orden actualizado.');
 }catch{status('No se pudo actualizar la categoría. Revisa sus productos y vuelve a intentarlo.');}
 finally{busy=false;}
}
function removeCategory(c){
 const count=products.filter(p=>p.category_id===c.id).length;
 const dialog=$('category-remove'),target=$('category-target');
 const destinations=categories.filter(d=>d.business_id===c.business_id&&d.id!==c.id&&d.active);
 $('category-remove-title').textContent='¿Eliminar «'+c.name+'»?';
 $('category-remove-info').textContent=!count?'Esta categoría no tiene productos.':
  destinations.length?'Reasigna los productos ('+count+') antes de eliminar la categoría.':'Crea o activa otra categoría para trasladar los productos.';
 target.replaceChildren(new Option('Selecciona una categoría',''),...destinations.map(d=>new Option(d.name,d.id)));
 target.hidden=!count||!destinations.length;
 target.required=!target.hidden;
 $('category-confirm').disabled=!!count&&!destinations.length;
 $('category-remove-form').onsubmit=e=>{
  e.preventDefault();
  if(count&&!target.value)return;
  dialog.close();
  changeCategory(c,'delete',count?target.value:null);
 };
 dialog.showModal();
}
function categoryRow(c){
 const controls=[];
 if(c.business_id===store.id){
  controls.push(btn('Editar',()=>open('category',c)),btn(c.active?'Ocultar':'Activar',()=>mutate('pe_categories',c.id,{active:!c.active})));
  const own=categories.filter(d=>d.business_id===store.id);
  if(c!==own[0])controls.push(btn('Subir',()=>changeCategory(c,'up')));
  if(c!==own.at(-1))controls.push(btn('Bajar',()=>changeCategory(c,'down')));
  controls.push(btn('Eliminar',()=>removeCategory(c)));
 }
 return row(c.name,(c.business_id?'Propia':'General')+' · '+(c.active?'Activa':'Oculta'),controls);
}

async function load(){if(!store)return;const bid=store.id;
 const [s,p,c]=await Promise.all([db.from('pe_businesses').select('id,name,slug,business_type,category,is_open,logo_url,cover_url,public_address,district,department,province,service_week,delivery_mode,pickup_lat,pickup_lng').eq('id',bid).single(),db.from('pe_products').select('id,business_id,category_id,name,description,price_cents,image_url,available,option_groups,created_at').eq('business_id',bid).order('name'),db.from('pe_categories').select('id,business_id,name,active,sort_order').or('business_id.is.null,business_id.eq.'+bid).order('name')]);
 const pp=checked(p),ss=checked(s);
 let cc=checked(c);
 if(store?.id!==bid)return;
 $('category-note').textContent='Personaliza las categorías de este local. Las generales vinculadas a productos se conservan.';
 if(await initializeCategories(ss)){
  cc=checked(await db.from('pe_categories').select('id,business_id,name,active,sort_order').or('business_id.is.null,business_id.eq.'+bid));
 }
 const ee=checked(await db.from('pe_shared_extras').select('id,business_id,label,price_cents,available,scope,product_ids').eq('business_id',bid).order('label'));
 const live=checked(await db.from('pe_business_open_state').select('is_open_now,is_paused').eq('id',bid).single());if(store?.id!==bid)return;store={...ss,is_open:!live.is_paused,is_open_now:live.is_open_now};products=pp;categories=cc.filter(c=>c.business_id===bid||pp.some(p=>p.category_id===c.id)).sort((a,b)=>a.sort_order-b.sort_order||a.name.localeCompare(b.name,'es',{sensitivity:'base'}));extras=ee;render();}
async function mutate(table,id,payload){if(busy)return;busy=true;try{checked(await db.from(table).update(payload).eq('id',id).select('id').single());await load();status('');}catch(e){status('No se pudo completar: '+e.message);}finally{busy=false;}}
const catalogLabels=new Map();
function renderCatalogLabels(){
 if(!catalogLabels.size){
  for(const node of document.querySelectorAll('#summary-products h2,#customer-preview,#tab-products h2,#csv-open,#new-product,#tab-extras .section-hint,#group-help h2,#group-help h3,#group-help p,#csv-dialog h2,#csv-dialog p:not([id]),#csv-form button:not([type=button])')){
   if(!node.childElementCount)catalogLabels.set(node,node.textContent);
  }
 }
 for(const [node,label] of catalogLabels)node.textContent=catalogText(store,label);
 $('search').placeholder=catalogText(store,'Buscar plato');
}
function render(){renderCatalogLabels();renderCompletion();settingSummaries(); $('business-name').textContent=store.name;renderPresence();$('orders-link').href='pedidos-qa.html?business='+encodeURIComponent(store.id);$('customer-preview').href='#merchant-preview';
 $('metrics').replaceChildren(...[['Productos',products.length],['Disponibles',products.filter(p=>p.available).length],['Complementos',extras.length]].map(([t,n])=>{const d=el('div');d.append(el('span',t),el('strong',String(n)));return d;}));
 renderProducts();renderRecent();$('category-list').replaceChildren(...categories.map(categoryRow));
 renderExtras();}
function renderPresence(){const badge=$('live-state'),button=$('toggle-open');badge.textContent=store.is_open_now?'Disponible':store.is_open?'Fuera de horario':'Pausado';badge.className='status-pill '+(store.is_open_now?'available live-dot':'hidden-state');$('merchant-presence').classList.toggle('online',store.is_open_now);button.innerHTML=store.is_open?'<svg aria-hidden="true" viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="4" width="4" height="16" rx="1"/><rect x="14" y="4" width="4" height="16" rx="1"/></svg> Pausar local':'<svg aria-hidden="true" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5v14l12-7z"/></svg> Habilitar local';button.classList.toggle('is-open',store.is_open);$('store-hours-hint').textContent=store.service_week?'Según tu horario de atención':'Apertura manual';}
function renderRecent(){const list=products.slice().sort((a,b)=>String(b.created_at||'').localeCompare(String(a.created_at||''))).slice(0,3);$('recent-products').replaceChildren(...(list.length?list.map(productCard):[el('p',catalogText(store,'Aún no tienes platos.'))]))}
function productCard(p){const card=row(p.name,money(p.price_cents)+' · '+(categories.find(c=>c.id===p.category_id)?.name||'Sin categoría'),[btn('Editar',()=>open('product',p)),btn(p.available?'Ocultar':'Activar',()=>mutate('pe_products',p.id,{available:!p.available}))]);if(p.image_url&&(p.image_url.startsWith('https://')||(p.image_url.startsWith('assets/img/')&&!p.image_url.includes('..')))){const img=el('img');img.className='merchant-thumb';img.alt='';img.loading='lazy';img.src=p.image_url.startsWith('assets/img/')?'../'+p.image_url:p.image_url;img.onerror=()=>img.remove();card.prepend(img);}const badge=el('span',p.available?'Disponible':'Oculto');badge.className='status-pill '+(p.available?'available':'hidden-state');card.querySelector('.info').append(badge);return card;}
function renderProducts(){const term=$('search').value.toLowerCase(),rows=products.filter(p=>p.name.toLowerCase().includes(term)).map(productCard);$('product-list').replaceChildren(...(rows.length?rows:[el('p','No hay productos.')]));}
function renderExtras(){const term=$('extra-search').value.trim().toLowerCase();const rows=extras.filter(x=>x.label.toLowerCase().includes(term)).map(x=>{const selected=products.filter(p=>x.product_ids.includes(p.id));const scope=x.scope==='all'?'Todos los productos':selected.length+' productos seleccionados';const card=row(x.label,money(x.price_cents)+' · '+(x.available?'Disponible':'Oculto'),[btn('Editar',()=>open('extra',x)),btn(x.available?'Ocultar':'Activar',()=>mutate('pe_shared_extras',x.id,{available:!x.available}))]);const tag=el('span',scope);tag.className='scope-chip';card.querySelector('.info').append(tag);if(x.scope==='selected'){const names=el('p',selected.map(p=>p.name).join(' · '));names.className='scope-names';card.querySelector('.info').append(names);}return card;});$('extra-list').replaceChildren(...(rows.length?rows:[el('p',term?'No se encontraron complementos.':'Aún no tienes complementos.')]));}
function field(name,label,type,v,o={}){const w=el('label',label),i=el(type==='select'?'select':type==='textarea'?'textarea':'input');if(type==='checkbox')w.className='check-field';i.name=name;if(type==='select')options(i,o.options||[],v);else if(type==='checkbox'){i.type='checkbox';i.checked=!!v;}else{if(type!=='textarea')i.type=type;i.value=v??'';}if(o.required)i.required=true;if(o.max)i.maxLength=o.max;if(o.min!==undefined)i.min=o.min;if(o.step)i.step=o.step;w.append(i);$('fields').append(w);}
function scopeFields(data){const box=el('fieldset');box.className='scope-field';box.append(el('legend','Aplicar a'));const choice=el('div');choice.className='scope-options';const selectedBox=el('div');selectedBox.className='selection-box';const search=el('input');search.type='search';search.placeholder='Buscar productos';search.setAttribute('aria-label','Buscar productos para aplicar el complemento');const count=el('p');count.className='selection-count';const tools=el('div');tools.className='selection-tools';const list=el('div');list.className='selection-list';const initial=new Set(data.product_ids||[]);const checks=[];
for(const p of products){const label=el('label');label.className='product-check';const check=el('input');check.type='checkbox';check.name='target';check.value=p.id;check.checked=initial.has(p.id);const span=el('span',p.name);if(!p.available){const small=el('small',' · Oculto');span.append(small);}label.append(check,span);list.append(label);checks.push({check,label,p});}
const update=()=>{count.textContent=checks.filter(x=>x.check.checked).length+' de '+checks.length+' productos seleccionados';};
const filter=()=>{const q=search.value.trim().toLowerCase();checks.forEach(x=>x.label.hidden=!x.p.name.toLowerCase().includes(q));};search.oninput=filter;
tools.append(btn('Marcar visibles',()=>{checks.filter(x=>!x.label.hidden).forEach(x=>x.check.checked=true);update();}),btn('Desmarcar todo',()=>{checks.forEach(x=>x.check.checked=false);update();}));checks.forEach(x=>x.check.onchange=update);
selectedBox.append(search,tools,count,list);if(!products.length)selectedBox.append(el('p',catalogText(store,'Todavía no hay platos. Puedes aplicar a todos los futuros productos.')));
for(const [value,title,desc] of [['all','Todos los productos',catalogText(store,'Incluye también los platos que crees después.')],['selected','Productos seleccionados',catalogText(store,'Elige los platos de tu carta.')]]){const label=el('label');label.className='scope-option';const radio=el('input');radio.type='radio';radio.name='scope';radio.value=value;radio.checked=(data.scope||'all')===value;const text=el('span');text.append(el('strong',title),el('small',desc));label.append(radio,text);choice.append(label);radio.onchange=()=>{selectedBox.hidden=value!=='selected';checks.forEach(x=>x.check.disabled=value!=='selected');};}
selectedBox.hidden=(data.scope||'all')!=='selected';checks.forEach(x=>x.check.disabled=selectedBox.hidden);box.append(choice,selectedBox);$('fields').append(box);update();}
function inlineExtras(data){const box=el('fieldset');box.className='scope-field inline-extras';box.append(el('legend',catalogText(store,'Complementos del plato')));box.append(el('p','Los complementos generales se aplican automáticamente. También puedes añadir los que ya existen o crear uno nuevo.'));const list=el('div');list.className='selection-list';for(const x of extras){const label=el('label');label.className='product-check';const check=el('input');check.type='checkbox';check.name='attach_extra';check.value=x.id;const linked=x.scope==='all'||(data.id&&x.product_ids.includes(data.id));check.checked=!!linked;check.disabled=!!linked;const detail=el('span',x.label+' · '+money(x.price_cents));if(linked)detail.append(el('small',x.scope==='all'?catalogText(store,' · Todos los platos'):' · Ya asociado'));if(!x.available)detail.append(el('small',' · Oculto'));label.append(check,detail);list.append(label);}if(extras.length)box.append(list);const newList=el('div');newList.className='new-extra-list';box.append(newList);box.append(btn('+ Crear complemento',()=>{if(newList.children.length>=20)return;const line=el('div');line.className='new-extra-row';const a=el('label','Nombre'),n=el('input');n.name='new_extra_label';n.required=true;n.maxLength=100;n.placeholder='Ej. Extra queso';a.append(n);const b=el('label','Precio S/'),p=el('input');p.name='new_extra_price';p.type='number';p.min='0';p.max='1000';p.step='.01';p.required=true;b.append(p);const scopeLabel=el('label','Aplicar a'),scope=el('select');scope.name='new_extra_scope';for(const [v,t] of [['current',catalogText(store,'Solo este plato')],['selected',catalogText(store,'Este plato y otros productos')],['all','Todos los productos']])scope.append(new Option(t,v));scopeLabel.append(scope);const targets=el('div');targets.className='selection-list';targets.hidden=true;for(const product of products.filter(x=>x.id!==data.id)){const label=el('label');label.className='product-check';const check=el('input');check.type='checkbox';check.dataset.extraTarget=product.id;label.append(check,el('span',product.name));targets.append(label);}scope.onchange=()=>targets.hidden=scope.value!=='selected';line.append(a,b,scopeLabel,targets,btn('Quitar',()=>line.remove()));newList.append(line);n.focus();}));box.append(el('p','Para quitar una asociación existente o cambiar su precio global, utiliza la sección Complementos.'));$('fields').append(box);}
function photoEditor(data){const box=el('div');box.className='photo-editor';const pic=el('img');pic.alt='Vista previa de la foto';const safe=src=>typeof src==='string'&&(src.startsWith('assets/img/')&&!src.includes('..')||src.startsWith('https://'));const show=src=>{pic.hidden=!safe(src);if(!pic.hidden)pic.src=src.startsWith('assets/img/')?'../'+src:src;};show(data.image_url);const label=el('label','Subir foto desde el celular');const input=el('input');input.type='file';input.name='photo_file';input.accept='image/webp,image/jpeg,image/png';label.append(input);box.append(pic,label,el('p','JPG, PNG o WebP · hasta 2 MB.'));input.onchange=()=>{const file=input.files[0];if(!file)return;if(file.size>2097152){input.value='';$('editor-error').textContent='La foto debe pesar hasta 2 MB.';return;}const reader=new FileReader();reader.onload=()=>{if(input.isConnected){pic.src=reader.result;pic.hidden=false;}};reader.readAsDataURL(file);};$('fields').append(box);}
function groupEditor(data){
 const root=el('fieldset');root.className='scope-field group-editor';root.id='product-groups';
 const legend=el('legend');legend.append(el('span',catalogText(store,'Personaliza tu plato')),helpButton('Cómo configurar variantes y personalizaciones'));root.append(legend);
 root.append(el('p',catalogText(store,'Añade las presentaciones o elecciones que el cliente podrá seleccionar antes de agregar el plato al carrito.')));
 const tools=el('div');tools.className='group-tools';const list=el('div');list.className='group-list';const empty=el('p',catalogText(store,'Este plato no tiene variantes ni personalizaciones. Puedes dejarlo así si se vende tal cual.'));empty.className='group-empty';
 const input=(label,type,value,required=true)=>{const l=el('label',label),i=el('input');i.type=type;i.value=value??'';i.required=required;if(type==='number'){i.min='0';i.step='1';}l.append(i);return {l,i};};
 function select(label,opts,value){const l=el('label',label),i=el('select');options(i,opts,value);l.append(i);return {l,i};}
 function updateEmpty(){empty.hidden=list.children.length>0;tools.querySelectorAll('button').forEach(x=>x.disabled=list.children.length>=12);}
 function addGroup(g,focus=false){if(list.children.length>=12)return;const box=el('section');box.className='modifier-group';box.dataset.group=g.id;
 const header=el('div');header.className='group-heading';const tag=el('strong');tag.className='group-kind-label';const remove=btn('Eliminar grupo',()=>{if(!confirm(catalogText(store,'¿Eliminar este grupo de opciones del plato?')))return;box.remove();updateEmpty();});remove.className='group-delete';header.append(tag,remove);
 const kind=select('Tipo de configuración',[['variant','Variante · tamaño, cantidad o versión'],['custom','Personalización · sabor, bebida u otro']],groupKind(g));kind.i.dataset.field='kind';
 const title=input('¿Qué elegirá el cliente?','text',g.label);title.i.dataset.field='label';title.i.maxLength=100;title.i.placeholder='Ej. Cantidad de alitas';
 const mode=select('¿Cuántas alternativas puede elegir?',[['required','Una, obligatoria'],['optional','Una, opcional'],['multiple','Varias, con límite de selección']],selectionMode(g));mode.i.dataset.field='mode';
 const limits=el('div');limits.className='two-cols group-limits';for(const key of ['min','max']){const x=input(key==='min'?'Mínimo de elecciones':'Máximo de elecciones','number',g[key]);x.i.dataset.field=key;x.i.max='30';limits.append(x.l);}
 const hint=el('p');hint.className='group-rule';const opts=el('div');opts.className='modifier-options';
 function refresh(){const variant=kind.i.value==='variant';tag.textContent=variant?catalogText(store,'Variante del plato'):'Personalización';title.i.placeholder=variant?'Ej. Cantidad de alitas':'Ej. Elige tus salsas';mode.l.hidden=variant;mode.i.disabled=variant;const advanced=!variant&&mode.i.value==='multiple';limits.hidden=!advanced;limits.querySelectorAll('input').forEach(i=>i.disabled=!advanced);const q=choiceLimits(kind.i.value,mode.i.value,limits.querySelector('[data-field=min]').value,limits.querySelector('[data-field=max]').value);hint.textContent=variant?catalogText(store,'El cliente elige una presentación. El precio del plato es el precio base; cada alternativa puede sumar un importe.'):q.min===0&&q.max===1?'El cliente puede elegir una alternativa o ninguna.':q.min===1&&q.max===1?'El cliente debe elegir una alternativa.':'El cliente elige entre '+q.min+' y '+q.max+' alternativas distintas. Puedes usar mínimo 0 para hacer el grupo opcional.';opts.querySelectorAll('[data-option]').forEach(r=>r.refreshPrice?.());}
 kind.i.onchange=refresh;mode.i.onchange=refresh;limits.addEventListener('input',refresh);
 function addOpt(o={id:'v:'+crypto.randomUUID(),label:'',price_cents:0,description:''},focus=false){if(opts.children.length>=30)return;const row=el('div');row.className='modifier-option';row.dataset.option=o.id;
 const top=el('div');top.className='group-option-heading';top.append(el('strong','Alternativa'),btn('Quitar',()=>{row.remove();refresh();}));const a=input('Nombre de la alternativa','text',o.label);a.i.dataset.field='option-label';a.i.maxLength=100;a.i.placeholder='Ej. 16 alitas';
 const b=input('Precio adicional (S/)','number',(o.price_cents/100).toFixed(2));b.i.dataset.field='price';b.i.step='.01';b.i.max='1000';
 const details=el('details');details.className='option-description';details.open=!!o.description;details.append(el('summary','Descripción opcional'));const desc=el('textarea');desc.dataset.field='option-description';desc.maxLength=300;desc.rows=2;desc.placeholder='Ej. Incluye huevo, queso y tocino';desc.value=typeof o.description==='string'?o.description:'';desc.setAttribute('aria-label','Descripción de la alternativa');details.append(desc);
 const preview=el('p');preview.className='option-price-preview';row.refreshPrice=()=>{try{const base=cents($('edit-form').elements.price.value),extra=cents(b.i.value);preview.textContent=kind.i.value==='variant'?'Precio base + esta variante: '+money(base+extra):extra===0?'Incluido sin costo adicional':'Adicional: '+money(extra);}catch{preview.textContent='Completa el precio base y el importe adicional.';}};b.i.oninput=row.refreshPrice;row.append(top,a.l,b.l,preview,details);opts.append(row);row.refreshPrice();if(focus)a.i.focus();}
 (g.options.length?g.options:[{id:'v:'+crypto.randomUUID(),label:'',price_cents:0}]).forEach(o=>addOpt(o));const add=btn('+ Agregar alternativa',()=>addOpt(undefined,true));add.className='group-add-option';
 box.append(header,kind.l,title.l,mode.l,limits,hint,opts,add);list.append(box);refresh();updateEmpty();if(focus)title.i.focus();}
 const newGroup=(kind)=>({id:crypto.randomUUID(),kind,label:kind==='variant'?'Cantidad o tamaño':'Elige una opción',min:kind==='variant'?1:0,max:1,options:[]});
 const v=btn('+ Agregar variante',()=>addGroup(newGroup('variant'),true));v.className='group-add-variant';const c=btn('+ Agregar personalización',()=>addGroup(newGroup('custom'),true));c.className='group-add-custom';tools.append(v,c);root.append(tools,empty,list);
 (data.option_groups||[]).forEach(g=>addGroup(g));updateEmpty();$('fields').append(root);
 const base=$('edit-form').elements.price;if(base)base.addEventListener('input',()=>root.querySelectorAll('[data-option]').forEach(r=>r.refreshPrice?.()));
}
function helpButton(label){const b=btn('i',()=>{$('group-help').showModal();});b.className='group-help-button';b.setAttribute('aria-label',label);b.title=label;b.setAttribute('aria-haspopup','dialog');return b;}
function collectGroups(){return Array.from($('product-groups').querySelectorAll('[data-group]'),g=>{const get=k=>g.querySelector('[data-field="'+k+'"]').value;const label=get('label').trim(),kind=get('kind'),{min,max}=choiceLimits(kind,get('mode'),get('min'),get('max'));const options=Array.from(g.querySelectorAll('[data-option]'),o=>{const description=o.querySelector('[data-field="option-description"]').value.trim();return {id:o.dataset.option,label:o.querySelector('[data-field="option-label"]').value.trim(),price_cents:cents(o.querySelector('[data-field="price"]').value),...(description?{description}:{} )};});if(!['variant','custom'].includes(kind)||!label||!Number.isInteger(min)||!Number.isInteger(max)||min<0||max<1||min>max||max>options.length||options.some(o=>!o.label||o.price_cents>100000||o.description?.length>300))throw Error('Revisa "'+(label||'grupo sin nombre')+'": añade alternativas válidas y verifica el mínimo y máximo de elecciones.');return {id:g.dataset.group,label,kind,min,max,options};});}
$('close-group-help').onclick=()=>$('group-help').close();$('group-help-ok').onclick=()=>$('group-help').close();
$('csv-open').onclick=()=>{$('csv-feedback').textContent='';$('csv-dialog').showModal();};
 $('csv-download').onclick=async()=>{const out=$('csv-feedback');try{const content='\uFEFF'+window.PEMerchantCSV.template;const native=window.Capacitor?.Plugins?.TemplateDownload;if(window.Capacitor?.isNativePlatform?.()&&native){const r=await native.saveCsv({content});out.textContent=r.saved?'Plantilla guardada.':'Descarga cancelada.';}else{const a=document.createElement('a'),url=URL.createObjectURL(new Blob([content],{type:'text/csv;charset=utf-8'}));a.href=url;a.download=catalogText(store,'plantilla-platos-pacha-eats.csv');document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),3000);out.textContent='Plantilla lista para descargar.';}}catch(e){out.textContent=e.message||'No se pudo descargar la plantilla.';}};
 $('csv-form').onsubmit=async e=>{e.preventDefault();if(busy||!store)return;const f=$('csv-file').files[0],out=$('csv-feedback');if(!f||f.size>1000000){out.textContent='Selecciona un CSV de hasta 1 MB.';return;}busy=true;const button=e.currentTarget.querySelector('button');button.disabled=true;try{const items=window.PEMerchantCSV.validate(await f.text(),categories,products,store.id);checked(await db.from('pe_products').insert(items));await load();out.textContent=items.length+catalogText(store,' platos importados. Agrega las fotos y activa los platos.');$('csv-form').reset();}catch(err){out.textContent=err.message;}finally{busy=false;button.disabled=false;}};
 document.querySelectorAll('[data-close]').forEach(b=>b.onclick=() => $(b.dataset.close).close());
 $('register-open').onclick=()=>$('merchant-register').showModal();
 $('register-form').onsubmit=async e=>{e.preventDefault();const f=e.currentTarget,button=f.querySelector('button[type=submit]');button.disabled=true;try{if(!window.PEPasswordPolicy?.valid(f.elements.password.value))throw Error('Cumple los requisitos de contraseña.');const data=Object.fromEntries(new FormData(f));const r=await db.auth.signUp({email:data.email.trim(),password:data.password,options:{data:{signup_app:'merchant'},emailRedirectTo:'https://pachaeats.com/preview/restaurantes/portal.html'}});if(r.error)throw r.error;if(r.data.session){$('merchant-register').close();await restorePortal();}else{$('merchant-register').close();window.PEConfirmEmail(data.email.trim());f.reset();}}catch(err){$('register-feedback').textContent=err.message;}finally{button.disabled=false;}};
 async function intake(){const data=checked(await db.rpc('pe_merchant_application_qa'));$('merchant-intake').hidden=false;$('login').hidden=true;$('dashboard').hidden=true;$('logout').hidden=false;$('retry-session').hidden=true;document.body.classList.remove('merchant-login','merchant-restoring');const fresh=data.status==='not_registered';$('intake-form').hidden=!fresh;$('intake-refresh').hidden=fresh;$('intake-notices').hidden=fresh;const messages={pending:'Tu solicitud fue enviada. Está pendiente de aprobación.',review:'Tu solicitud está en revisión por administración.',rejected:'Tu solicitud no fue aprobada. Contacta a administración para conocer el motivo.'};$('intake-status').textContent=fresh?'Registra tus datos. Revisaremos tu solicitud antes de habilitar el establecimiento.':messages[data.review_status]||'Tu establecimiento aún no tiene acceso operativo. Contacta a administración.';status('');}
 $('intake-form').onsubmit=async e=>{e.preventDefault();const f=e.currentTarget,b=f.querySelector('button[type=submit]');if(b.disabled)return;b.disabled=true;try{const data=window.PEMerchantRegistration.payload(Object.fromEntries(new FormData(f)));checked(await db.rpc('pe_merchant_application_qa',{p_data:data}));intakeController.reset();await intake();}catch(err){$('intake-status').textContent=err.message||'No se pudo enviar la solicitud. Revisa los datos e inténtalo de nuevo.';}finally{b.disabled=false;}};
 $('intake-refresh').onclick=()=>restorePortal();
 async function checkApproval(){if(approvalCheck||restoring||!db||store||document.hidden||$('merchant-intake').hidden||!$('intake-form').hidden)return;approvalCheck=true;try{const r=await db.rpc('pe_my_businesses');if(!r.error&&r.data?.length)await restorePortal();}catch{}finally{approvalCheck=false;}}
 setInterval(checkApproval,5000);document.addEventListener('visibilitychange',()=>{if(!document.hidden)checkApproval();});

 async function loadCommission(){const bid=store?.id;if(!bid)return;try{const r=checked(await db.rpc('pe_commission_config_qa',{p_business:bid}));if(store?.id!==bid)return;const f=$('commission-form');f.elements.rate.min=r.minimum_bps/100;f.elements.rate.value=r.rate_bps/100;$('commission-value').textContent=r.rate_bps/100+'%';$('edit-commission').disabled=r.locked;f.elements.rate.disabled=r.locked;f.querySelector('button').disabled=r.locked;$('commission-min').textContent='Mínimo establecido por administración: '+r.minimum_bps/100+'%'+(r.locked?' · Próximo cambio: '+new Date(r.next_change_at).toLocaleString('es-PE',{timeZone:'America/Lima'}):'');}catch(e){$('commission-feedback').textContent=e.message;}}
 $('edit-commission').onclick=()=>$('commission-dialog').showModal();$('edit-brand').onclick=()=>$('brand-dialog').showModal();
 $('commission-form').onsubmit=async e=>{e.preventDefault();try{checked(await db.rpc('pe_commission_config_qa',{p_business:store.id,p_rate:Math.round(Number(e.currentTarget.elements.rate.value)*100)}));$('commission-feedback').textContent='Comisión guardada.';await loadCommission();$('commission-dialog').close();}catch(err){$('commission-feedback').textContent=err.message;}};
 function imageUrl(v){return typeof v==='string'&&v.startsWith('https://')?v:v?.startsWith('assets/img/')&&!v.includes('..')?'../'+v:'';}
 function paintBrand(){for(const [id,k] of [['brand-logo','logo_url'],['brand-cover','cover_url']]){const img=$(id),url=imageUrl(store[k]);img.hidden=!url;if(url)img.src=url;else img.removeAttribute('src');}}
 $('brand-form').onsubmit=async e=>{e.preventDefault();if(busy||!store)return;busy=true;try{const f=e.currentTarget;for(const kind of ['logo','cover']){const file=f.elements[kind].files[0];if(!file)continue;const url=await window.PEMerchantImages.upload(db,store.id,file);const path=new URL(url).pathname.split('/').slice(-2).join('/');checked(await db.rpc('pe_business_brand_qa',{p_business:store.id,p_kind:kind,p_path:path}));}await load();paintBrand();f.reset();$('brand-feedback').textContent='Imágenes guardadas.';$('brand-dialog').close();}catch(err){$('brand-feedback').textContent=err.message;}finally{busy=false;}};
 $('customer-preview').onclick=e=>{e.preventDefault();if(!store)return;const content=$('merchant-preview-content');content.replaceChildren();for(const k of ['cover_url','logo_url']){const url=imageUrl(store[k]);if(url){const img=el('img');img.src=url;img.alt='';img.className=k==='cover_url'?'pe-brand-cover':'merchant-thumb';content.append(img);}}content.append(el('h2',store.name));for(const p of products.filter(x=>x.available)){const a=el('article');a.className='pe-finance-card';const url=imageUrl(p.image_url);if(url){const img=el('img');img.src=url;img.alt='';img.className='merchant-thumb';a.append(img);}a.append(el('h3',p.name),el('p',p.description||''),el('strong',money(p.price_cents)));content.append(a);}$('merchant-preview').showModal();};
 

function open(type,data={}){if(busy||!store)return;edit={type,data,bid:store.id};$('fields').replaceChildren();$('editor-error').textContent='';$('editor-title').textContent=(data.id?'Editar ':'Crear ')+({product:catalogText(store,'plato'),category:'categoría',extra:'complemento'}[type]);
 if(type==='product'){field('name',catalogText(store,'Nombre del plato'),'text',data.name,{required:true,max:150});field('description','Descripción','textarea',data.description,{max:3000});field('price','Precio S/','number',data.price_cents===undefined?'':(data.price_cents/100).toFixed(2),{required:true,min:0,step:'.01'});field('category','Categoría','select',data.category_id||'',{options:[['','Sin categoría'],...categories.map(c=>[c.id,c.name+(c.active?'':' (oculta)')])]});photoEditor(data);field('image','URL de imagen (opcional)','text',data.image_url,{max:1000});groupEditor(data);field('active','Disponible al cliente','checkbox',data.available??true);const avail=$('fields').lastElementChild;avail.classList.add('pe-availability-badge');const help=btn('i',()=>{$('availability-help').hidden=!$('availability-help').hidden;help.setAttribute('aria-expanded',String(!$('availability-help').hidden));});help.className='group-help-button pe-availability-help';help.setAttribute('aria-label','Información de disponibilidad');help.setAttribute('aria-controls','availability-help');help.setAttribute('aria-expanded','false');const availRow=el('div');availRow.className='pe-availability-row';avail.before(availRow);availRow.append(avail,help);const explanation=el('p',catalogText(store,'Marcado: el plato aparece en la carta del cliente (si el local y categoría están disponibles). Desmarcado: se oculta sin borrarlo.'));explanation.id='availability-help';explanation.hidden=true;$('fields').append(explanation);inlineExtras(data);}
 if(type==='category'){field('name','Nombre','text',data.name,{required:true,max:100});field('active','Visible','checkbox',data.active??true);}
 if(type==='extra'){field('name','Nombre del complemento','text',data.label,{required:true,max:100});field('price','Precio adicional S/','number',data.price_cents===undefined?'':(data.price_cents/100).toFixed(2),{required:true,min:0,step:'.01'});scopeFields(data);field('active','Disponible al cliente','checkbox',data.available??true);}
 $('editor').showModal();}
$('edit-form').onsubmit=async e=>{e.preventDefault();if(busy||!edit||store?.id!==edit.bid)return;busy=true;$('save-editor').disabled=true;$('editor-error').textContent='';try{const {type,data,bid}=edit,f=new FormData(e.currentTarget),name=String(f.get('name')||'').trim();if(!name)throw Error('Escribe un nombre.');let table,payload;
 if(type==='product'){table='pe_products';const image=String(f.get('image')||'').trim();if(image&&!image.startsWith('https://')&&!image.startsWith('assets/img/'))throw Error('Usa HTTPS o assets/img/.');payload={name,description:String(f.get('description')||''),price_cents:cents(f.get('price')),category_id:f.get('category')||null,image_url:image||null,available:f.has('active')};if(!data.id)payload.business_id=bid;}
 if(type==='category'){table='pe_categories';payload={name,active:f.has('active')};if(!data.id)Object.assign(payload,{business_id:bid,sort_order:1+Math.max(0,...categories.map(c=>c.sort_order||0)),slug:'menu-'+crypto.randomUUID()});}
 if(type==='extra'){table='pe_shared_extras';payload={label:name,price_cents:cents(f.get('price')),available:f.has('active'),...scopePayload(f.get('scope'),f.getAll('target'),products.map(p=>p.id))};if(payload.price_cents>100000)throw Error('Complemento fuera de rango.');if(!data.id)payload.business_id=bid;}
 if(type==='product'){payload.option_groups=collectGroups();const photo=f.get('photo_file');const created=Array.from($('fields').querySelectorAll('.new-extra-row')).map(r=>{const scope=r.querySelector('[name=new_extra_scope]').value;return {label:r.querySelector('[name=new_extra_label]').value.trim(),price_cents:cents(r.querySelector('[name=new_extra_price]').value),scope:scope==='all'?'all':'selected',product_ids:scope==='selected'?Array.from(r.querySelectorAll('[data-extra-target]:checked')).map(x=>x.dataset.extraTarget):[]};});if(created.some(x=>!x.label||x.price_cents>100000))throw Error('Revisa nombre y precio de los nuevos complementos.');if(photo?.size)payload.image_url=await window.PEMerchantImages.upload(db,bid,photo);checked(await db.rpc('pe_save_product_with_extras',{p_business:bid,p_id:data.id||null,p_product:payload,p_attach:f.getAll('attach_extra'),p_new:created}));}else{const query=data.id?db.from(table).update(payload).eq('id',data.id):db.from(table).insert(payload);checked(await query.select('id').single());}$('editor').close();try{await load();status('Cambios guardados en Supabase.');}catch{status('Cambios guardados. Recarga para verlos.');}
 }catch(err){$('editor-error').textContent=err.message;}finally{busy=false;$('save-editor').disabled=false;}};
$('close-editor').onclick=()=>$('editor').close();$('new-product').onclick=()=>open('product');$('new-category').onclick=()=>open('category');$('new-extra').onclick=()=>open('extra');$('search').oninput=renderProducts;$('extra-search').oninput=renderExtras;$('toggle-open').onclick=()=>mutate('pe_businesses',store.id,{is_open:!store.is_open});
$('store-select').onchange=async e=>{if(busy)return;$('payout-form').reset();$('payout-status').textContent='';store=stores.find(s=>s.id===e.target.value);try{await load();setTab(merchantView());}catch(err){status(err.message);}};
function renderCompletion(){if(store)$('merchant-config-reminder').hidden=merchantView()!=='summary'||Boolean(store.public_address&&store.pickup_lat!=null&&store.pickup_lng!=null&&store.service_week&&store.delivery_mode!=='unconfigured');}
$('complete-local').onclick=()=>navigateTab('settings');
function merchantView(){const v=new URLSearchParams(location.search).get('view');return ['products','categories','extras','settings'].includes(v)?v:'summary';}
function setTab(name){renderCompletion();$('merchant-config-reminder').hidden=name!=='summary'||$('merchant-config-reminder').hidden;$('store-heading').hidden=name==='settings'&&stores.length<=1;$('merchant-presence').hidden=name!=='summary';document.querySelectorAll('.pe-module-nav nav a').forEach(a=>{const u=new URL(a.href,location.href),selected=u.pathname===location.pathname&&(u.searchParams.get('view')||'summary')===name;if(selected)a.setAttribute('aria-current','page');else a.removeAttribute('aria-current');});document.querySelectorAll('.pe-module-nav').forEach(n=>n.open=false);$('metrics').hidden=name!=='summary';$('summary-links').hidden=name!=='summary';$('summary-products').hidden=name!=='summary';for(const t of ['products','categories','extras','settings'])$('tab-'+t).hidden=t!==name;if(name==='settings'&&store){resetPickupMap();document.querySelectorAll('.save-feedback').forEach(x=>{x.textContent='';delete x.dataset.state;});renderSettings();loadCommission();paintBrand();}}
function navigateTab(name){const u=new URL(location.href);if(name==='summary')u.searchParams.delete('view');else u.searchParams.set('view',name);history.pushState({},'',u);setTab(name);window.scrollTo(0,0);}document.querySelectorAll('.pe-module-nav a').forEach(a=>{const u=new URL(a.href,location.href);if(u.pathname===location.pathname)a.addEventListener('click',e=>{if(!store)return;e.preventDefault();navigateTab(u.searchParams.get('view')||'summary');});});$('all-products').onclick=()=>navigateTab('products');window.addEventListener('popstate',()=>{if(store)setTab(merchantView());});document.querySelectorAll('[data-tab]').forEach(b=>b.onclick=()=>navigateTab(b.dataset.tab));setInterval(async()=>{if(!store||busy||document.visibilityState!=='visible')return;const id=store.id;try{const r=checked(await db.from('pe_business_open_state').select('is_open_now,is_paused').eq('id',id).single());if(store?.id===id){store.is_open=!r.is_paused;store.is_open_now=r.is_open_now;renderPresence();}}catch{}},30000);

// Settings: ordinary authenticated client; RLS controls every write and financial read.
const days=['Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo'];
let weekDraft=Array.from({length:7},()=>[]),sameWeek=false;
const cloneWeek=w=>w.map(d=>[...d]);
function setDay(i,slots){if(sameWeek)weekDraft=days.map(()=>[...slots]);else weekDraft[i]=[...slots];}
function buildHours(hours){weekDraft=validWeek(hours)?cloneWeek(hours):days.map(()=>[]);sameWeek=weekDraft[0].length>0&&weekDraft.every(d=>JSON.stringify(d)===JSON.stringify(weekDraft[0]));$('same-week').checked=sameWeek;$('hours-note').textContent=hours===null?'Todavía no has guardado un horario. El local sigue con apertura manual hasta que lo guardes.':'';drawHours();}
function drawHours(){const target=$('weekly-hours');target.replaceChildren();for(let i=0;i<7;i++){const slots=weekDraft[i],active=slots.length>0,full=slots[0]==='24h',r=el('div');r.className='week-day';const head=el('div');head.className='day-head';const on=el('label');on.className='day-check';const c=el('input');c.type='checkbox';c.checked=active;c.disabled=sameWeek;on.append(c,el('strong',days[i]));c.onchange=()=>{setDay(i,c.checked?['12:00-23:00']:[]);drawHours();};head.append(on,el('span',active?'Atiende':'Cerrado'));r.append(head);if(sameWeek&&i>0){r.append(el('p',slots[0]==='24h'?'24 horas':slots.join(' · ')));target.append(r);continue;}
if(active){const h=el('label');h.className='check-field day-full';const check=el('input');check.type='checkbox';check.checked=full;h.append(el('span','Abierto 24 horas'),check);check.onchange=()=>{setDay(i,check.checked?['24h']:['12:00-23:00']);drawHours();};r.append(h);
if(!full){slots.forEach((slot,j)=>{const line=el('div');line.className='shift-line';for(const [part,cap] of [[0,'Apertura'],[1,'Cierre']]){const l=el('label',cap),t=el('input');t.type='time';t.required=true;t.value=slot.split('-')[part]||'';t.setAttribute('aria-label',days[i]+' '+cap+' '+(j+1));t.oninput=()=>{const parts=weekDraft[i][j].split('-');parts[part]=t.value;const next=[...weekDraft[i]];next[j]=parts.join('-');setDay(i,next);if(sameWeek)target.querySelectorAll('.week-day').forEach((node,k)=>{if(k>0)node.querySelector('p').textContent=weekDraft[k].join(' · ');});};l.append(t);line.append(l);}if(j>0){const remove=btn('×',()=>{setDay(i,weekDraft[i].filter((_,k)=>k!==j));drawHours();});remove.className='shift-remove';remove.setAttribute('aria-label','Quitar horario '+(j+1)+' de '+days[i]);line.append(remove);}r.append(line);});const add=btn('+ Agregar otro horario (horario partido)',()=>{if(weekDraft[i].length<8){setDay(i,[...weekDraft[i],'18:00-23:00']);drawHours();}});add.className='shift-add';add.disabled=slots.length>=8;r.append(add);}}
target.append(r);}}
$('same-week').onchange=()=>{sameWeek=$('same-week').checked;if(sameWeek){const selected=weekDraft.find(d=>d.length)||['12:00-23:00'];weekDraft=days.map(()=>[...selected]);}drawHours();};
let pickupMap=null,pickupMarker=null;
function resetPickupMap(){if(pickupMap)pickupMap.remove();pickupMap=null;pickupMarker=null;$('pickup-map-link').hidden=true;}
function updatePickupLink(point){const a=$('pickup-map-link');a.hidden=!point;if(point)a.href='https://www.openstreetmap.org/?mlat='+point.lat+'&mlon='+point.lng+'#map=18/'+point.lat+'/'+point.lng;}
function placePickup(point,manual=false){if(!pickupMap||!point)return;const pos=[point.lat,point.lng];if(!pickupMarker){pickupMarker=L.marker(pos,{draggable:true,autoPan:true,icon:L.divIcon({className:'pickup-pin',html:'<span></span>',iconSize:[30,40],iconAnchor:[15,39]}),title:'Ubicación de recojo',alt:'Ubicación de recojo'}).addTo(pickupMap);pickupMarker.on('dragend',()=>{const p=pickupMarker.getLatLng();placePickup({lat:p.lat,lng:p.lng},true);});}else pickupMarker.setLatLng(pos);updatePickupLink(point);if(manual){fillForm($('location-form'),{lat:point.lat.toFixed(6),lng:point.lng.toFixed(6)});$('gps-status').textContent='Ubicación ajustada. Pulsa Guardar ubicación para confirmarla.';$('location-feedback').textContent='';}}
function renderPickupMap(){const form=$('location-form'),point=mapCoordinates(form.elements.lat.value,form.elements.lng.value);const wrap=$('pickup-map-wrap');wrap.hidden=false;if(!window.L){$('map-feedback').textContent='No se pudo cargar el mapa. Puedes usar GPS o introducir las coordenadas manualmente.';updatePickupLink(point);return;}if(!pickupMap){pickupMap=L.map('pickup-map',{scrollWheelZoom:false}).setView(point?[point.lat,point.lng]:[-12.0464,-77.0428],point?17:11);const tiles=L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors'}).addTo(pickupMap);tiles.on('tileerror',()=>$('map-feedback').textContent='El mapa puede tardar en cargar. Revisa tu conexión.');tiles.on('load',()=>$('map-feedback').textContent='');pickupMap.on('click',e=>placePickup({lat:e.latlng.lat,lng:e.latlng.lng},true));}pickupMap.invalidateSize();if(point){placePickup(point);pickupMap.setView([point.lat,point.lng],Math.max(17,pickupMap.getZoom()));}else{if(pickupMarker)pickupMarker.remove();pickupMarker=null;updatePickupLink(null);pickupMap.setView([-12.0464,-77.0428],11);}$('map-feedback').textContent=point?'':'Selecciona la ubicación en el mapa o usa el GPS.';}
for(const name of ['lat','lng'])$('location-form').elements[name].addEventListener('change',renderPickupMap);
function fillForm(form,values){for(const [k,v] of Object.entries(values)){const x=form.elements.namedItem(k);if(x)x.value=v??'';}}
function renderPayoutSummary(p){const box=$('merchant-payout-summary');box.replaceChildren(...[['Banco','bank_name'],['Titular','bank_holder'],['CCI','cci'],['Yape','yape_number'],['Plin','plin_number']].map(([label,k])=>el('p',label+': '+(p?.[k]?(['cci','yape_number','plin_number'].includes(k)?'•••• '+String(p[k]).slice(-4):p[k]):'No registrado'))));}
$('edit-merchant-payout').onclick=()=>$('merchant-payout-dialog').showModal();$('close-merchant-payout').onclick=()=>$('merchant-payout-dialog').close();
function bankFields(){const form=$('payout-form'),v=form.elements.bank.value;$('other-bank').hidden=v!=='other';$('bank-fields').hidden=!v;form.elements.bank_other.required=v==='other';form.elements.cci.required=!!v;form.elements.holder.required=!!v;for(const k of ['bank_other','cci','holder'])form.elements[k].disabled=k==='bank_other'?v!=='other':!v;}
$('payout-form').elements.bank.onchange=bankFields;
function mixedFields(){$('mixed-window').hidden=$('delivery-form').elements.delivery.value!=='mixed';}
$('delivery-form').querySelectorAll('input[name=delivery]').forEach(x=>x.onchange=mixedFields);
function summaryRow(k,v){const n=el('div');n.className='pe-data-row';n.append(el('span',k),el('strong',v||'Sin configurar'));return n;}
function settingSummaries(){if(!store)return;$('summary-location').replaceChildren(summaryRow('Dirección',store.public_address||'Pendiente'),summaryRow('Distrito',store.public_address?store.district:'Pendiente'),summaryRow('Punto de recojo',store.pickup_lat!=null&&store.pickup_lng!=null?'Configurado':'Pendiente'));$('summary-hours').replaceChildren(...(store.service_week?['Lunes','Martes','Miércoles','Jueves','Viernes','Sábado','Domingo'].map((d,i)=>summaryRow(d,store.service_week[i]?.length?store.service_week[i].join(' · ').replace('24h','24 horas'):'Cerrado')):[summaryRow('Horario','Apertura manual')]));$('summary-delivery').replaceChildren(summaryRow('Modalidad',({own:'Delivery propio',platform:'Pacha Eats',mixed:'Mixto'})[store.delivery_mode]||'Sin configurar'));}
for(const k of ['location','hours','delivery']){$('edit-'+k).onclick=()=>{$('dialog-'+k).showModal();if(k==='location')setTimeout(()=>renderPickupMap(),50);};$('close-'+k).onclick=()=>{$('dialog-'+k).close();renderSettings();};}
async function renderSettings(){settingSummaries();const bid=store.id,lf=$('location-form'),df=$('delivery-form'),pf=$('payout-form');fillForm(lf,{address:store.public_address,lat:store.pickup_lat,lng:store.pickup_lng});pickupController.set({department:store.department,province:store.province,district:store.public_address?store.district:''});$('gps-status').textContent='';if($('dialog-location').open)renderPickupMap();buildHours(store.service_week);df.reset();
 const services=checked(await db.rpc('pe_services_pilot',{p_id:bid}));
 if(store?.id!==bid)return;
 df.elements.send.checked=services.delivery;df.elements.collect.checked=services.pickup;
 const toggle=()=>{for(const x of df.querySelectorAll('[name=delivery]'))x.disabled=!df.elements.send.checked;};
 df.elements.send.onchange=toggle;toggle();
 $('summary-delivery').prepend(summaryRow('Servicios',[services.delivery?'Delivery':'',services.pickup?'Recojo en local':''].filter(Boolean).join(' · ')));
 if(store.delivery_mode!=='unconfigured')df.elements.delivery.value=store.delivery_mode;mixedFields();pf.reset();bankFields();$('edit-merchant-payout').disabled=true;$('merchant-payout-summary').textContent='Cargando datos…';$('payout-status').textContent='Cargando datos privados…';try{const p=checked(await db.from('pe_payout_accounts').select('bank_name,cci,bank_holder,yape_number,plin_number').eq('business_id',bid).maybeSingle());if(store?.id!==bid||$('tab-settings').hidden)return;renderPayoutSummary(p);$('edit-merchant-payout').disabled=false;if(p){const known=Array.from(pf.elements.bank.options).some(x=>x.value===p.bank_name);fillForm(pf,{bank:p.bank_name?(known?p.bank_name:'other'):'',bank_other:known?'':p.bank_name,cci:p.cci,holder:p.bank_holder,yape:p.yape_number,plin:p.plin_number});}bankFields();$('payout-status').textContent='';}catch{if(store?.id===bid)$('merchant-payout-summary').textContent='No se pudieron leer los datos de cobro.';}}
async function saveSetting(form,fn,message){if(busy||!store)return;const bid=store.id;busy=true;const submit=form.querySelector('button:not([type]),button[type=submit]');const feedback=form.querySelector('.save-feedback')||$('payout-status');const say=(t,state)=>{feedback.textContent=t;feedback.dataset.state=state;};if(submit)submit.disabled=true;say('Guardando…','pending');try{await fn(bid);say(message,'success');if(store?.id===bid){try{await load();if(form.closest('dialog')?.open)form.closest('dialog').close();status(message);}catch{say(message+' Recarga para actualizar el panel.','success');}}}catch(e){say('No se guardaron los cambios: '+e.message,'error');}finally{busy=false;if(submit)submit.disabled=false;}}
$('location-form').onsubmit=e=>{e.preventDefault();const form=e.currentTarget,f=new FormData(form);saveSetting(form,async bid=>{const a=String(f.get('lat')).trim(),b=String(f.get('lng')).trim();const point=mapCoordinates(a,b);if((a||b)&&!point)throw Error('Ingresa coordenadas válidas o deja ambas vacías.');const address=String(f.get('address')).trim();if(!address)throw Error('Ingresa la dirección.');const geo=pickupController.values();const saved=checked(await db.from('pe_businesses').update({public_address:address,...geo,pickup_lat:point?.lat??null,pickup_lng:point?.lng??null}).eq('id',bid).select('id,public_address,district,pickup_lat,pickup_lng').single());if(saved.public_address!==address||saved.district!==geo.district)throw Error('No se pudo confirmar la ubicación guardada.');renderPickupMap();},'✓ Ubicación guardada correctamente.');};
$('pickup-gps').onclick=async()=>{const bid=store?.id,button=$('pickup-gps'),message=$('gps-status');const active=()=>store?.id===bid&&$('dialog-location').open;const browserPosition=opts=>new Promise((resolve,reject)=>navigator.geolocation.getCurrentPosition(resolve,reject,opts));button.disabled=true;message.textContent='Obteniendo ubicación…';try{let p;const native=window.Capacitor?.isNativePlatform?.()&&window.Capacitor?.getPlatform?.()==='android';if(native){const plugin=window.Capacitor?.Plugins?.MerchantLocation;if(!plugin)throw Error('Actualiza la aplicación para utilizar el GPS.');p=await plugin.getCurrentPosition();}else{if(!navigator.geolocation)throw Error('Tu navegador no permite obtener la ubicación.');try{p=await browserPosition({enableHighAccuracy:true,timeout:15000,maximumAge:0});}catch(e){if(e.code===1)throw e;p=await browserPosition({enableHighAccuracy:false,timeout:15000,maximumAge:0});}}if(!active())return;const c=p.coords||p;if(!Number.isFinite(c.latitude)||!Number.isFinite(c.longitude))throw Error('Coordenadas no disponibles.');fillForm($('location-form'),{lat:c.latitude.toFixed(6),lng:c.longitude.toFixed(6)});renderPickupMap();message.textContent='Ubicación obtenida'+(Number.isFinite(c.accuracy)?' (precisión aproximada: '+Math.round(c.accuracy)+' m)':'')+'. Revisa el mapa y pulsa Guardar ubicación.';}catch(e){if(!active())return;message.textContent=(e.code===1?'Permite el acceso a la ubicación en los ajustes de la aplicación o navegador.':e.code===2||e.code===3?'No se pudo obtener señal GPS. Activa la ubicación e inténtalo de nuevo.':e.message||'No se pudo obtener la ubicación.')+' También puedes mover el marcador manualmente.';}finally{button.disabled=false;}};
$('hours-form').onsubmit=e=>{e.preventDefault();const form=e.currentTarget;saveSetting(form,async bid=>{const h=cloneWeek(weekDraft);if(!validWeek(h))throw Error('Revisa horas de apertura y cierre. No repitas franjas ni uses la misma hora de inicio y fin.');checked(await db.from('pe_businesses').update({service_week:h}).eq('id',bid).select('id').single());$('hours-note').textContent='Horario semanal configurado.';},'✓ Horario semanal guardado.');};
$('delivery-form').onsubmit=e=>{e.preventDefault();const form=e.currentTarget;saveSetting(form,async bid=>{const mode=form.elements.delivery.value;const send=form.elements.send.checked,collect=form.elements.collect.checked;if(!send&&!collect)throw Error('Marca al menos un servicio.');
 if(send&&!mode)throw Error('Elige la modalidad de delivery.');
 checked(await db.rpc('pe_services_pilot',{p_id:bid,p_delivery:send,p_pickup:collect,p_mode:mode||null}));},'✓ Servicios guardados.');};
$('payout-form').onsubmit=e=>{e.preventDefault();const form=e.currentTarget,f=new FormData(form);saveSetting(form,async bid=>{const val=k=>String(f.get(k)||'').trim()||null;const choice=val('bank'),bank=choice==='other'?val('bank_other'):choice;const payload={bank_name:bank,cci:bank?val('cci'):null,bank_holder:bank?val('holder'):null,yape_number:val('yape'),plin_number:val('plin')};if(choice&&(!bank||!payload.cci||!payload.bank_holder))throw Error('Completa banco, CCI y titular.');if(payload.cci&&!/^\d{20}$/.test(payload.cci))throw Error('CCI debe tener 20 dígitos.');for(const v of [payload.yape_number,payload.plin_number])if(v&&!/^9\d{8}$/.test(v))throw Error('Yape y Plin deben tener 9 dígitos.');const existing=checked(await db.from('pe_payout_accounts').select('business_id').eq('business_id',bid).maybeSingle());const q=existing?db.from('pe_payout_accounts').update(payload).eq('business_id',bid):db.from('pe_payout_accounts').insert({...payload,business_id:bid});const saved=await q.select('business_id').single();if(saved.error)throw Error('Solo el propietario autorizado puede guardar los datos de cobro.');$('payout-status').textContent='Datos de cobro guardados.';renderPayoutSummary(payload);$('merchant-payout-dialog').close();$('merchant-payout-feedback').textContent='Datos de cobro actualizados.';},'Datos de cobro guardados de forma privada.');};

try{const c=window.PE_CONFIG;if(c?.mode!=='supabase'||!window.supabase?.createClient)throw Error('Conexión no disponible.');db=window.supabase.createClient(c.supabaseUrl,c.supabasePublishableKey,{auth:{storageKey:'pe_merchant_auth_v1',persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}});window.PESocialAuth?.mount({form:$('login-form'),db,role:'merchant',status});window.PESocialAuth?.mount({form:$('register-form'),db,role:'merchant',status:t=>$('register-feedback').textContent=t});window.PELiveAlert?.start(db,'merchant');$('sign-in').disabled=false;}catch(err){status(err.message);return;}
async function restorePortal(){if(restoring)return;restoring=true;status('Cargando portal…');window.PEBusy?.show('Cargando portal…');try{const s=await db.auth.getSession();if(s.error)throw s.error;if(!s.data?.session){clear();status('');return;}await auth();}catch(err){$('dashboard').hidden=true;$('login').hidden=true;$('logout').hidden=false;$('retry-session').hidden=false;status('Sesión iniciada. No se pudo cargar el portal. Reintenta la conexión.');console.warn('Pacha Eats: error al cargar portal',err?.name,err?.message);}finally{restoring=false;document.body.classList.remove('merchant-restoring');window.PEBusy?.hide();}}
$('retry-session').onclick=async()=>{const button=$('retry-session');button.disabled=true;status('Cargando portal…');try{await restorePortal();}finally{button.disabled=false;}};
$('login-form').onsubmit=async e=>{e.preventDefault();const form=e.currentTarget;const f=new FormData(form),button=$('sign-in');button.disabled=true;status('Verificando acceso…');try{const {error}=await db.auth.signInWithPassword({email:String(f.get('email')).trim(),password:String(f.get('password'))});if(error){status(error.code==='invalid_credentials'?'Correo o contraseña incorrectos.':error.code==='email_not_confirmed'?'Confirma tu correo antes de iniciar sesión.':'No se pudo autenticar. Revisa tu conexión o inténtalo nuevamente.');return;}form.reset();await restorePortal();}catch(err){status('No se pudo conectar con el servicio de acceso. Reintenta.');console.warn('Pacha Eats: autenticación',err?.name);}finally{button.disabled=false;}};
$('logout').onclick=async()=>{try{try{await db.rpc('pe_push_device_qa',{p_disable:true});}catch{}try{await window.Capacitor?.Plugins?.PushNotifications?.unregister?.();}catch{}checked(await db.auth.signOut({scope:'local'}));clear();status('Sesión cerrada.');}catch{status('No se pudo cerrar sesión.');}};
(async()=>{const button=$('sign-in');button.disabled=true;try{await window.PESocialAuth?.complete(db,status);const {data,error}=await db.auth.getSession();if(error)throw error;if(data?.session)await restorePortal();else{clear();status('');}}catch{$('dashboard').hidden=true;$('login').hidden=true;$('retry-session').hidden=false;status('No se pudo verificar la sesión. Comprueba tu conexión y reintenta.');}finally{button.disabled=false;document.body.classList.remove('merchant-restoring');window.PEBusy?.hide();}})();
})();
