const test = require('node:test');
const assert = require('node:assert/strict');
const modulePromise = import('../scripts/verify-android-update.mjs');
const badge = "package: name='com.pachaeats.cliente.qa' versionCode='2'";
const signed = hash => 'Signer #1 certificate SHA-256 digest: ' + hash;
test('Android QA checks role, version and exactly one pinned signer',async()=>{
  const {checkUpdate, certificates} = await modulePromise;
  const sig = signed(certificates.customer);
  checkUpdate('customer',badge,sig);
  for(const invalid of ['',signed(certificates.admin),sig+'\n'+sig])
    assert.throws(()=>checkUpdate('customer',badge,invalid),/Firma/);
  assert.throws(()=>checkUpdate('merchant',badge,sig),/Paquete/);
  for(const version of ['0','1','x'])
    assert.throws(()=>checkUpdate('customer',badge.replace('2',version),sig));
});
test('Android QA checks every artifact and blocks missing binaries',async()=>{
  const {verifyAll,certificates} = await modulePromise;
  const {roles} = await import('../scripts/native-roles.mjs');
  const run = (cmd,args)=>{
    const role = args.at(-1).match(/pacha-eats-(\w+)-qa.apk$/)[1];
    return cmd.endsWith('apksigner') ? signed(certificates[role]) : badge.replace('com.pachaeats.cliente.qa',roles[role].appId);
  };
  verifyAll('dist','tools',run);
  assert.throws(()=>verifyAll('dist','tools',(cmd,args)=>{
    if(args.at(-1).includes('-rider-')) throw Error('missing');
    return run(cmd,args);
  }),/rider: missing/);
});
