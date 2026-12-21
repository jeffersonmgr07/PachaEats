const fs=require('node:fs'),vm=require('node:vm'),test=require('node:test'),assert=require('node:assert/strict');
const source=fs.readFileSync('assets/js/rider-portal.js','utf8');
const send=source.slice(source.indexOf('async function sendApplication'),source.indexOf('function plateField()'));
function fixture(vehicle='bike'){
 const calls=[],contacts={name:{value:'Ana'},surname:{value:'García'},vehicleBrand:{value:' Marca '},vehicleColor:{value:' Azul '},contactPhone:{value:'900000000'},portrait:{files:[]}};
 for(const key of ['identityFile','licenseFile','soatFile'])contacts[key]={files:[key]};
 const context={contacts,db:{rpc:async(n,a)=>{calls.push([n,a]);return {data:true}}},PEEvidence:{compress:async f=>f},$:()=>({}),profile:null,R:{needsPlate:v=>v!=='bike'}};
 vm.runInNewContext(send,context);
 return {contacts,calls,submit:()=>context.sendApplication('Ana García',vehicle,vehicle==='bike'?'':'ABC123')};
}
test('registro exige marca y color antes de subir documentos',async()=>{
 for(const name of ['vehicleBrand','vehicleColor']){
  const {contacts,calls,submit}=fixture();contacts[name].value='  ';
  await assert.rejects(submit(),/marca y el color/);assert.equal(calls.length,0);
 }
});
test('bicicleta conserva identidad sin exigir licencia ni SOAT',async()=>{
 const {calls,submit}=fixture();await submit();
 const [n,a]=calls[0];assert.equal(n,'pe_rider_register_vehicle');
 assert.equal(a.p_brand,'Marca');assert.equal(a.p_color,'Azul');
 assert.equal(a.p_docs.Identidad,'identityFile');assert(!a.p_docs.SOAT&&!a.p_docs['Licencia de conducir']);
});
test('moto y auto requieren licencia y SOAT',async()=>{
 for(const vehicle of ['motorcycle','car']){
  const {calls,contacts,submit}=fixture(vehicle);
  contacts.soatFile.files=[];await assert.rejects(submit(),/SOAT/);
  assert.equal(calls.length,0);contacts.soatFile.files=['soatFile'];await submit();
  const {p_docs}=calls[0][1];assert.equal(p_docs['Licencia de conducir'],'licenseFile');assert.equal(p_docs.SOAT,'soatFile');
 }
});
