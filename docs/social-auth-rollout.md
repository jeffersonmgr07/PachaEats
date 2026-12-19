# Acceso social y MFA — preparación de QA

## Matriz
- Clientes: correo, Google, Facebook. TikTok tiene interruptor desactivado.
- Restaurantes: correo, Google; continúa requiriendo asignación de local.
- Repartidores: correo, Google; continúan solicitud y aprobación documental.
- Administración: correo/contraseña, TOTP y autorización del servidor.

## Activación externa (no guardar secretos en Git)
1. Google Cloud Console: crear OAuth Client ID tipo Web, configurar consentimiento y dominio. Facebook: crear app de Meta, añadir Facebook Login, política de privacidad y completar requisitos de publicación. En ambos usar como callback autorizado:
   https://wxuovtlutdxudjztxqog.supabase.co/auth/v1/callback
2. Supabase > Authentication > Sign In / Providers: habilitar Google y Facebook con sus identificadores y secretos. No publicar secretos en el repositorio ni la APK.
3. Authentication > URL Configuration: agregar las URLs exactas realmente servidas por la web (conservar redirecciones existentes). Para preview:
   - https://pachaeats.com/preview/clientes/login.html
   - https://pachaeats.com/preview/restaurantes/portal.html
   - https://pachaeats.com/preview/repartidores/login.html
   - incluir variantes de next=orders, next=addresses, next=addresses-cart en clientes si se usan.
   - repetir para el preview de GitHub Pages mientras siga activo.
   - com.pachaeats.cliente.qa://auth/callback
   - com.pachaeats.restaurante.qa://auth/callback
   - com.pachaeats.repartidor.qa://auth/callback
4. Android usa navegador externo y PKCE, código de un uso, sin tokens en el deep link. Confirmar compilación, retorno con app activa y cerrada, cancelación, expiración, cuenta incorrecta, rechazo de rol y persistencia de sesión. iPhone: validar Safari/PWA; no se afirma soporte OAuth en una APK/iOS nativa.
5. TikTok Login Kit requiere registro, revisión y credenciales. TikTok no entrega correo en user.info.basic; sus respuestas y parámetros requieren comprobar compatibilidad con un proveedor personalizado Supabase o un adaptador backend. No habilitar socialTikTokEnabled hasta validar el proveedor custom:tiktok y completar verificación del correo del cliente; nunca fabricar correos ni vincular cuentas por nombre.
6. Administrador: habilitar TOTP de Supabase, desplegar y probar la interfaz en QA con el RPC de elegibilidad. El archivo docs/security/admin-mfa-reviewed-rollout.sql es un borrador de aplicación coordinada, no una migración aplicada. Preparar recuperación segura y probar AAL1/AAL2 con sesión de contraseña antes de bloquear acceso en vivo. Las páginas y RPC administrativos deben rechazar AAL1 y accesos OAuth. No publicar una APK admin hasta que servidor y frontend sean compatibles.

## Validación
- Revisar que las cuentas sociales nuevas sean customer por el trigger de altas.
- Comprobar Google/Facebook en registro e inicio; retorno de cliente al flujo original.
- Comprobar que cuenta de restaurante no asignada no pueda administrar locales y repartidor pendiente no pueda entregar.
- Confirmar vinculación de identidad solo con correo verificado y que no existan duplicados.
- Revisar política de recuperación y revocación MFA.
- Ejecutar npm test, npm run test:pwa, compilar las cuatro APK y comprobar instalación/actualización con firma estable.
- El código de la rama es preparación: no se considera operativo sin credenciales, QA funcional y aprobación del despliegue.

## Piloto Android del 19 de diciembre de 2026

Los tres paquetes de acceso social mantienen sus identificadores oficiales. En el piloto los enlaces de retorno usan los tres esquemas con sufijo .qa autorizados arriba. Supabase envía los esquemas sin sufijo a la página de inicio web. Antes de generar una versión de producción, autorizar y comprobar com.pachaeats.cliente://auth/callback, com.pachaeats.restaurante://auth/callback y com.pachaeats.repartidor://auth/callback. Conservar los anteriores mientras existan instalaciones del piloto. Evitar instalar simultáneamente versiones QA antiguas que registran los mismos esquemas.

Probar en Android el regreso desde Google con cada aplicación abierta y cerrada, la persistencia al reabrir y el destino del cliente. El nombre del dominio de autenticación mostrado por Google es independiente de la redirección a Android.
