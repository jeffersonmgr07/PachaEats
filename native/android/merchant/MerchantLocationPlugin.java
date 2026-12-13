package com.pachaeats.restaurante.qa;
import android.Manifest;
import android.content.Context;
import android.content.pm.PackageManager;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;
import com.getcapacitor.annotation.Permission;
import com.getcapacitor.annotation.PermissionCallback;

@CapacitorPlugin(name="MerchantLocation", permissions={
 @Permission(alias="location",strings={Manifest.permission.ACCESS_COARSE_LOCATION,Manifest.permission.ACCESS_FINE_LOCATION})
})
public class MerchantLocationPlugin extends Plugin {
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
