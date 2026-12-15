// Android only: reserve the physical status/navigation/cutout insets using Capacitor SystemBars.
// No fixed dp values and no changes to browser/PWA/iOS viewport behavior.
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {join} from 'node:path';
export function androidSafeConfig(config){
 return {...config,plugins:{...config.plugins,SystemBars:{...config.plugins?.SystemBars,insetsHandling:'native',initialViewportFitValueHint:'auto',style:'LIGHT',hidden:false}}};
}
export function androidSafeViewport(html){
 return html.replace(/<meta\b[^>]*>/gi,tag=>{
  if(!/\bname\s*=\s*["']viewport["']/i.test(tag))return tag;
  return tag.replace(/(\bcontent\s*=\s*)(["'])(.*?)\2/i,(_m,p,q,content)=>{
   const parts=content.split(',').map(x=>x.trim()).filter(x=>x&&!/^viewport-fit\s*=/i.test(x));
   return p+q+[...parts,'viewport-fit=auto'].join(',')+q;
  });
 });
}
export function configureAndroidSystemBars(nativeDir){
 const res=join(nativeDir,'app','src','main','res'),styles=join(res,'values','styles.xml');
 let xml=readFileSync(styles,'utf8');
 const pattern=/(<style\s+name="AppTheme\.NoActionBar"[^>]*>)([\s\S]*?)(<\/style>)/;
 if(!pattern.test(xml))throw Error('Cannot find Android window theme for safe area');
 const items={'android:windowBackground':'#FFFFFF','android:statusBarColor':'#FFFFFF','android:navigationBarColor':'@color/pe_system_navigation','android:windowLightStatusBar':'true','android:windowLightNavigationBar':'true'};
 xml=xml.replace(pattern,(_m,open,body,close)=>{
  for(const [name,value] of Object.entries(items)){
   const item=new RegExp('<item\\s+name="'+name+'"[^>]*>[\\s\\S]*?<\\/item>','g');
   body=body.replace(item,'');
   body+='\n        <item name="'+name+'">'+value+'</item>';
  }
  return open+body+'\n    '+close;
 });
 writeFileSync(styles,xml);
 // Android 7.x cannot render dark navigation icons: retain a dark navigation background there.
 for(const [dir,color] of [['values','#000000'],['values-v26','#FFFFFF']]){
  mkdirSync(join(res,dir),{recursive:true});
  writeFileSync(join(res,dir,'pe_system_bars.xml'),'<?xml version="1.0" encoding="utf-8"?><resources><color name="pe_system_navigation">'+color+'</color></resources>\n');
 }
}
