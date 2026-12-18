import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
export function configureRiderLocation(root,nativeDir,appId){
 if(appId!=='com.pachaeats.repartidor'&&appId!=='com.pachaeats.repartidor.qa')throw Error('Rider location QA package mismatch');
 const main=join(nativeDir,'app','src','main'),file=join(main,'AndroidManifest.xml');
 let xml=readFileSync(file,'utf8');
 for(const permission of ['ACCESS_COARSE_LOCATION','ACCESS_FINE_LOCATION','FOREGROUND_SERVICE','FOREGROUND_SERVICE_LOCATION','POST_NOTIFICATIONS']){
  const name='android.permission.'+permission;
  if(!xml.includes('android:name="'+name+'"'))xml=xml.replace('</manifest>','    <uses-permission android:name="'+name+'" />\n</manifest>');
 }
 if(!xml.includes('android:name=".RiderLocationService"'))xml=xml.replace('</application>','    <service android:name=".RiderLocationService" android:foregroundServiceType="location" android:exported="false" android:stopWithTask="false" />\n    </application>');
 writeFileSync(file,xml);
 const java=join(main,'java',...appId.split('.'));
 for(const name of ['RiderLocationPlugin.java','RiderLocationService.java'])writeFileSync(join(java,name),readFileSync(join(root,'native','android','rider',name),'utf8').replace('package com.pachaeats.repartidor.qa;', 'package '+appId+';'));
 const activity=join(java,'MainActivity.java');let code=readFileSync(activity,'utf8');
 if(!code.includes('registerPlugin(RiderLocationPlugin.class);')){if(!code.includes('super.onCreate(state);'))throw Error('Missing native onCreate');code=code.replace('super.onCreate(state);','registerPlugin(RiderLocationPlugin.class);\n        super.onCreate(state);');writeFileSync(activity,code);}
}
