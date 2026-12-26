import {configureCard} from './native-card.mjs';
import {qaVersion} from './native-qa-version.mjs';
import {existsSync,readFileSync,writeFileSync,mkdirSync,copyFileSync} from 'node:fs';
import {spawnSync} from 'node:child_process';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {getRole,roleConfig} from './native-roles.mjs';
import {writeRing} from './native-ring.mjs';
import {configureAndroidChannel} from './native-channel.mjs';
import {configureRiderLocation} from './native-rider-location.mjs';
import {configureMerchantLocation} from './native-merchant-location.mjs';
import {configureSocialAuth} from './native-social-auth.mjs';
import {androidSafeConfig,configureAndroidSystemBars} from './native-system-bars.mjs';
import {configureInstallPreferences} from './native-install-preferences.mjs';
import {configureRoleLauncher} from './native-role-launcher.mjs';
import {readFirebase} from './firebase-config.mjs';
import {official,releaseFirebase,prepareCandidate} from './android-release.mjs';
const release=process.argv.includes('--release');
const root=fileURLToPath(new URL('../',import.meta.url)),platform=process.argv[2],apk=process.argv.includes('--apk'),role=process.env.PE_MOBILE_ROLE||'customer',app=release?official(role):getRole(role);
// Yape sigue en Mercado Pago. Solo Izipay está autorizado para futuras tarjetas.
if(release&&role==='customer'&&!process.argv.includes('--pilot')){
 if(process.env.PE_MP_CARD_BOM||process.env.PE_CARD_PROVIDER&&process.env.PE_CARD_PROVIDER!=='izipay')throw Error('Tarjetas de producción reservadas para Izipay');
 if(process.env.PE_CARD_PROVIDER)throw Error('Izipay pendiente de verificación de producción');
}
if(release&&(!apk||platform!=='android'||process.env.PE_QA_RUN_NUMBER))throw Error('Invalid Android release invocation');
if(!['android','ios'].includes(platform)||apk&&platform!=='android')throw Error('Use android or ios');
if(platform==='ios'&&process.platform!=='darwin')throw Error('iOS compilation requires macOS and Xcode.');
const configPath=join(root,'capacitor.config.json'),original=readFileSync(configPath,'utf8'),nativeDir=join(root,platform);
function run(cmd,args,cwd=root){const r=spawnSync(cmd,args,{cwd,stdio:'inherit',shell:process.platform==='win32'});if(r.error)throw r.error;if(r.status!==0)throw Error(cmd+' failed: '+r.status);}
const npm=process.platform==='win32'?'npx.cmd':'npx';
if(existsSync(nativeDir)){const marker=join(nativeDir,'.pe-mobile-role');if(!existsSync(marker)||readFileSync(marker,'utf8').trim()!==role)throw Error('Existing native directory belongs to another build or is unmarked. Use a fresh checkout for '+role+'; do not delete native source.');}
try{
const roleSettings=roleConfig(JSON.parse(original),role);
if(!release&&role==='customer'&&process.env.PE_MP_CARD_BOM)roleSettings.appName='Pacha Eats Pagos 4';
if(release)Object.assign(roleSettings,{appId:app.appId,appName:app.appName,loggingBehavior:"none",android:{...roleSettings.android,webContentsDebuggingEnabled:false}});
writeFileSync(configPath,JSON.stringify(platform==='android'?androidSafeConfig(roleSettings):roleSettings,null,2)+'\n');
process.env.PE_NATIVE_PLATFORM=platform;
run(process.execPath,['scripts/prepare-mobile.mjs']);
if(release)prepareCandidate(root,process.argv.includes('--pilot'));
if(!existsSync(nativeDir)){run(npm,['--no-install','cap','add',platform]);writeFileSync(join(nativeDir,'.pe-mobile-role'),role+'\n');}
if(platform==='android'){
const gradle=readFileSync(join(nativeDir,'app','build.gradle'),'utf8');if(!gradle.includes(app.appId))throw Error('Native package mismatch; use a fresh checkout');
const raw=readFirebase(join(root,'firebase',role,'google-services.json'),getRole(role).appId);
writeFileSync(join(nativeDir,'app','google-services.json'),release?releaseFirebase(raw,role):raw);
if(['merchant','rider'].includes(role)){writeRing(nativeDir);configureAndroidChannel(nativeDir,app.appId,role);}
if(role==='merchant')configureMerchantLocation(root,nativeDir,app.appId);
if(role==='rider')configureRiderLocation(root,nativeDir,app.appId);
if(['rider','merchant'].includes(role))configureInstallPreferences(root,nativeDir,app.appId);
configureSocialAuth(nativeDir,app.appId,role,process.argv.includes('--pilot')?getRole(role).appId:app.appId);
if(role==='customer'&&(!release||process.argv.includes('--pilot')))configureCard(nativeDir,app.appId);
if(role==='customer')configureMerchantLocation(root,nativeDir,app.appId);
configureAndroidSystemBars(nativeDir);
}
run(process.execPath,['scripts/native-art.mjs']);
run(npm,['--no-install','capacitor-assets','generate','--'+platform,'--assetPath','mobile-assets']);
run(npm,['--no-install','cap','sync',platform]);
if(platform==='android')await configureRoleLauncher(root,nativeDir,role);
if(apk){
 if(!release&&role==='customer'&&process.env.PE_MP_CARD_BOM){
  const p=join(nativeDir,'app','build.gradle');
  const src=readFileSync(p,'utf8').replace(/versionCode\s+1\b/,'versionCode 4').replace('versionName "1.0"','versionName "1.0.0-pagos.4"');
  if(!src.includes('versionCode 4')||!src.includes('1.0.0-pagos.4'))throw Error('Missing QA version');
  writeFileSync(p,src);
 }
 if(release&&!process.argv.includes('--pilot')){
  const file=join(nativeDir,'app','build.gradle');
  const versioned=qaVersion(readFileSync(file,'utf8'),role==='customer'?'11005':role==='admin'?'11004':'11003');
  if(!/versionName "1.0"/.test(versioned))throw Error('Check Android versionName');
  writeFileSync(file,versioned.replace('versionName "1.0"',role==='customer'?'versionName "1.1.5"':role==='admin'?'versionName "1.1.4"':'versionName "1.1.3"'));
 }
 if(release&&process.argv.includes('--pilot')){
  const file=join(nativeDir,'app','build.gradle');
  const versioned=qaVersion(readFileSync(file,'utf8'),String(100+Number(process.env.GITHUB_RUN_NUMBER)));
  if(!/versionName "1.0"/.test(versioned))throw Error('Check Android versionName');
  writeFileSync(file,versioned.replace('versionName "1.0"','versionName "1.0.1.'+process.env.GITHUB_RUN_NUMBER+'"'));
 }
 if(process.env.PE_QA_RUN_NUMBER){
  const file=join(nativeDir,'app','build.gradle');
  writeFileSync(file,qaVersion(readFileSync(file,'utf8'),process.env.PE_QA_RUN_NUMBER));
 }
 // Use Google's Maven Central mirror first to avoid rate limiting on shared CI runners.
 for(const name of ['build.gradle','settings.gradle','app/build.gradle']){
  const f=join(nativeDir,name);if(!existsSync(f))continue;let content=readFileSync(f,'utf8');
  if(!content.includes('https://repo1.maven.org/maven2')){content=content.replace(/mavenCentral\(\)/g,"maven { url 'https://maven-central.storage-download.googleapis.com/maven2/' }\n        mavenCentral()\n        maven { url 'https://repo1.maven.org/maven2' }");writeFileSync(f,content);}
 }
 const args=[release?'assembleRelease':'assembleDebug'];if(process.env.PE_GRADLE_OFFLINE==='1')args.push('--offline');else if(process.env.PE_GRADLE_REFRESH==='1')args.push('--refresh-dependencies');
 run(process.platform==='win32'?'gradlew.bat':'./gradlew',args,nativeDir);const dest=join(root,'dist',release?'unsigned':'apk');mkdirSync(dest,{recursive:true});const output=join(dest,'pacha-eats-'+role+(release?'-unsigned.apk':'-qa.apk'));copyFileSync(join(nativeDir,release?'app/build/outputs/apk/release/app-release-unsigned.apk':'app/build/outputs/apk/debug/app-debug.apk'),output);console.log((release?'Unsigned release ':'APK debug ')+app.appId+': '+output);}
else console.log('Project ready for native IDE: '+platform+' / '+role);
}finally{writeFileSync(configPath,original);}
