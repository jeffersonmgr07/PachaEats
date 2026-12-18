import {execFileSync} from 'node:child_process';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {roles} from './native-roles.mjs';

// Stable QA keys from the 18 Dec 2026 clean installation, versionCode 1.
export const certificates = Object.freeze({
  "admin": "63942d993d43a10d77de298f8fb30d13eae23e0f65d8f1f8f9333473dfaf354a",
  "merchant": "ebcdb675fa14ee6d6692ea51e57f40d31577db83502d803184a04abdf5716dfe",
  "customer": "c1dc8d1e5bbe92d8f3e5f93303d3ac1db771211e62499817ac9e7b160331d38a",
  "rider": "4a31e49ab420dec83626f01a9c7003647b4565ed4828ea58d51f9ecee9846115"
});
export function checkUpdate(role, badging, verification) {
  const pkg = /^package: name='([^']+)' versionCode='(\d+)'/m.exec(badging);
  const signers = [...verification.matchAll(/^Signer #\d+ certificate SHA-256 digest: (\S+)/gm)];
  if (!Object.hasOwn(roles,role) || pkg?.[1] !== roles[role].appId)
    throw Error('Paquete incorrecto o ausente');
  if (signers.length !== 1 || signers[0][1].toLowerCase() !== certificates[role])
    throw Error('Firma incompatible con la APK del 18/12/2026');
  if (Number(pkg[2]) <= 1) throw Error('Incrementar versionCode para publicar');
}

export function verifyAll(dir, tools, run = execFileSync) {
  const errors = [];
  for (const role of Object.keys(roles)) {
    const apk = resolve(dir, 'pacha-eats-' + role + '-qa.apk');
    try {
      const signature = run(join(tools,'apksigner'), ['verify','--print-certs',apk], {encoding:'utf8'});
      const badging = run(join(tools,'aapt'), ['dump','badging',apk], {encoding:'utf8'});
      checkUpdate(role,badging,signature);
    } catch (error) {
      errors.push(role + ': ' + error.message);
    }
  }
  if (errors.length) throw Error(errors.join('\n'));
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  verifyAll(process.argv[2], process.argv[3]);
}
