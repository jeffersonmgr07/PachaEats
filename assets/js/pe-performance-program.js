(function(root){
'use strict';
function evaluate({baselineCents,salesCents,eligibleCents,baseBps=1000,successBps=1500,targetMultiplier=3}){
 const ints=[baselineCents,salesCents,eligibleCents,baseBps,successBps,targetMultiplier];
 if(ints.some(x=>!Number.isSafeInteger(x)||x<0)||baselineCents===0||eligibleCents>salesCents||baseBps>10000||successBps>10000||successBps<baseBps||targetMultiplier<1)return null;
 const hit=BigInt(salesCents)>=BigInt(baselineCents)*BigInt(targetMultiplier);
 const rate=hit?successBps:baseBps;
 // Calculate in cents, round total commission half-up. Noneligible sales always remain at base.
 const weighted=BigInt(eligibleCents)*BigInt(rate)+BigInt(salesCents-eligibleCents)*BigInt(baseBps);
 return {hit,rateBps:rate,commissionCents:Number((weighted+5000n)/10000n)};
}
function comparable(start,end){
 const valid=s=>/^20[0-9]{2}-[0-9]{2}-[0-9]{2}$/.test(s)&&Number.isFinite(Date.parse(s))&&new Date(s).toISOString().slice(0,10)===s;
 if(!valid(start)||!valid(end)||end<start)return null;
 const first=Date.parse(start),days=(Date.parse(end)-first)/86400000+1;
 const before=n=>new Date(first-n*86400000).toISOString().slice(0,10);
 return {start:before(days),end:before(1),days};
}
function scenario({baselineCents,salesCents,eligibleCents,refundEligible=0,refundOther=0}){
 if(![salesCents,eligibleCents,refundEligible,refundOther].every(x=>Number.isSafeInteger(x)&&x>=0)||refundEligible>eligibleCents||refundOther>salesCents-eligibleCents)return null;
 const net=salesCents-refundEligible-refundOther,eligible=eligibleCents-refundEligible;
 const r=evaluate({baselineCents,salesCents:net,eligibleCents:eligible});
 if(!r||!Number.isSafeInteger(3*baselineCents))return null;
 const standard=evaluate({baselineCents,salesCents:net,eligibleCents:0}).commissionCents;
 return {...r,eligible,net,gap:Math.max(0,3*baselineCents-net),extra:r.commissionCents-standard};
}
if(typeof module!=='undefined'&&module.exports){module.exports={evaluate,scenario,comparable};return;}
$('performance-form').oninput=()=>{$('performance-result').textContent='';};
const $=id=>document.getElementById(id),money=n=>'S/ '+(n/100).toFixed(2);
$('performance-form').onsubmit=e=>{e.preventDefault();const f=e.currentTarget.elements;
 const cents=v=>/^\d{1,8}(\.\d{1,2})?$/.test(v)?Math.round(Number(v)*100):NaN;
 const period=comparable(f.start.value,f.end.value);
 if((f.start.value||f.end.value)&&!period){$('performance-result').textContent='Completa ambas fechas en orden cronológico.';return;}
 const r=scenario({baselineCents:cents(f.baseline.value),salesCents:cents(f.sales.value),eligibleCents:cents(f.eligible.value),refundEligible:cents(f.refundEligible.value||'0'),refundOther:cents(f.refundOther.value||'0')});
 const display=s=>s.split('-').reverse().join('/');
 const lines=r?['Ventas netas: '+money(r.net)+' · Elegibles: '+money(r.eligible),'Incremento de comisión por resultados: '+money(r.extra),r.hit?'':'Faltan '+money(r.gap)+' para alcanzar la meta.',period?'Base comparable: '+display(period.start)+' al '+display(period.end)+' ('+period.days+' días).':''].filter(Boolean):[];
 $('performance-result').textContent=r?(r.hit?'Meta alcanzada.':'Meta no alcanzada.')+' Comisión sobre ventas elegibles: '+r.rateBps/100+'%. Comisión total simulada: '+money(r.commissionCents)+'.\\n'+lines.join('\\n'):'Revisa la base y las ventas. Cada devolución debe estar dentro de su grupo de ventas.';
};
})(typeof window==='undefined'?globalThis:window);
