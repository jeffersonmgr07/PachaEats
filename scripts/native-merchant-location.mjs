import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
export function configureMerchantLocation(root,nativeDir,appId){
 const customer=/^com[.]pachaeats[.]cliente([.]qa)?$/.test(appId);
 if(!customer&&appId!=='com.pachaeats.restaurante'&&appId!=='com.pachaeats.restaurante.qa')throw Error('Merchant package mismatch');
 const main=join(nativeDir,'app','src','main'),manifest=join(main,'AndroidManifest.xml');
 let xml=readFileSync(manifest,'utf8');
 for(const p of ['ACCESS_COARSE_LOCATION','ACCESS_FINE_LOCATION']){
  const name='android.permission.'+p;
  if(!xml.includes('android:name="'+name+'"'))xml=xml.replace('</manifest>','    <uses-permission android:name="'+name+'" />\n</manifest>');
 }
 writeFileSync(manifest,xml);
 const java=join(main,'java',...appId.split('.'));
 writeFileSync(join(java,'MerchantLocationPlugin.java'),readFileSync(join(root,'native','android','merchant','MerchantLocationPlugin.java'),'utf8').replace('package com.pachaeats.restaurante.qa;', 'package '+appId+';'));
 if(!customer)writeFileSync(join(java,'TemplateDownloadPlugin.java'),readFileSync(join(root,'native','android','merchant','TemplateDownloadPlugin.java'),'utf8').replace('package com.pachaeats.restaurante.qa;', 'package '+appId+';'));
 const file=join(java,'MainActivity.java');let code=readFileSync(file,'utf8');
 if(!code.includes('registerPlugin(MerchantLocationPlugin.class);')){
  if(!code.includes('super.onCreate(state);'))throw Error('Missing native onCreate');
  code=code.replace('super.onCreate(state);',customer?'registerPlugin(MerchantLocationPlugin.class);\n        super.onCreate(state);':'registerPlugin(MerchantLocationPlugin.class);\n        registerPlugin(TemplateDownloadPlugin.class);\n        super.onCreate(state);');
  writeFileSync(file,code);
 }
}

