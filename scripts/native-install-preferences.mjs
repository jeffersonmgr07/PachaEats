import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
export function configureInstallPreferences(root,nativeDir,appId){
 if(!['com.pachaeats.restaurante','com.pachaeats.repartidor','com.pachaeats.restaurante.qa','com.pachaeats.repartidor.qa'].includes(appId))throw Error('Invalid onboarding package');
 const dir=join(nativeDir,'app','src','main','java',...appId.split('.'));
 const source=readFileSync(join(root,'native/android/shared/InstallPreferencesPlugin.java'),'utf8').replace('PE_PACKAGE',appId);
 writeFileSync(join(dir,'InstallPreferencesPlugin.java'),source);
 const file=join(dir,'MainActivity.java');let js=readFileSync(file,'utf8');
 if(!js.includes('registerPlugin(InstallPreferencesPlugin.class);')){
  if(!js.includes('super.onCreate(state);'))throw Error('Missing native onCreate');
  js=js.replace('super.onCreate(state);','registerPlugin(InstallPreferencesPlugin.class);\n        super.onCreate(state);');
  writeFileSync(file,js);
 }
}
