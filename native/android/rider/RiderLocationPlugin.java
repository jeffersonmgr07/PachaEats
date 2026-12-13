package com.pachaeats.repartidor.qa;
import android.Manifest;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;

@CapacitorPlugin(name="RiderLocation", permissions={
    @Permission(alias="location",strings={Manifest.permission.ACCESS_COARSE_LOCATION,Manifest.permission.ACCESS_FINE_LOCATION})
})
public class RiderLocationPlugin extends Plugin {
    @PluginMethod public void start(PluginCall call) {
        String cap=call.getString("capability"), key=call.getString("apiKey"), owner=call.getString("owner");
        if(owner==null || !owner.matches("[a-fA-F0-9-]{36}") || cap==null || !cap.matches("[a-f0-9]{64}") || key==null || !key.startsWith("sb_publishable_")) {call.reject("Configuración de ubicación inválida.");return;}
        if(RiderLocationService.running){call.reject("Desconecta el seguimiento anterior antes de iniciar.");return;}
        if(Build.VERSION.SDK_INT>=33 && getContext().checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=PackageManager.PERMISSION_GRANTED){call.reject("Activa las notificaciones para mostrar el seguimiento activo.");return;}
        if(getContext().checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)!=PackageManager.PERMISSION_GRANTED){requestPermissionForAlias("location",call,"locationResult");return;}
        startService(call);
    }
    @PermissionCallback private void locationResult(PluginCall call) {
        if(getContext().checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)!=PackageManager.PERMISSION_GRANTED){call.reject("Permite la ubicación precisa mientras usas la aplicación.");return;}
        startService(call);
    }
    private void startService(PluginCall call){
        try {
            Intent i=new Intent(getContext(),RiderLocationService.class).setAction("pe.START");
            i.putExtra("capability",call.getString("capability"));i.putExtra("apiKey",call.getString("apiKey"));i.putExtra("owner",call.getString("owner"));
            if(Build.VERSION.SDK_INT>=26)getContext().startForegroundService(i);else getContext().startService(i);
            getContext().getSharedPreferences("pe_rider_availability",0).edit().putString("owner",call.getString("owner")).putBoolean("wanted",true).apply();
            call.resolve();
        } catch(Exception e){call.reject("No se pudo iniciar el GPS. Abre la aplicación y vuelve a intentarlo.");}
    }
    @PluginMethod public void stop(PluginCall call){
        try {getContext().getSharedPreferences("pe_rider_availability",0).edit().putBoolean("wanted",false).apply();if(RiderLocationService.running)getContext().startService(new Intent(getContext(),RiderLocationService.class).setAction("pe.STOP"));call.resolve();}
        catch(Exception e){call.reject("No se pudo detener el seguimiento local.");}
    }
    @PluginMethod public void status(PluginCall call){JSObject out=new JSObject();out.put("running",RiderLocationService.running);android.content.SharedPreferences prefs=getContext().getSharedPreferences("pe_rider_availability",0);String owner=call.getString("owner");out.put("wanted",owner!=null && owner.equals(prefs.getString("owner","")) && prefs.getBoolean("wanted",false));call.resolve(out);}
}
