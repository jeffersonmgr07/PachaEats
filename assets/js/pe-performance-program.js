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
if(typeof module!=='undefined'&&module.exports){module.exports={evaluate};return;}
const $=id=>document.getElementById(id),money=n=>'S/ '+(n/100).toFixed(2);
$('performance-form').onsubmit=e=>{e.preventDefault();const f=e.currentTarget.elements;
 const cents=v=>/^\d{1,8}(\.\d{1,2})?$/.test(v)?Math.round(Number(v)*100):NaN;
 const r=evaluate({baselineCents:cents(f.baseline.value),salesCents:cents(f.sales.value),eligibleCents:cents(f.eligible.value)});
 $('performance-result').textContent=r?(r.hit?'Meta alcanzada.':'Meta no alcanzada.')+' Comisión sobre ventas elegibles: '+r.rateBps/100+'%. Comisión total simulada: '+money(r.commissionCents)+'.':'Ingresa los montos válidos; las ventas elegibles no pueden superar el total y la base debe ser mayor que cero.';
};
})(typeof window==='undefined'?globalThis:window);
