const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),os=require('node:os');
test('Official Android identities have matching Firebase registrations and no QA suffix',async()=>{
 const {official,releaseFirebase}=await import('../scripts/android-release.mjs');
 const ids=new Set();
 for(const role of ['admin','customer','rider','merchant']){
  const app=official(role),cfg=JSON.parse(releaseFirebase(fs.readFileSync('firebase/'+role+'/google-services.json','utf8'),role));
  assert.equal(cfg.client.length,1);
  assert.equal(cfg.client[0].client_info.android_client_info.package_name,app.appId);
  assert.doesNotMatch(app.appId,/\.qa$/);
  assert.doesNotMatch(app.appName,/QA/);
  assert.equal(cfg.client[0].client_info.mobilesdk_app_id,app.firebaseId);
  ids.add(app.firebaseId);
 }
 assert.equal(ids.size,4);
});
test('Candidate excludes direct order submission and QA callbacks',async()=>{
 const {prepareCandidate}=await import('../scripts/android-release.mjs');
 const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'pe-build-'));
 try{
  const dir=path.join(tmp,'dist/mobile/assets/js');
  fs.mkdirSync(dir,{recursive:true});
  for(const file of ['pe-orders.js','native-oauth.js'])fs.copyFileSync('assets/js/'+file,path.join(dir,file));
  prepareCandidate(tmp);
  assert.doesNotMatch(fs.readFileSync(path.join(dir,'pe-orders.js'),'utf8'),/pe_create_order_qa/);
  assert.doesNotMatch(fs.readFileSync(path.join(dir,'native-oauth.js'),'utf8'),/\.qa/);
 }finally{fs.rmSync(tmp,{recursive:true,force:true});}
});
