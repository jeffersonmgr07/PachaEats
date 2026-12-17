(function(root){'use strict';
const terminal=['delivered','rejected','cancelled'];
function greeting(name,date=new Date()){
 const hour=Number(new Intl.DateTimeFormat('en-GB',{timeZone:'America/Lima',hour:'2-digit',hourCycle:'h23'}).format(date));
 const first=String(name||'').trim().split(/[\s._@-]/)[0];const who=first?first[0].toLocaleUpperCase('es')+first.slice(1):'';
 return '¡'+(hour<12?'Buen día':hour<19?'Buenas tardes':'Buenas noches')+(who?', '+who:'')+'!';
}
function firstFilter(total,pending){return pending>0?'open':'all';}
if(typeof module!=='undefined'&&module.exports){module.exports={greeting,firstFilter,terminal};return;}
const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n;};
const money=n=>'S/ '+(Number(n||0)/100).toFixed(2);
const date=v=>new Date(v).toLocaleString('es-PE',{timeZone:'America/Lima',dateStyle:'short',timeStyle:'short'});
async function insight(db,section,opts={}){const r=await db.rpc('pe_admin_insights_qa',{p_section:section,p_id:opts.id??null,p_filter:opts.filter||'all',p_kind:opts.kind||'all',p_offset:opts.offset||0,p_limit:opts.limit||50});if(r.error)throw r.error;return r.data;}
function selectStyle(select){
 if(select.dataset.peStyled)return;select.dataset.peStyled='1';const control=el('details',undefined,'pe-select'),summary=el('summary'),list=el('div',undefined,'pe-select-options');summary.setAttribute('aria-label',select.getAttribute('aria-label')||select.closest('label')?.firstChild?.textContent?.trim()||'Seleccionar');control.append(summary,list);select.after(control);select.hidden=true;
 function refresh(){summary.textContent=select.selectedOptions[0]?.textContent||'Seleccionar';list.replaceChildren(...Array.from(select.options).map(o=>{const b=el('button',o.textContent);b.type='button';b.dataset.selected=String(o.selected);b.disabled=o.disabled;b.onclick=e=>{e.preventDefault();select.value=o.value;control.open=false;refresh();select.dispatchEvent(new Event('change',{bubbles:true}));summary.focus();};return b;}));}
 select.addEventListener('change',refresh);new MutationObserver(refresh).observe(select,{childList:true,subtree:true,attributes:true});control.addEventListener('toggle',()=>{if(control.open)refresh();});control.addEventListener('keydown',e=>{if(e.key==='Escape'){e.preventDefault();control.open=false;summary.focus();}});document.addEventListener('pointerdown',e=>{if(!control.contains(e.target))control.open=false;});refresh();
}
function mount(){document.querySelectorAll('main select').forEach(selectStyle);}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',mount);else mount();
function pagination(host,total,offset,limit,onChange){
 host.replaceChildren();if(total<=limit)return;
 const b=(label,next,disabled)=>{const a=el('button',label);a.type='button';a.disabled=disabled;a.onclick=()=>onChange(next);return a;};
 host.append(b('Anterior',Math.max(0,offset-limit),offset===0),el('small',(offset+1)+'–'+Math.min(offset+limit,total)+' de '+total),b('Siguiente',offset+limit,offset+limit>=total));
}
function orderCard(o,kind,mode){const a=el('article'),head=el('div',undefined,'order-head');head.append(el('h2',o.code||('PE-'+String(o.id).slice(0,8).toUpperCase())),el('span',root.PEOrders?.labels?.[o.status]||o.status,'order-status '+o.status));a.append(head,el('p',kind==='merchant'?(o.customer_name||'Cliente'):o.business_name),el('small',date(o.created_at)));const items=el('details');items.append(el('summary','Ver productos'));for(const i of o.items||[])items.append(el('p',i.qty+' × '+i.name+(i.options?.length?' · '+i.options.map(x=>x.label).join(', '):'')));a.append(items);const amount=mode==='gross'?(o.ledger_gross??(kind==='rider'?o.delivery_cents:o.subtotal_cents)):kind==='merchant'?o.subtotal_cents:kind==='rider'?o.delivery_cents:o.subtotal_cents+o.delivery_cents;a.append(el('strong',money(amount)));return a;}
root.PEAdminUI=Object.freeze({greeting,firstFilter,insight,pagination,selectStyle,orderCard,money,date,el});
})(typeof window==='undefined'?globalThis:window);
