(function(root){
'use strict';
const data=typeof module!=='undefined'&&module.exports?require('./merchant-registration-data.js'):root.PEMerchantRegistrationData;
const locations=data.locations, countries=data.countries, names=new Map(locations), normalize=s=>String(s||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
const categories=['Restaurante','Farmacia','Botica','Mercado','Bodega','Minimarket','Comida rápida','Alitas','Hamburguesas','Pizzas','Chifa','Pollería','Cevichería','Comida criolla','Parrillas','Comida internacional','Cafetería y postres','Panadería y pastelería','Comida saludable','Otro'];
const choices=(level,parent='')=>locations.filter(([code])=>code.length===level&&code.startsWith(parent)).sort((a,b)=>a[1].localeCompare(b[1],'es'));
function findCode(level,parent,name){return choices(level,parent).find(x=>normalize(x[1])===normalize(name))?.[0]||'';}
function documentTypes(type){return type==='company'?['RUC']:['DNI','RUC'];}
function validDocument(type,doc,number){return documentTypes(type).includes(doc)&&(/^[0-9]{8}$/.test(number)&&doc==='DNI'||/^[0-9]{11}$/.test(number)&&doc==='RUC');}
function internationalPhone(iso,value){const dial=countries.find(c=>c[0]===iso)?.[2],number=String(value||'').replace(/[\s()-]/g,'');const formatted='+'+dial+number;return dial&&/^[0-9]{5,14}$/.test(number)&&/^\+[1-9][0-9]{6,14}$/.test(formatted)?formatted:null;}
function payload(values){
  const v={...values};
  if(!['natural','company'].includes(v.registration_type)||!validDocument(v.registration_type,v.document_type,v.document_number))throw Error('Revisa el documento: DNI de 8 dígitos o RUC de 11 dígitos.');
  if(!internationalPhone(v.phone_country,v.phone))throw Error('Revisa el código de país y el número de WhatsApp.');
  if(v.fiscal_country==='PE'&&(!names.has(v.fiscal_ubigeo)||v.fiscal_ubigeo.length!==6||!/^\d{2}$/.test(v.fiscal_department_code||'')||!/^\d{4}$/.test(v.fiscal_province_code||'')||!v.fiscal_ubigeo.startsWith(v.fiscal_province_code)||!v.fiscal_province_code.startsWith(v.fiscal_department_code)))throw Error('Selecciona departamento, provincia y distrito.');
  delete v.fiscal_department_code;delete v.fiscal_province_code;
  return v;
}
if(typeof module!=='undefined'&&module.exports){module.exports={choices,findCode,documentTypes,validDocument,internationalPhone,payload,categories,countries};return;}
function setOptions(select,items,value,placeholder='Selecciona una opción'){
  select.replaceChildren(new Option(placeholder,''));
  items.forEach(([code,label])=>select.add(new Option(label,code)));
  select.value=items.some(x=>x[0]===value)?value:'';
}
function cascade(dept,prov,dist,defaultDept='15',defaultProv='1501',defaultDist=''){
  const provinces=(value='')=>{setOptions(prov,dept.value?choices(4,dept.value):[],value,'Selecciona una provincia');prov.disabled=!dept.value;};
  const districts=(value='')=>{setOptions(dist,prov.value?choices(6,prov.value):[],value,'Selecciona un distrito');dist.disabled=!prov.value;};
  setOptions(dept,choices(2),defaultDept,'Selecciona un departamento');provinces(defaultProv);districts(defaultDist);
  dept.onchange=()=>{provinces();districts();};prov.onchange=()=>districts();
  return {set(d,p,t){dept.value=d;provinces(p);districts(t);}};
}
function mount(form){
  const f=form.elements, fiscal=form.querySelector('[data-fiscal-peru]'),foreign=form.querySelector('[data-fiscal-foreign]'),legal=form.querySelector('[data-company-name]'),docLabel=form.querySelector('[data-doc-label]');
  const geo=cascade(f.fiscal_department_code,f.fiscal_province_code,f.fiscal_ubigeo);
  setOptions(f.fiscal_country,countries.map(c=>[c[0],c[1]]),'PE','Selecciona un país');
  setOptions(f.phone_country,countries.filter(c=>c[2]).map(c=>[c[0],'+'+c[2]+' · '+c[1]]),'PE','Código de país');
  setOptions(f.category,categories.map(c=>[c,c]),'','Selecciona el rubro');
  function doc(){
    const company=f.registration_type.value==='company',types=documentTypes(f.registration_type.value),selected=types[0];
    setOptions(f.document_type,types.map(x=>[x,x]),selected);
    f.document_type.querySelector('option[value=""]').disabled=true;
    legal.hidden=!company;f.legal_name.disabled=!company;f.legal_name.required=company;
    updateDocNumber(selected);
  }
  function updateDocNumber(selected){
    const n=selected==='DNI'?8:11;f.document_number.removeAttribute('minlength');f.document_number.maxLength=n;f.document_number.minLength=n;f.document_number.pattern='[0-9]{'+n+'}';f.document_number.placeholder=n+' dígitos';docLabel.textContent='Número de '+selected;
  }
  function country(){
    const peru=f.fiscal_country.value==='PE';fiscal.hidden=!peru;foreign.hidden=peru;
    for(const name of ['fiscal_department_code','fiscal_province_code','fiscal_ubigeo']){const field=f[name];field.required=peru;field.disabled=!peru||(name==='fiscal_province_code'&&!f.fiscal_department_code.value)||(name==='fiscal_ubigeo'&&!f.fiscal_province_code.value);}
    for(const name of ['foreign_region','foreign_city','foreign_district']){f[name].disabled=peru;f[name].required=!peru&&name!=='foreign_district';}
  }
  f.registration_type.onchange=()=>{f.document_number.value='';f.document_type.value='';doc();};
  f.document_type.onchange=e=>{f.document_number.value='';updateDocNumber(e.target.value);};
  f.fiscal_country.onchange=country;doc();country();
  return {reset(){form.reset();f.registration_type.value='natural';f.document_type.value='';f.document_number.value='';f.category.value='';f.fiscal_country.value='PE';f.phone_country.value='PE';geo.set('15','1501','');doc();country();}};
}
// Pickup country remains Peru; values are codes in the form and canonical names in the public record.
function mountPickup(form){
  const {department,province,district}=form.elements;
  const geo=cascade(department,province,district);
  return {set(data){const d=findCode(2,'',data.department||'Lima')||'15',p=findCode(4,d,data.province||'Lima'),t=findCode(6,p,data.district);geo.set(d,p,t);},values(){const d=department.value,p=province.value,t=district.value;if(!d||!p||!t||!p.startsWith(d)||!t.startsWith(p)||!names.has(t))throw Error('Selecciona la ubicación completa del establecimiento.');return {department:names.get(d),province:names.get(p),district:names.get(t)};}};
}
root.PEMerchantRegistration=Object.freeze({mount,mountPickup,payload,choices,documentTypes,internationalPhone});
})(typeof window!=='undefined'?window:globalThis);
