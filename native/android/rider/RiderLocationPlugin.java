package com.pachaeats.repartidor.qa;
import android.Manifest;
import android.content.Intent;
import android.content.Context;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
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

    // Permission setup only. Never obtains coordinates or starts the delivery service.
    @PluginMethod public void openLocationSettings(PluginCall call){
        try{Intent i=new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,android.net.Uri.parse("package:"+getContext().getPackageName()));getActivity().startActivity(i);call.resolve();}catch(Exception e){call.reject("Abre los ajustes de Android manualmente.");}
    }
    @PluginMethod public void checkLocationAccess(PluginCall call){resolveLocationAccess(call);}
    @PluginMethod public void requestLocationAccess(PluginCall call){
        if(granted(Manifest.permission.ACCESS_FINE_LOCATION)){resolveLocationAccess(call);return;}
        requestPermissionForAlias("location",call,"locationAccessResult");
    }
    @PermissionCallback private void locationAccessResult(PluginCall call){resolveLocationAccess(call);}
    private void resolveLocationAccess(PluginCall call){
        JSObject result=new JSObject();
        result.put("granted",granted(Manifest.permission.ACCESS_FINE_LOCATION));
        call.resolve(result);
    }

    // One-shot map location only; does not change delivery availability.
 private boolean granted(String p){return getContext().checkSelfPermission(p)==PackageManager.PERMISSION_GRANTED;}
 @PluginMethod public void getCurrentPosition(PluginCall call){
  if(!granted(Manifest.permission.ACCESS_FINE_LOCATION)&&!granted(Manifest.permission.ACCESS_COARSE_LOCATION)){requestPermissionForAlias("location",call,"permissionResult");return;}
  locate(call);
 }
 @PermissionCallback private void permissionResult(PluginCall call){
  if(!granted(Manifest.permission.ACCESS_FINE_LOCATION)&&!granted(Manifest.permission.ACCESS_COARSE_LOCATION)){call.reject("Permite el acceso a la ubicación en los ajustes de Android.");return;}
  locate(call);
 }
 private void locate(PluginCall call){
  new Handler(Looper.getMainLooper()).post(()->{
   LocationManager manager=(LocationManager)getContext().getSystemService(Context.LOCATION_SERVICE);
   if(manager==null){call.reject("El servicio de ubicación no está disponible.");return;}
   Handler handler=new Handler(Looper.getMainLooper());
   class Request implements LocationListener {
    Location best; boolean finished=false;
    final Runnable timeout=()->finish(best);
    @Override public void onLocationChanged(Location p){
     if(finished||p==null)return;
     if(best==null||p.getAccuracy()<best.getAccuracy())best=p;
     if(p.hasAccuracy()&&p.getAccuracy()<=100)finish(p);
    }
    @Override public void onProviderEnabled(String p){}
    @Override public void onProviderDisabled(String p){}
    @Override public void onStatusChanged(String p,int status,Bundle extras){}
    void finish(Location p){
     if(finished)return;finished=true;handler.removeCallbacks(timeout);
     try{manager.removeUpdates(this);}catch(Exception ignored){}
     if(p==null){call.reject("No se obtuvo señal de ubicación. Activa el GPS e inténtalo cerca de una ventana o al aire libre.");return;}
     JSObject result=new JSObject();result.put("latitude",p.getLatitude());result.put("longitude",p.getLongitude());result.put("accuracy",p.getAccuracy());call.resolve(result);
    }
   }
   Request request=new Request();boolean started=false;
   for(String provider:new String[]{LocationManager.GPS_PROVIDER,LocationManager.NETWORK_PROVIDER}){
    try{
     if(!manager.isProviderEnabled(provider))continue;
     manager.requestLocationUpdates(provider,1000L,0f,request,Looper.getMainLooper());started=true;
    }catch(Exception ignored){}
   }
   if(started)handler.postDelayed(request.timeout,25000L);else request.finish(null);
  });
 }
}
