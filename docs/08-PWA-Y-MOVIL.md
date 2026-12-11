# Pacha Eats — Fase 7: instalación y preparación móvil

## PWA
La vista previa ofrece cuatro instalaciones: instalar.html, instalar-merchant.html, instalar-rider.html, instalar-admin.html. Chrome/Android: opción Instalar aplicación; Safari/iPhone: Compartir > Añadir a pantalla de inicio. Los roles siguen autorizados por Supabase; los manifiestos no otorgan permisos. La pantalla inicial es la que el navegador genera con iconos y color de marca. No se promete splash idéntico en todos los sistemas. Se requieren conexión y credenciales QA para operar.

## Compilación local (cliente QA)
- Node.js 22+; Android Studio 2025.2.1+ y SDK/JDK compatibles con Capacitor 8; para iOS macOS y Xcode 26+.
- Desde develop: npm install, npm run test:pwa, npm run native:prepare.
- Android: npm run native:android crea el proyecto si falta, prepara iconos/splash, sincroniza. npm run native:apk intenta ensamblar APK debug. Ruta esperada: android/app/build/outputs/apk/debug/app-debug.apk. No se ha compilado aquí.
- iOS: en Mac, npm run native:ios y npx cap open ios. Requiere configurar firma y permisos. No se ha compilado aquí.
- Bundle local de páginas operativas QA y assets públicos, no docs, migraciones ni repositorio. ID provisional pe.pachaeats.cliente.qa. No usa server.url ni tráfico HTTP claro. El SW no se registra en runtime nativo. Antes de producción revisar OAuth/deep links, Auth/CORS, geolocalización nativa, recursos CDN y privacidad.
- Las demás aplicaciones son PWA separadas; paquetes nativos pendientes de decisión.

## Pruebas de aceptación
1. Instalar cada rol, verificar nombre, icono, apertura y modo independiente.
2. Entrar con cuenta QA y verificar permisos de cada rol.
3. Tras primera carga, desconectar red, recargar, confirmar pantalla offline. Reconectar y reintentar. No crear pedidos ni pagos offline.
4. Actualizar SW durante una operación: no recargar sin confirmación. Verificar cachés aisladas por ruta.
5. Android: APK debug, login, GPS en primer plano, cámara/archivos y navegación. iOS: equivalentes con TestFlight tras firma.
6. Push: servidor autenticado, VAPID, suscripciones privadas por usuario/dispositivo, consentimiento, revocación al salir, envío, pruebas físicas. Receptor actual muestra solo mensaje genérico y abre ruta interna; no solicita permiso ni envía notificaciones.

Referencias: https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Guides/Making_PWAs_installable ; https://capacitorjs.com/docs/v8/getting-started/environment-setup ; https://capacitorjs.com/docs/v8/guides/splash-screens-and-icons

## GitHub Actions
Flujo Android QA en develop, disparado al modificar su configuración y scripts nativos. Ejecuta pruebas y ensambla APK debug, sin secretos, firma comercial ni publicación. El artefacto, si el job termina correctamente, se conserva siete días. Verificar el resultado en Actions antes de afirmar que hay APK.


## 2026-12-07 — Corrección SDK y primera compilación exitosa
El error `sdkmanager: command not found` del run 47742777523 se corrigió en 7866418 mediante `android-actions/setup-android@v4`, verificación del ejecutable y preparación de plataforma 36/build-tools 36.0.0. Run [47940389254](https://github.com/jeffersonmgr07/PachaEats/actions/runs/47940389254) terminó success; PWA, SDK, ensamblado y subida correctos. Artefacto [16112883952](https://github.com/jeffersonmgr07/PachaEats/actions/runs/47940389254/artifacts/16112883952) 31.47 MB comprimido, vence 2026-12-14. Es APK debug, no firma comercial. Validar instalación y Auth/GPS/archivos en dispositivo; no se ha realizado. El bundle posterior incorpora libro-reclamaciones.html; run 47940778921 iniciado, resultado pendiente al registrar.


## 2026-12-09 — Fase 7 ampliada: cuatro aplicaciones Android y web
Se conserva una sola base Supabase y el frontend web. Identidades QA independientes: com.pachaits.cliente.qa, com.pachaits.restaurante.qa, com.pachaits.repartidor.qa y com.pachaits.admin.qa. Entrada nativa por rol mediante server.appStartPath; paquete local sin server.url ni tráfico claro. CI matricial con cuatro trabajos aislados, prueba de identidad y firma debug, artefactos separados; ejecución 48363768085 iniciada, verificar resultado antes de afirmar que existen cuatro APK. Las páginas HTML administrativas se excluyen de los paquetes no admin; autorización real sigue en Supabase. Centro público descargas.html con tres portales web/PWA, sin enlaces a admin ni APK inexistentes. Publicación solo en main/preview. Los ID con sufijo .qa son para pruebas, no son los IDs comerciales. Pendientes: Firebase FCM (cuatro registros, google-services.json por aplicación, credencial servidor segura), registro/revocación de dispositivos, outbox y Realtime, GPS background/radios 3/5/7 km propuestos, alarma, aceptación automática, impresión, Radar, seguimiento y PIN, firma comercial y AAB para Play, dominio y APK firmados para web. No se cambian comisiones, datos ni radios vigentes. La fase 7 se subdivide; dependencias fases 2–5 requieren pruebas adicionales; no se reinicia ni se declara cierre. Se requieren pruebas de dispositivo y nuevo entorno de producción antes del lanzamiento.


## 2026-12-11 — Identidad definitiva y Firebase CLI
Marca oficial Pacha Eats; dominio previsto pachaeats.com (no configurado todavía). Se sustituyen los identificadores QA com.pachaits.* por com.pachaeats.cliente.qa, com.pachaeats.restaurante.qa, com.pachaeats.repartidor.qa y com.pachaeats.admin.qa en scripts, configuración Capacitor, CI y tests. Los paquetes anteriores no se actualizan en sitio: nueva instalación con nuevo ID. La compilación comercial usará los IDs sin .qa y firma comercial; pendiente. El usuario mostró confirmación de Firebase CLI autenticada en Codex con acceso al proyecto existente pachaeats-bf627, número 1011141839125, estado ACTIVE; no se verificó directamente desde este chat ni se registraron apps. Verificar apps:list y reutilizar registros coincidentes, confirmar FCM HTTP v1; obtener google-services.json por rol, integrar plugin Android y envío desde backend seguro. No subir claves de cuentas de servicio ni tokens OAuth a GitHub; mantener Spark y Supabase como único backend de negocio. No se modificó Supabase ni la web publicada. CI de paquetes corregidos: verificar run del commit a780f893bd78500290ac99ab39e6c4590439af74.


### Verificación de compilación e informe Firebase (2026-12-11)
Run [48824488117](https://github.com/jeffersonmgr07/PachaEats/actions/runs/48824488117) finalizado success en los cuatro jobs, verificación de paquetes y firma debug superada. Artefactos: customer 16544667162, merchant 16544917034, rider 16543974343, admin 16545230213; vencen 2026-12-18. No incluyen FCM ni se han probado físicamente. Según informe de Codex compartido por el propietario, los cuatro paquetes com.pachaeats.*.qa ya fueron registrados en pachaeats-bf627; FCM HTTP v1 habilitado y cuatro google-services.json descargados fuera del repositorio. En este chat no hay acceso directo a Firebase ni a esos archivos. Siguiente paso: entregar los cuatro archivos de configuración cliente por rol, validar proyecto y package_name exactos, integrar SDK/plugin Android y registro privado de tokens por sesión/rol; enviar desde Supabase mediante credencial restringida guardada exclusivamente como secreto backend. No reutilizar ni copiar el código OAuth de la captura; no pedir claves privadas por chat. No habilitar servicios de pago. Prueba primero con dispositivo QA autorizado y después eventos de pedido. No hay cambios de configuración Firebase realizados desde este chat.


## 2026-12-11 — SDK FCM Android QA y diagnóstico de recepción
Se verificaron los cuatro JSON cliente del commit 584304d: proyecto pachaeats-bf627, número 1011141839125 y exactamente un cliente coincidente por paquete; algunos archivos incluyen otros clientes válidos del mismo proyecto. No se imprimieron API keys. Se añadió @capacitor/push-notifications 8.0.0, validador scripts/firebase-config.mjs, copia por rol a android/app/google-services.json antes del sync, control del ID nativo, diagnóstico firebase-diagnostico.html y enlace solo en bundle Android QA. Diagnóstico solicita permiso explícito, crea canal pe_qa_test, registra FCM, permite copiar token localmente para una prueba en Firebase Console y desactivar registro; no persiste ni manda token a Supabase, no contiene datos de pedidos y no registra tokens en logs. Añadidas pruebas de configuración y verificación CI de recursos Google Services. Commit CI c2af4a8fa4e53d8a513c541ed89caddb6c704d36, compilación pendiente de comprobar. Se mantiene web/PWA publicada intacta y sin cambios en Supabase. Pendiente registro seguro de dispositivos asociado a sesión, revocación en logout, Edge Function/outbox FCM HTTP v1 con cuenta de servicio de alcance mínimo en Supabase Secrets, eventos reales de pedidos y pruebas físicas de recepción. No habilitar Firestore ni servicios de pago. La pantalla QA no es configuración comercial definitiva.
