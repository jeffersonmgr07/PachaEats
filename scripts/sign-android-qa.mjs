// Use only with reviewed artifacts and SDK tools. Passwords are prompted by apksigner.
import {execFileSync} from 'node:child_process';
import {mkdirSync, realpathSync} from 'node:fs';
import {resolve,join} from 'node:path';
import {roles} from './native-roles.mjs';
import {verifyAll} from './verify-android-update.mjs';
const [input,output,keys,sdk]=process.argv.slice(2);
if(!sdk)throw Error('Usage: node scripts/sign-android-qa.mjs INPUT NEW_OUTPUT KEY_DIR BUILD_TOOLS');
const root=realpathSync('.');
if(realpathSync(keys)===root||realpathSync(keys).startsWith(root+'/'))throw Error('Store keys outside this repository');
mkdirSync(output,{mode:0o700});
for(const role of Object.keys(roles)){
  const name='pacha-eats-'+role+'-qa.apk';
  const alias='pe-qa-'+role;
  console.log('Firma local',alias);
  execFileSync(resolve(sdk,'apksigner'),['sign','--ks',resolve(keys,role+'.p12'),
    '--ks-key-alias',alias,'--v4-signing-enabled','false','--out',join(output,name),
    resolve(input,name)],{stdio:'inherit'});
}
verifyAll(output,sdk);
console.log('Cuatro firmas de QA verificadas');
