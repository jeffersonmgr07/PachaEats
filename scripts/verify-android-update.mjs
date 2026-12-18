import {execFileSync} from 'node:child_process';
import {join, resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {roles} from './native-roles.mjs';

// qa-2026.12.17-polish-r2, versionCode 1. Certificate SHA-256 from run
// 50074018286, matched to release assets by their binary SHA-256.
export const certificates = Object.freeze({
  "merchant": "209b8b598340de44a46022113565c360f2c2ea22f4088893a4ed4617220fb669",
  "rider": "76bbe0b9944449fb407407d789406b698450e4233a2546d164fefc0747945d2c",
  "customer": "d9d8c3a803424a4564ce5d7d404507d648453c7a4e6cdc0b9fca7b401a491740",
  "admin": "8a48d99b732e86e3ca07e4928081ba9d951d68b6b3aa8e5b1609181b9c4a2084"
});
export function checkUpdate(role, badging, verification) {
  const pkg = /^package: name='([^']+)' versionCode='(\d+)'/m.exec(badging);
  const signers = [...verification.matchAll(/^Signer #\d+ certificate SHA-256 digest: (\S+)/gm)];
  if (!Object.hasOwn(roles,role) || pkg?.[1] !== roles[role].appId)
    throw Error('Paquete incorrecto o ausente');
  if (signers.length !== 1 || signers[0][1].toLowerCase() !== certificates[role])
    throw Error('Firma incompatible con la APK del 17/12/2026');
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
