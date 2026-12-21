const test=require('node:test'),assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs');
const code=fs.readFileSync('assets/js/admin-rider-review.js','utf8');
async function view(kind,state='open'){
 const calls=[],queries=[],nodes={};
 const get=id=>id==='login-form'?null:(nodes[id]??={children:[],options:[],replaceChildren(...xs){this.children=xs}});
 get('application-state').value=state;
 const db={rpc:async n=>{calls.push(n);return {data:n==='pe_my_role'?'superadmin':[]}},auth:{mfa:{getAuthenticatorAssuranceLevel:async()=>({data:{currentLevel:'aal2'}})}}};
 const ctx={location:{search:'?kind='+kind},URLSearchParams,PEBackend:{client:()=>db},PERiders:{},window:{addEventListener(){}},document:{getElementById:get},PEAdminUI:{pagination(){},insight:async(db,section,opts)=>{queries.push([opts.kind,opts.filter]);return {rows:[],total:0,pending:0}}}};
 await vm.runInNewContext(code,ctx);
 assert.deepEqual(queries,[[kind,state]]);
 return calls.includes('pe_admin_vehicle_requests_qa');
}
test('comercios nunca consulta cambios de vehículo',async()=>assert.equal(await view('merchant'),false));
test('repartidores carga cambios de vehículo pendientes',async()=>assert.equal(await view('rider'),true));
test('repartidores aprobados no mezcla cambios pendientes',async()=>assert.equal(await view('rider','approved'),false));
