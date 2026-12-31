(function(root){
'use strict';
if(root.PESelect)return;
let current=null,serial=0;
const records=new Map();
function node(tag,cls,text){const n=document.createElement(tag);if(cls)n.className=cls;if(text!==undefined)n.textContent=text;return n;}
const title=s=>s.getAttribute('aria-label')||s.labels?.[0]?.firstChild?.textContent?.trim()||'Seleccionar';
function sync(r){const {select,button,wrap}=r;const option=select.selectedOptions[0];const next=option?.textContent||'Seleccionar';if(button.textContent!==next)button.textContent=next;if(button.disabled!==select.disabled)button.disabled=select.disabled;if(wrap.hidden!==select.hidden)wrap.hidden=select.hidden;if((select.disabled||select.hidden)&&current===r)close();}
function close(){if(!current)return;const r=current;current=null;r.button.setAttribute('aria-expanded','false');r.panel?.remove();r.panel=null;}
function position(r){
 const a=r.button.getBoundingClientRect(),panel=r.panel;if(!panel)return;
 const w=Math.min(Math.max(a.width,180),innerWidth-20),top=Math.max(10,Math.min(a.top,innerHeight-10)),bottom=Math.max(10,Math.min(a.bottom,innerHeight-10)),below=innerHeight-bottom-12,above=top-12;
 panel.style.width=w+'px';panel.style.left=Math.max(10,Math.min(a.left,innerWidth-w-10))+'px';panel.style.maxHeight=Math.max(90,Math.min(280,Math.max(below,above)))+'px';
 if(below>=above){panel.style.top=bottom+5+'px';panel.style.bottom='auto';}else{panel.style.bottom=innerHeight-top+5+'px';panel.style.top='auto';}
}
function open(r){
 if(current===r){close();return;}close();sync(r);if(r.button.disabled)return;current=r;r.button.setAttribute('aria-expanded','true');
 const panel=node('div','pe-pacha-select-panel');panel.id=r.button.getAttribute('aria-controls');panel.setAttribute('role','listbox');panel.setAttribute('aria-label',title(r.select));r.panel=panel;
 const opts=Array.from(r.select.options);opts.forEach((o,i)=>{const b=node('button','pe-pacha-option',o.textContent);b.type='button';b.disabled=o.disabled||o.parentElement?.disabled===true;b.setAttribute('role','option');b.setAttribute('aria-selected',String(o.selected));b.onclick=e=>{e.preventDefault();r.select.selectedIndex=i;close();sync(r);r.select.dispatchEvent(new Event('input',{bubbles:true}));r.select.dispatchEvent(new Event('change',{bubbles:true}));scan();r.button.focus({preventScroll:true});};panel.append(b);});
 if(opts.length>18){const search=node('input','pe-pacha-search');search.type='search';search.placeholder=/country/.test(r.select.name||r.select.id)?'Buscar país o código':'Buscar opción';search.setAttribute('aria-label','Buscar opción');search.addEventListener('input',()=>{const q=search.value.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();for(const b of panel.querySelectorAll('[role=option]'))b.hidden=!b.textContent.normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().includes(q);});panel.prepend(search);}
 const host=r.select.closest('dialog[open]')||document.body;host.append(panel);position(r);
 if(opts.length>18){panel.querySelector('input').focus({preventScroll:true});return;}const selected=panel.querySelector('[aria-selected=true]:not(:disabled)')||panel.querySelector('[role=option]:not(:disabled)');selected?.focus({preventScroll:true});if(selected){const a=selected.getBoundingClientRect(),b=panel.getBoundingClientRect();if(a.bottom>b.bottom)panel.scrollTop+=a.bottom-b.bottom;else if(a.top<b.top)panel.scrollTop-=b.top-a.top;}
}
function mount(select){
 if(select.closest('[data-pe-native-controls],.kr-embedded')||records.has(select)||select.multiple||select.size>1||select.dataset.peNoStyle)return;
 const wrap=node('span','pe-pacha-select'),button=node('button','pe-pacha-select-button');button.type='button';button.setAttribute('aria-label',title(select));button.setAttribute('aria-expanded','false');button.setAttribute('aria-haspopup','listbox');button.setAttribute('aria-controls','pe-select-list-'+(++serial));wrap.append(button);select.after(wrap);select.classList.add('pe-pacha-native');select.tabIndex=-1;select.setAttribute('aria-hidden','true');select.dataset.peStyled='1';
 const r={select,wrap,button,panel:null};records.set(select,r);button.onclick=e=>{e.preventDefault();open(r);};button.onkeydown=e=>{if(['ArrowDown','ArrowUp'].includes(e.key)){e.preventDefault();open(r);}};
 select.addEventListener('change',()=>sync(r));select.addEventListener('invalid',()=>{button.focus();button.setAttribute('aria-invalid','true');});select.addEventListener('change',()=>button.removeAttribute('aria-invalid'));sync(r);
}
function scan(){document.querySelectorAll('select').forEach(mount);for(const [s,r] of records){if(!s.isConnected){if(current===r)close();r.wrap.remove();records.delete(s);}else sync(r);}}
document.addEventListener('pointerdown',e=>{if(current&&!current.wrap.contains(e.target)&&!current.panel?.contains(e.target))close();});
document.addEventListener('keydown',e=>{if(!current)return;const r=current;if(e.key==='Escape'){e.preventDefault();e.stopPropagation();close();r.button.focus();}else if(['ArrowDown','ArrowUp','Home','End'].includes(e.key)&&r.panel.contains(document.activeElement)){e.preventDefault();const a=[...r.panel.querySelectorAll('[role=option]:not(:disabled):not([hidden])')];if(!a.length)return;const i=a.indexOf(document.activeElement);a[e.key==='Home'?0:e.key==='End'?a.length-1:(i+(e.key==='ArrowDown'?1:-1)+a.length)%a.length]?.focus();}else if(e.key==='Tab'){close();}});
document.addEventListener('scroll',e=>{if(current&&!current.panel?.contains(e.target)&&e.target!==current.panel)position(current);},true);window.addEventListener('resize',()=>{if(current)position(current)});
document.addEventListener('reset',()=>setTimeout(scan,0));let queued=false;
function schedule(){if(queued)return;queued=true;requestAnimationFrame(()=>{queued=false;scan();});}
function init(){scan();new MutationObserver(schedule).observe(document.body,{childList:true,subtree:true,attributes:true,attributeFilter:['disabled','hidden','selected']});setInterval(()=>{if(!document.hidden)scan();},600);}
root.PESelect={mount,scan};
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();
})(window);

(function(){
 'use strict';
 function make(tag,cls,txt){const e=document.createElement(tag);e.className=cls;if(txt)e.textContent=txt;return e;}
 function modal(title){
  const d=make('dialog','pe-sheet');const h=make('h2','',title);d.setAttribute('aria-label',title);d.append(h);
  document.body.append(d);d.addEventListener('close',()=>d.remove(),{once:true});return d;
 }
 function action(label,fn,cls=''){const b=make('button',cls,label);b.type='button';b.onclick=fn;return b;}
 window.PEConfirmEmail=email=>{
  const d=modal('Revisa tu correo');
  d.prepend(make('strong','pe-brand','Pacha Eats'));
  d.append(make('p','','Busca el mensaje de confirmación en'),make('b','pe-address',email),
   make('p','','Abre el enlace y vuelve a la app para iniciar sesión. Si no lo encuentras, revisa la carpeta de spam.'),
   action('Entendido',()=>d.close(),'pe-primary'));
  d.showModal();
 };
 const pad=n=>String(n).padStart(2,'0');
 function picker(input,sync){
  const date=input.type==='date',d=modal(date?'Selecciona una fecha':'Selecciona la hora');
  const head=make('div','pe-picker-head'),grid=make('div','pe-calendar'),foot=make('div','pe-picker-actions');
  function set(v){input.value=v;sync();d.close();for(const type of ['input','change'])input.dispatchEvent(new Event(type,{bubbles:true}));}
  function select(label,items,value){
   const s=make('select','');s.setAttribute('aria-label',label);
   for(const [v,t] of items)s.add(new Option(t,v));s.value=value;head.append(s);return s;
  }
  d.append(head,grid,foot);foot.append(action('Cancelar',()=>d.close()));
  if(!input.required)foot.append(action('Borrar',()=>set('')));
  if(date){
   const now=new Date(),lo=input.min||'1900-01-01',hi=input.max||'2100-12-31';
   const today=[now.getFullYear(),pad(now.getMonth()+1),pad(now.getDate())].join('-');
   let chosen=input.value||[lo,today,hi].sort()[1];
   const mm=select('Mes',Array.from({length:12},(_,i)=>[pad(i+1),new Date(2020,i,1).toLocaleDateString('es-PE',{month:'long'})]),chosen.slice(5,7));
   const years=[];for(let y=Number(hi.slice(0,4));y>=Number(lo.slice(0,4));y--)years.push([y,String(y)]);
   const yy=select('Año',years,chosen.slice(0,4));
   function render(){
    grid.replaceChildren();for(const l of 'LMXJVSD')grid.append(make('small','',l));
    const offset=(new Date(+yy.value,+mm.value-1,1).getDay()+6)%7;
    for(let i=0;i<offset;i++)grid.append(make('span',''));
    const count=new Date(+yy.value,+mm.value,0).getDate();
    for(let i=1;i<=count;i++){
     const v=yy.value+'-'+mm.value+'-'+pad(i),b=action(String(i),()=>set(v),v===chosen?'pe-primary':'');
     b.disabled=v<lo||v>hi;b.setAttribute('aria-label',v);grid.append(b);
    }
   }
   yy.onchange=mm.onchange=render;render();
  }else{
   const [h,m]=(input.value||'09:00').split(':'),items=n=>Array.from({length:n},(_,i)=>[pad(i),pad(i)]);
   const hours=select('Hora',items(24),h);head.append(make('b','',':'));const mins=select('Minutos',items(60),m);
   foot.append(action('Aceptar',()=>set(hours.value+':'+mins.value),'pe-primary'));
  }
  d.showModal();window.PESelect.scan();
 }
 const mounted=new Map();
 function refresh(){
  for(const [i,b] of mounted)if(!i.isConnected){b.remove();mounted.delete(i);}
  for(const i of document.querySelectorAll('input[type=date],input[type=time]')){
   if(i.closest('[data-pe-native-controls],.kr-embedded'))continue;
   let b=mounted.get(i);
   function sync(){
    const label=i.value?(i.type==='date'?i.value.split('-').reverse().join('/'):i.value):i.type==='date'?'Elegir fecha':'Elegir hora';
    if(b.textContent!==label)b.textContent=label;
    if(b.disabled!==i.disabled)b.disabled=i.disabled;
    if(b.hidden!==i.hidden)b.hidden=i.hidden;
   }
   if(!b){
    b=action('',()=>picker(i,sync),'pe-pacha-select-button pe-picker-trigger');
    b.setAttribute('aria-label',i.getAttribute('aria-label')||i.labels?.[0]?.firstChild?.textContent||i.name);
    i.classList.add('pe-date-original');i.tabIndex=-1;i.after(b);i.onclick=e=>{e.preventDefault();b.click();};
    i.addEventListener('invalid',()=>{b.focus();b.setAttribute('aria-invalid','true');});
    i.addEventListener('input',()=>{b.removeAttribute('aria-invalid');sync();});mounted.set(i,b);
   }sync();
  }
 }
 function init(){refresh();new MutationObserver(refresh).observe(document.body,{subtree:true,childList:true});setInterval(()=>{if(!document.hidden)refresh();},700);}
 if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();
})();
