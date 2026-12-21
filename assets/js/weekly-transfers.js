(()=>{
'use strict';
const db=PEBackend.client(),admin=document.body.dataset.finance==='admin';
const el=(tag,value)=>{const n=document.createElement(tag);if(value!=null)n.textContent=value;return n;};
const money=n=>'S/ '+(n/100).toFixed(2);
const rpc=async(name,args)=>{const r=await db.rpc(name,args);if(r.error)throw Error();return r.data;};
const section=el('section'),title=el('h2','Liquidaciones semanales'),rows=el('div'),refresh=el('button','Actualizar liquidaciones'),status=el('p');
status.role='status';rows.className='finance-list';refresh.className='pe-compact';
section.append(title,refresh,status,rows);
document.querySelector('main').prepend(section);
const info=x=>['Bruto '+money(x.gross_cents),'Comisión '+money(x.commission_cents),'IGV '+money(x.igv_cents),'Neto '+money(x.net_cents)].join(' · ');
function render(x){
 const a=el('article'),details=el('details'),msg=el('p'),args={p_batch:x.id};
 msg.role='status';a.className='weekly pe-finance-card';
 a.append(el('h3',x.name||'Beneficiario'),el('strong',({paid:'Pagada',pending:'Pendiente de pago',review:'En revisión'})[x.state]+' · '+money(x.net_cents)),el('p',x.week+' · '+x.start+' al '+x.end),el('small','Código '+x.id),el('p',x.paid_at?'Registro de pago del '+new Date(x.paid_at).toLocaleString('es-PE',{timeZone:'America/Lima'}):'Pago previsto el '+x.scheduled),el('p',info(x)));
 details.append(el('summary','Ver desglose'));
 for(const line of x.detail)details.append(el('p',line.code+' · '+info(line)));
 a.append(details,msg);
 if(x.paid_at){
  const button=el('button','Ver comprobante'),img=el('img');img.alt='Comprobante de transferencia';img.hidden=true;img.style.maxWidth='100%';
  button.onclick=async()=>{
   if(!img.hidden){img.hidden=true;img.removeAttribute('src');button.textContent='Ver comprobante';return;}
   button.disabled=true;
   try{const data=await rpc('pe_transfer_receipt',args);if(!data)throw Error();
    img.src='data:image/'+(data.startsWith('/9j/')?'jpeg':'png')+';base64,'+data;
    img.hidden=false;button.textContent='Ocultar comprobante';
   }catch{msg.textContent='No se pudo abrir el comprobante.';}finally{button.disabled=false;}
  };
  a.append(button,img);
 }else if(admin&&x.state==='pending'){
  const open=el('button','Registrar pago');a.append(open);
  open.onclick=async()=>{
   open.disabled=true;
   try{
    const dest=await rpc('pe_transfer_destination',args);
    if(!dest||!(dest.cci||dest.yape||dest.plin)){msg.textContent='Falta registrar una cuenta de destino.';open.disabled=false;return;}
    const form=el('form'),op=el('input'),proof=el('input'),confirm=el('input'),submit=el('button','Confirmar pago'),cancel=el('button','Cerrar');
    cancel.type='button';cancel.onclick=()=>{form.remove();open.disabled=false;};
    op.required=proof.required=confirm.required=true;op.pattern='[a-zA-Z0-9\\-]{5,64}';op.autocomplete='off';
    proof.type='file';proof.accept='image/png,image/jpeg';confirm.type='checkbox';
    form.append(el('p',[dest.bank,dest.holder,dest.cci&&'CCI '+dest.cci,dest.yape&&'Yape '+dest.yape,dest.plin&&'Plin '+dest.plin].filter(Boolean).join(' · ')));
    for(const [label,input] of [['Número de operación',op],['Adjuntar comprobante PNG o JPG de hasta 1 MB',proof],['Ya transferí '+money(x.net_cents)+' a este beneficiario fuera de Pacha Eats',confirm]]){
     const l=el('label',label);l.append(input);form.append(l);
    }
    form.append(submit,cancel);a.append(form);
    form.onsubmit=async e=>{
     e.preventDefault();if(submit.disabled)return;
     const file=proof.files[0];if(!file||file.size>1048576||!['image/png','image/jpeg'].includes(file.type)){msg.textContent='Verifica la imagen y su tamaño.';return;}
     submit.disabled=cancel.disabled=true;
     try{
      const raw=await new Promise((resolve,reject)=>{const r=new FileReader();r.onload=()=>resolve(r.result.split(',')[1]);r.onerror=reject;r.readAsDataURL(file);});
      const result=await rpc('pe_transfer_record',{...args,p_operation:op.value,p_net:x.net_cents,p_proof:raw});
      if(result!==x.id)throw Error();
      await load();
     }catch{msg.textContent='No se pudo verificar el registro. Actualiza las liquidaciones antes de reintentar. No repitas la transferencia.';cancel.disabled=false;}
    };
   }catch{msg.textContent='Revisa tu sesión y el estado de la liquidación.';open.disabled=false;}
  };
 }
 return a;
}
let seq=0;
async function load(){
 const n=++seq;rows.replaceChildren();status.textContent='Consultando…';
 try{const data=await rpc('pe_my_batches',{p_admin:admin});if(n!==seq)return;
 rows.replaceChildren(...data.map(render));status.textContent=data.length?'':'Sin liquidaciones semanales registradas.';
 }catch{if(n===seq)status.textContent='No se pudieron consultar las liquidaciones.';}
}
refresh.onclick=load;window.addEventListener('pagehide',()=>{seq++;rows.replaceChildren();});
window.addEventListener('pageshow',e=>{if(e.persisted)load();});load();
})();
