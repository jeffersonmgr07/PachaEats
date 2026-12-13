package com.pachaeats.repartidor.qa;
import android.app.*;
import android.content.*;
import android.content.pm.ServiceInfo;
import android.location.*;
import android.os.*;
import org.json.JSONObject;
import java.net.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.*;

public class RiderLocationService extends Service implements LocationListener {
    private static final String ENDPOINT="https://wxuovtlutdxudjztxqog.supabase.co/rest/v1/rpc/pe_rider_native_report_qa";
    private static final String CHANNEL="pe_rider_location_v1";
    private static final int NOTIFICATION=72104;
    public static volatile boolean running=false;
    private final Handler handler=new Handler(Looper.getMainLooper());
    private final ExecutorService io=Executors.newSingleThreadExecutor();
    private LocationManager manager;
    private Location latest;
    private String capability,apiKey;
    private boolean sending=false,ending=false;
    private long started;
    private final Runnable tick=new Runnable(){public void run(){
        if(ending||!running)return;
        long now=SystemClock.elapsedRealtime();
        boolean fresh=latest!=null && latest.hasAccuracy() && latest.getAccuracy()<=150f && now-latest.getElapsedRealtimeNanos()/1000000L<=60000L;
        if(fresh&&!sending){
            final Location l=new Location(latest);sending=true;
            io.execute(()->{int result=report(true,l);handler.post(()->{sending=false;if(result==0&&!ending)finish(false);});});
        } // Keep requesting fresh GPS; the backend expires unavailable riders after two minutes.
        handler.postDelayed(this,20000L);
    }};
    @Override public IBinder onBind(Intent i){return null;}
    @Override public int onStartCommand(Intent intent,int flags,int startId){
        if(intent==null){stopSelf();return START_NOT_STICKY;}
        if("pe.STOP".equals(intent.getAction())){getSharedPreferences("pe_rider_availability",0).edit().putBoolean("wanted",false).apply();finish(true);return START_NOT_STICKY;}
        if(!"pe.START".equals(intent.getAction())||running||ending){return START_NOT_STICKY;}
        capability=intent.getStringExtra("capability");apiKey=intent.getStringExtra("apiKey");
        if(capability==null||!capability.matches("[a-f0-9]{64}")||apiKey==null||!apiKey.startsWith("sb_publishable_")){stopSelf();return START_NOT_STICKY;}
        try{
            Notification note=notification();
            if(Build.VERSION.SDK_INT>=29)startForeground(NOTIFICATION,note,ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION);else startForeground(NOTIFICATION,note);
            running=true;started=SystemClock.elapsedRealtime();manager=(LocationManager)getSystemService(LOCATION_SERVICE);
            boolean requested=false;
            for(String provider:new String[]{LocationManager.GPS_PROVIDER,LocationManager.NETWORK_PROVIDER}){
                try{if(manager.isProviderEnabled(provider)){manager.requestLocationUpdates(provider,10000L,0f,this,Looper.getMainLooper());requested=true;}}catch(IllegalArgumentException ignored){}
            }
            if(!requested){finish(true);return START_NOT_STICKY;}
            handler.post(tick);
        }catch(Exception ignored){finish(true);}
        return START_NOT_STICKY;
    }
    private Notification notification(){
        NotificationManager nm=getSystemService(NotificationManager.class);
        if(Build.VERSION.SDK_INT>=26){NotificationChannel ch=new NotificationChannel(CHANNEL,"Disponibilidad y GPS",NotificationManager.IMPORTANCE_LOW);ch.setDescription("Ubicación mientras estás conectado a Pacha Eats");nm.createNotificationChannel(ch);}
        Intent open=new Intent(this,MainActivity.class);open.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP);
        PendingIntent content=PendingIntent.getActivity(this,1,open,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
        PendingIntent stop=PendingIntent.getService(this,2,new Intent(this,RiderLocationService.class).setAction("pe.STOP"),PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE);
        Notification.Builder b=Build.VERSION.SDK_INT>=26?new Notification.Builder(this,CHANNEL):new Notification.Builder(this);
        return b.setSmallIcon(android.R.drawable.ic_menu_mylocation).setContentTitle("Pacha Eats · Repartidor conectado").setContentText("GPS activo para recibir servicios cercanos").setContentIntent(content).setOngoing(true).setOnlyAlertOnce(true).addAction(new Notification.Action.Builder(null,"Desconectarme",stop).build()).build();
    }
    @Override public void onLocationChanged(Location l){if(!ending && l!=null && l.hasAccuracy() && l.getAccuracy()<=150f)latest=new Location(l);}
    @Override public void onProviderEnabled(String p){}
    @Override public void onProviderDisabled(String p){}
    @Override public void onStatusChanged(String p,int status,Bundle extras){}
    // 1 accepted, 0 revoked/invalid, -1 temporary failure. No coordinates or capabilities in logs.
    private int report(boolean online,Location l){
        if(capability==null||apiKey==null)return 0;
        HttpURLConnection c=null;
        try{
            JSONObject body=new JSONObject();body.put("p_cap",capability);body.put("p_online",online);
            body.put("p_lat",online?l.getLatitude():JSONObject.NULL);body.put("p_lng",online?l.getLongitude():JSONObject.NULL);
            c=(HttpURLConnection)new URL(ENDPOINT).openConnection();c.setConnectTimeout(6000);c.setReadTimeout(7000);c.setInstanceFollowRedirects(false);c.setRequestMethod("POST");c.setRequestProperty("apikey",apiKey);c.setRequestProperty("Content-Type","application/json");c.setDoOutput(true);
            try(OutputStream out=c.getOutputStream()){out.write(body.toString().getBytes(StandardCharsets.UTF_8));}
            int code=c.getResponseCode();if(code==400||code==401||code==403)return 0;if(code!=200)return -1;
            try(InputStream in=c.getInputStream();ByteArrayOutputStream bytes=new ByteArrayOutputStream()){byte[] buf=new byte[256];int n;while((n=in.read(buf))!=-1 && bytes.size()<512)bytes.write(buf,0,n);return "true".equals(bytes.toString("UTF-8").trim())?1:0;}
        }catch(Exception ignored){return -1;}finally{if(c!=null)c.disconnect();}
    }
    private void finish(boolean notify){
        if(ending)return;ending=true;handler.removeCallbacks(tick);
        if(manager!=null){try{manager.removeUpdates(this);}catch(Exception ignored){}}
        if(notify&&capability!=null){io.execute(()->{report(false,null);handler.post(()->stopSelf());});}
        else stopSelf();
    }
    @Override public void onDestroy(){running=false;ending=true;handler.removeCallbacksAndMessages(null);if(manager!=null){try{manager.removeUpdates(this);}catch(Exception ignored){}}io.shutdownNow();capability=null;apiKey=null;stopForeground(true);super.onDestroy();}
}
