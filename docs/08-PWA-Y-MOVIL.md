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
