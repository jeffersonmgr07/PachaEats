// Install an audible default Android channel for FCM, including Firebase Console messages.
import {readFileSync,writeFileSync} from 'node:fs';
import {join} from 'node:path';
export const channels=Object.freeze({merchant:'pe_merchant_orders_v4',rider:'pe_rider_offers_v4'});
export function configureAndroidChannel(nativeDir,appId,role){
 const id=channels[role];if(!id)return;
 const name=role==='merchant'?'Pedidos de restaurantes':'Servicios de reparto';
 const manifest=join(nativeDir,'app','src','main','AndroidManifest.xml');
 let xml=readFileSync(manifest,'utf8');
 const meta='<meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="'+id+'" />';
 const pattern=/<meta-data\s+[^>]*android:name="com\.google\.firebase\.messaging\.default_notification_channel_id"[^>]*\/>/;
 if(pattern.test(xml))xml=xml.replace(pattern,meta);else{if(!xml.includes('</application>'))throw Error('Android application element missing');xml=xml.replace('</application>','    '+meta+'\n    </application>');}
 writeFileSync(manifest,xml);
 const file=join(nativeDir,'app','src','main','java',...appId.split('.'),'MainActivity.java');
 let java=readFileSync(file,'utf8');
 const method=`// PE_CHANNEL_BEGIN
    @Override
    public void onCreate(android.os.Bundle state) {
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            android.app.NotificationManager nm = getSystemService(android.app.NotificationManager.class);
            // Ordinary application notices: independent from high-priority work alarms.
            if (nm != null && nm.getNotificationChannel("pe_application_notices_v1") == null) {
                android.app.NotificationChannel notice = new android.app.NotificationChannel("pe_application_notices_v1", "Avisos de solicitud", android.app.NotificationManager.IMPORTANCE_DEFAULT);
                notice.setDescription("Actualizaciones de solicitud y otros avisos informativos");
                notice.enableVibration(false);
                notice.setLockscreenVisibility(android.app.Notification.VISIBILITY_PRIVATE);
                android.media.AudioAttributes normal = new android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION).setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION).build();
                notice.setSound(android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_NOTIFICATION), normal);
                nm.createNotificationChannel(notice);
            }
            if (nm != null && nm.getNotificationChannel("${id}") == null) {
                android.app.NotificationChannel old = nm.getNotificationChannel("${id.replace('_v4','_v3')}");
                int importance=old==null?android.app.NotificationManager.IMPORTANCE_HIGH:old.getImportance();
                android.app.NotificationChannel ch = new android.app.NotificationChannel("${id}", "${name}", importance);
                ch.setDescription("Alertas de trabajo Pacha Eats; volumen de alarmas y permisos según Android");
                if(old==null||old.shouldVibrate()){ch.setVibrationPattern(new long[]{0,650,180,650,180,650,300,900});ch.enableVibration(true);}else ch.enableVibration(false);
                ch.setLockscreenVisibility(android.app.Notification.VISIBILITY_PRIVATE);
                android.media.AudioAttributes attrs = new android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_ALARM).setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION).build();
                android.net.Uri standard=android.net.Uri.parse("android.resource://" + getPackageName() + "/raw/pe_order_ring");
                ch.setSound(old==null?standard:old.getSound(),old==null?attrs:old.getAudioAttributes());
                nm.createNotificationChannel(ch);
            }
        }
        super.onCreate(state);
    }
    // PE_CHANNEL_END`;
 if(java.includes('// PE_CHANNEL_BEGIN'))java=java.replace(/\/\/ PE_CHANNEL_BEGIN[\s\S]*?\/\/ PE_CHANNEL_END/,method);
 else {if(/\bonCreate\s*\(/.test(java))throw Error('Existing MainActivity onCreate: integrate channel manually');const start=/class\s+MainActivity\s+extends\s+BridgeActivity\s*\{/;if(!start.test(java))throw Error('Unexpected MainActivity');java=java.replace(start,m=>m+'\n    '+method+'\n');}
 writeFileSync(file,java);
}

