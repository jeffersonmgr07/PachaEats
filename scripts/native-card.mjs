import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';

export function configureCard(dir,id,env=process.env){
 const {PE_MP_CARD_BOM:bom,PE_MP_QA_PUBLIC_KEY:key}=env;
 const java=join(dir,'app/src/main/java',...id.split('.'));
 const main=join(java,'MainActivity.java'),src=readFileSync(main,'utf8');
 if(src.includes('PachaCardPlugin'))throw Error('Use a fresh Android build directory');
 if(!bom&&!key)return;
 if(!/^\d+\.\d+\.\d+$/.test(bom)||!/^TEST-[A-Za-z0-9-]{20,100}$/.test(key))throw Error('Missing pinned SDK BOM or test public key');
 const marker='registerPlugin(SocialAuthPlugin.class);';
 if(!src.includes(marker))throw Error('Missing activity registration');
 // Keep the SDK's own FileProvider and paths separate from Capacitor's.
 const manifest=join(dir,'app/src/main/AndroidManifest.xml');
 const xml=readFileSync(manifest,'utf8');
 if(!xml.includes('android:name="androidx.core.content.FileProvider"'))throw Error('Unexpected Capacitor provider');
 writeFileSync(join(java,'PachaFileProvider.java'),'package '+id+'; public final class PachaFileProvider extends androidx.core.content.FileProvider {}\n');
 writeFileSync(manifest,xml.replace('android:name="androidx.core.content.FileProvider"','android:name="'+id+'.PachaFileProvider"'));
 const gradle=join(dir,'app/build.gradle');
 writeFileSync(gradle,`buildscript {
 repositories { google(); mavenCentral() }
 dependencies { classpath 'org.jetbrains.kotlin:kotlin-gradle-plugin:2.1.21' }
}
`+readFileSync(gradle,'utf8')+`
apply plugin: 'org.jetbrains.kotlin.android'
kotlin { jvmToolchain(21) }
repositories {
 maven {
  url 'https://artifacts.mercadolibre.com/repository/android-releases'
  content { includeGroupByRegex 'com[.]mercado(pago|libre).*' }
 }
}
dependencies {
 implementation platform('com.mercadopago.android.sdk:sdk-android-bom:${bom}')
 implementation 'com.mercadopago.android.sdk:checkout'
 implementation 'com.mercadopago.android.sdk:sdk-android'
 implementation platform('androidx.compose:compose-bom:2024.12.01')
}
`);
 writeFileSync(join(java,'PachaCardPlugin.kt'),readFileSync(new URL('./PachaCardPlugin.kt.in',import.meta.url),'utf8').replace('@PACKAGE@',id).replace('@PUBLIC@',key));
 writeFileSync(main,src.replace(marker,marker+'\n        registerPlugin(PachaCardPlugin.class);'));
}
