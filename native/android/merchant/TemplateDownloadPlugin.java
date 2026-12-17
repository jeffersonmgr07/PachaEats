package com.pachaeats.restaurante.qa;
import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import androidx.activity.result.ActivityResult;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.ActivityCallback;
import com.getcapacitor.annotation.CapacitorPlugin;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
@CapacitorPlugin(name="TemplateDownload")
public class TemplateDownloadPlugin extends Plugin {
 @PluginMethod public void saveCsv(PluginCall call){
  String content=call.getString("content","");
  if(content.length()==0||content.length()>4096){call.reject("Plantilla inválida.");return;}
  Intent i=new Intent(Intent.ACTION_CREATE_DOCUMENT);
  i.addCategory(Intent.CATEGORY_OPENABLE);i.setType("text/csv");i.putExtra(Intent.EXTRA_TITLE,"plantilla-platos-pacha-eats.csv");
  try{startActivityForResult(call,i,"savedCsv");}catch(Exception e){call.reject("No se pudo abrir el selector de archivos.");}
 }
 @ActivityCallback private void savedCsv(PluginCall call,ActivityResult result){
  if(call==null)return;
  JSObject out=new JSObject();
  if(result.getResultCode()!=Activity.RESULT_OK||result.getData()==null){out.put("saved",false);call.resolve(out);return;}
  Uri uri=result.getData().getData();
  try(OutputStream stream=getContext().getContentResolver().openOutputStream(uri,"w")){
   if(stream==null)throw new Exception();
   stream.write(call.getString("content","").getBytes(StandardCharsets.UTF_8));
   out.put("saved",true);call.resolve(out);
  }catch(Exception e){call.reject("No se pudo guardar la plantilla.");}
 }
}
