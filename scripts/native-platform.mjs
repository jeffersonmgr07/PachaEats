import {existsSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../',import.meta.url)),platform=process.argv[2],apk=process.argv.includes('--apk');if(!['android','ios'].includes(platform)||apk&&platform!=='android')throw Error('Use android or ios');if(platform==='ios'&&process.platform!=='darwin')throw Error('iOS compilation requires macOS and Xcode.');
function run(cmd,args,cwd=root){const r=spawnSync(cmd,args,{cwd,stdio:'inherit',shell:process.platform==='win32'});if(r.error)throw r.error;if(r.status!==0)process.exit(r.status??1);}
const npm=process.platform==='win32'?'npx.cmd':'npx';run(process.execPath,['scripts/prepare-mobile.mjs']);if(!existsSync(join(root,platform)))run(npm,['--no-install','cap','add',platform]);run(process.execPath,['scripts/native-art.mjs']);run(npm,['--no-install','capacitor-assets','generate','--'+platform,'--assetPath','mobile-assets']);run(npm,['--no-install','cap','sync',platform]);if(apk)run(process.platform==='win32'?'gradlew.bat':'./gradlew',['assembleDebug'],join(root,'android'));console.log(apk?'APK debug: android/app/build/outputs/apk/debug/app-debug.apk':'Project ready for native IDE: '+platform);
