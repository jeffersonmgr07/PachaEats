(function(){
 'use strict';
 const labels={review:'En revisión',closed:'Semana cerrada',open:'Semana en curso'};
 const reasons={legacy:'Registro histórico sin comprobante verificado',linked:'Liquidación anterior vinculada',payment:'Comprobar cobro e importe',recipient:'Confirmar beneficiario',amount:'Revisar importes o periodo'};
 const money=n=>Number.isSafeInteger(n)?'S/ '+(n/100).toFixed(2):'Por verificar';
 const date=s=>s.split('-').reverse().join('/');
 const totals=rows=>rows.reduce((a,r)=>{
  if(r.state==='review')a.review+=r.services;
  else if(r.state==='closed')a.closed+=r.net_cents;
  else if(r.state==='open')a.open+=r.net_cents;
  return a;
 },{review:0,closed:0,open:0});
 const csvCell=v=>'"'+String(v??'').replace(/^[\s]*[=+@-]/,"'$&").replaceAll('"','""')+'"';
 function csv(rows){
  const header=['Semana','Inicio','Fin','Beneficiario','Tipo','Estado','Pedido','Bruto (céntimos)','Comisión (céntimos)','IGV (céntimos)','Neto (céntimos)','Revisión'];
  return [header,...rows.flatMap(r=>r.detail.map(d=>[r.week,r.start,r.end,r.name,r.kind==='merchant'?'Comercio':'Repartidor',labels[r.state],d.code,d.gross_cents,d.commission_cents,d.igv_cents,d.net_cents,reasons[d.reason]||'']))].map(line=>line.map(csvCell).join(',')).join('\r\n');
 }
 if(typeof module!=='undefined'&&module.exports){module.exports={totals,csv,money};return;}
 const $=id=>document.getElementById(id),db=PEBackend.client();
 const el=(tag,value,cls)=>{const n=document.createElement(tag);if(value!=null)n.textContent=value;if(cls)n.className=cls;return n;};
 let groups=[],shown=[],busy=false;
 function amounts(r){
  const table=el('dl');
  for(const [name,key] of [['Bruto','gross'],['Comisión','commission'],['IGV','igv'],['Neto','net']])table.append(el('dt',name),el('dd',money(r[key+'_cents'])));
  return table;
 }
 function card(r){
  const a=el('article',null,'weekly');
  a.append(el('span',labels[r.state],'flag '+r.state),el('h3',r.name||'Beneficiario por verificar'),el('p',(r.kind==='merchant'?'Comercio':'Repartidor')+' · '+r.week+' · '+r.services+' servicios'),el('small',date(r.start)+' – '+date(r.end)),amounts(r));
  if(r.state!=='review')a.append(el('small','Fecha prevista de pago · '+date(r.scheduled)));
  const detail=el('details');detail.append(el('summary','Ver desglose'));
  for(const line of r.detail){
   const item=el('section');item.append(el('strong',line.code));
   if(line.reason)item.append(el('p',reasons[line.reason]||'Revisar servicio'));
   item.append(amounts(line));detail.append(item);
  }
  a.append(detail);return a;
 }
 function render(){
  const state=$('settlement-filter').value,kind=$('settlement-kind').value;
  shown=groups.filter(r=>(state==='all'||r.state===state)&&(kind==='all'||kind===r.kind));
  const t=totals(shown);
  $('finance-totals').replaceChildren(...[['Servicios en revisión',t.review],['Neto de semanas cerradas',money(t.closed)],['Neto en curso',money(t.open)]].map(([k,v])=>{const a=el('article');a.append(el('small',k),el('strong',v));return a;}));
  $('finance-rows').replaceChildren(...(shown.length?shown.map(card):[el('p','No hay servicios para estos filtros.')]));
  $('export-settlements').disabled=!shown.length;
 }
 async function load(older=false){
  if(busy)return;
  busy=true;$('reload').disabled=true;$('finance-feedback').textContent='Consultando…';
  try{
   const {data,error}=await db.rpc('pe_admin_weekly_review',{p_before:older?groups.at(-1)?.start:null});
   if(error||!Array.isArray(data))throw Error();
   groups=older?groups.concat(data):data;
   $('earlier').hidden=new Set(data.map(x=>x.start)).size<12;
   render();$('finance-content').hidden=false;$('finance-feedback').textContent='';
  }catch{
   groups=[];shown=[];$('finance-content').hidden=true;$('finance-rows').replaceChildren();$('finance-totals').replaceChildren();
   $('finance-feedback').textContent='No se pudo consultar la conciliación. Verifica tu sesión y vuelve a intentar.';
  }finally{busy=false;$('reload').disabled=false;}
 }
 $('settlement-kind').onchange=$('settlement-filter').onchange=render;
 $('reload').onclick=()=>load();$('earlier').onclick=()=>load(true);
 $('export-settlements').onclick=()=>{
  if(!shown.length||busy)return;
  const a=el('a'),url=URL.createObjectURL(new Blob(['\uFEFF'+csv(shown)],{type:'text/csv;charset=utf-8'}));
  a.href=url;a.download='pacha-eats-conciliacion.csv';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);
 };
 load();
})();
