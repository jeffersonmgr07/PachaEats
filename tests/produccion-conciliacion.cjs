const test=require('node:test'),assert=require('node:assert/strict');
const {totals,csv,money}=require('../assets/js/admin-settlements.js');
const legacy={state:'review',services:2,net_cents:530,week:'2026-S51',name:' =SUM(1)',kind:'merchant',detail:[{code:'PE-1',reason:'legacy',net_cents:265}]};
test('los cierres históricos no suman deuda ni pagos',()=>{
 assert.deepEqual(totals([legacy,{state:'closed',net_cents:400},{state:'open',net_cents:700}]),{review:2,closed:400,open:700});
});
test('exportación conserva advertencias y neutraliza fórmulas',()=>{
 const body=csv([legacy]);
 assert(body.includes('sin comprobante verificado'));
 assert(body.includes("' =SUM(1)"));
 assert(!body.includes('Pagada'));
});
test('un importe ausente requiere revisión',()=>{
 assert.equal(money(null),'Por verificar');assert.equal(money(530),'S/ 5.30');
});
