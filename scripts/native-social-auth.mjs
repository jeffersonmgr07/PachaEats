import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
export function configureSocialAuth(nativeDir,appId,role,scheme=appId){
 if(!['customer','merchant','rider'].includes(role))return;
 const gradle=join(nativeDir,'app','build.gradle');
 if(!readFileSync(gradle,'utf8').includes('androidx.browser:browser:'))writeFileSync(gradle,readFileSync(gradle,'utf8')+"\ndependencies { implementation 'androidx.browser:browser:1.8.0' }\n");
 const main=join(nativeDir,'app','src','main'),manifest=join(main,'AndroidManifest.xml');
 let xml=readFileSync(manifest,'utf8');
 const filter='<intent-filter><action android:name="android.intent.action.VIEW" /><category android:name="android.intent.category.DEFAULT" /><category android:name="android.intent.category.BROWSABLE" /><data android:scheme="'+scheme+'" android:host="auth" android:path="/callback" /></intent-filter>';
 if(!xml.includes('android:scheme="'+scheme+'" android:host="auth"')){
  if(!xml.includes('</activity>'))throw Error('Android activity missing');
  xml=xml.replace('</activity>',filter+'\n</activity>');writeFileSync(manifest,xml);
 }
 const java=join(main,'java',...appId.split('.'));
 writeFileSync(join(java,'SocialAuthPlugin.java'),`package ${appId};
import android.content.Intent;
import android.net.Uri;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
@CapacitorPlugin(name="SocialAuth")
public class SocialAuthPlugin extends Plugin {
 private String pending=null;
 private synchronized void capture(Intent intent){
  if(intent==null||!Intent.ACTION_VIEW.equals(intent.getAction()))return;
  Uri uri=intent.getData();
  if(uri==null||!"${scheme}".equals(uri.getScheme())||!"auth".equals(uri.getHost())||!"/callback".equals(uri.getPath()))return;
  // A native callback must contain an authorization code, not bearer tokens.
  if(uri.getFragment()!=null || uri.getUserInfo()!=null || uri.getPort()!=-1)return;
  pending=uri.toString();intent.setData(null);
  notifyListeners("callback",new JSObject(),true);
 }
 @Override public void load(){capture(getActivity().getIntent());}
 @Override protected void handleOnNewIntent(Intent intent){super.handleOnNewIntent(intent);capture(intent);}
 @PluginMethod public synchronized void consume(PluginCall call){
  JSObject result=new JSObject();if(pending!=null){result.put("url",pending);pending=null;}call.resolve(result);
 }
 @PluginMethod public void contactCustomer(PluginCall call){
  String number=call.getString("number",""),mode=call.getString("mode","");
  if(!number.matches("[+][1-9][0-9]{6,14}")||!("whatsapp".equals(mode)||"call".equals(mode))){
   call.reject("Contacto inválido");return;
  }
  String code=call.getString("code","");
  String suffix=code.matches("PE-[0-9A-F]{8}")?"?text="+Uri.encode("Hola, te escribo por el pedido "+code+" de Pacha Eats."):"";
  try{
   Intent intent="call".equals(mode)
    ? new Intent(Intent.ACTION_DIAL,Uri.fromParts("tel",number,null))
    : new Intent(Intent.ACTION_VIEW,Uri.parse("https://wa.me/"+number.substring(1)+suffix));
   getActivity().startActivity(intent);call.resolve();
  }catch(Exception ex){call.reject("No se pudo abrir la aplicación.");}
 }
 @PluginMethod public void openCheckout(PluginCall call){
  try{
   Uri uri=Uri.parse(call.getString("url",""));
   String order=uri.getQueryParameter("order_id");
   if(!"https".equals(uri.getScheme())||!"www.mercadopago.com.pe".equals(uri.getEncodedAuthority())
    ||!"/checkout/v1/redirect".equals(uri.getEncodedPath())||uri.getFragment()!=null
    ||order==null||!order.matches("ORDTST[A-Z0-9]{10,58}")||uri.getQueryParameter("pref_id")==null){
    call.reject("Invalid checkout destination");return;
   }
   new androidx.browser.customtabs.CustomTabsIntent.Builder().setShowTitle(true).build().launchUrl(getActivity(),uri);
   call.resolve();
  }catch(Exception e){call.reject("No se pudo abrir Mercado Pago.");}
 }
 @PluginMethod public void open(PluginCall call){
  try{
   Uri uri=Uri.parse(call.getString("url",""));
   if(!"https".equals(uri.getScheme())||!"wxuovtlutdxudjztxqog.supabase.co".equals(uri.getHost())||!"/auth/v1/authorize".equals(uri.getPath())){
    call.reject("Invalid OAuth destination");return;
   }
   Intent intent=new Intent(Intent.ACTION_VIEW,uri);intent.addCategory(Intent.CATEGORY_BROWSABLE);
   getActivity().startActivity(intent);call.resolve();
  }catch(Exception e){call.reject("No se pudo abrir un navegador seguro.");}
 }
}
`);
 const file=join(java,'MainActivity.java');let activity=readFileSync(file,'utf8');
 if(!activity.includes('registerPlugin(SocialAuthPlugin.class);')){
  if(activity.includes('super.onCreate(state);'))activity=activity.replace('super.onCreate(state);','registerPlugin(SocialAuthPlugin.class);\n        super.onCreate(state);');
  else{
   const start=/class\s+MainActivity\s+extends\s+BridgeActivity\s*\{/;
   if(!start.test(activity)||/\bonCreate\s*\(/.test(activity))throw Error('Unexpected MainActivity lifecycle');
   activity=activity.replace(start,m=>m+'\n    @Override public void onCreate(android.os.Bundle state) {\n        registerPlugin(SocialAuthPlugin.class);\n        super.onCreate(state);\n    }\n');
  }
  writeFileSync(file,activity);
 }
}
