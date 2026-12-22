import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import assert from 'node:assert/strict';
import {roles} from '../scripts/native-roles.mjs';
const read=path=>readFileSync('dist/mobile/'+path,'utf8');
for(const role of Object.keys(roles)){
 execFileSync(process.execPath,['scripts/prepare-mobile.mjs'],{env:{...process.env,PE_NATIVE_PLATFORM:'android',PE_MOBILE_ROLE:role},stdio:'inherit'});
 const page=read('firebase-diagnostico.html');
 assert(!page.includes('__PE_'));
 assert(!page.includes('Enviar notificación de prueba'));
 assert.equal(page.match(/id="push-toggle"/g)?.length,1);
 assert.equal(page.match(/id="check-sound"/g)?.length,1);
 assert.equal(read('assets/pe_order_ring.wav').slice(0,4),'RIFF');
 assert(read('assets/css/settings-sound.css').includes('role=switch'));
 execFileSync(process.execPath,['--check','dist/mobile/assets/js/native-push-qa.js']);
 if(role==='merchant'){
  const html=read('restaurantes/portal.html');
  assert.equal(html.match(/pe-backend[.]js/g)?.length,1);
  assert(html.indexOf('pe-backend.js')<html.indexOf('merchant.js'));
  assert(html.indexOf('merchant.js')<html.indexOf('native-push-qa.js'));
  assert(read('assets/js/merchant.js').includes('db=window.PEBackend.client()'));
  assert(!html.includes('Configurar notificaciones ›'));
  assert.equal(html.match(/id="push-toggle"/g)?.length,1);
  assert.equal(html.match(/native-push-qa.js/g)?.length,1);
 }
 console.log('Controles integrados',role);
}
