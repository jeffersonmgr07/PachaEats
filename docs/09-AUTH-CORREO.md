# Configuración de autenticación Pacha Eats QA
Fecha: 2026-12-11.
## URL Configuration (Supabase Dashboard)
Site URL: https://jeffersonmgr07.github.io/PachaEats/preview/
Redirect URLs: agregar exactamente https://jeffersonmgr07.github.io/PachaEats/preview/clientes/login.html (no eliminar otras URLs válidas de los demás módulos).
No usar localhost como Site URL del proyecto alojado. El frontend cliente usa la URL HTTPS de preview explícitamente, incluso al registrarse desde el APK. La confirmación en navegador no crea sesión en el APK; volver a iniciar sesión allí. Cambiar configuración y frontend al dominio pachaeats.com solo después de verificar DNS/HTTPS.
## Emails
Authentication > Email Templates > Confirm signup: asunto "Confirma tu correo | Pacha Eats", HTML de supabase/templates/confirmation-es.html. No quitar {{ .ConfirmationURL }}. El servicio SMTP por defecto puede limitar personalización y destinatarios; requiere SMTP personalizado para producción. Configurar proveedor SMTP con remitente Pacha Eats <no-reply@pachaeats.com> una vez verificado el dominio. SPF/DKIM y DMARC según proveedor. No guardar contraseñas SMTP ni OAuth secrets en GitHub.
## Google
Authentication > Sign In / Providers > Google: configurar un cliente OAuth web, Client ID y Client Secret, callback autorizado https://wxuovtlutdxudjztxqog.supabase.co/auth/v1/callback; origen autorizado https://jeffersonmgr07.github.io. Probar inicio de sesión cliente desde preview. El botón se oculta en APK hasta implementar flujo nativo/deep links. No habilitar proveedores sin configuración. El perfil inicial toma nombres de metadata solo como datos de presentación, nunca como permisos. Las cuentas existentes sin nombre pueden editar Mis datos.
## Verificación
Probar con una cuenta externa, confirmar correo, verificar retorno a preview y nombre; comprobar Google y sesión en Android. Los dos clientes existentes tienen email_confirmed_at no nulo en consulta agregada; uno carece de display_name. No se modificaron registros existentes ni configuración Auth del servidor. El conector actual no expone edición de Auth URL/SMTP/templates/proveedores; requiere Dashboard o gestión autorizada.

## Piloto 8 · 19 de diciembre

Usar el asunto «Confirma tu correo en Pacha Eats» y la plantilla supabase/templates/confirmation-es.html en Confirm signup. La app envía signup_app exclusivamente para personalizar el saludo. Este dato no concede permisos. No cambiar la URL de confirmación. Verificar el envío con una dirección bajo control del equipo por cada tipo de cuenta.

La función pe-google-welcome comprueba el usuario en Supabase Auth y acepta solo cuentas Google confirmadas con menos de 12 horas. El destinatario se obtiene de la sesión validada. El registro pe_google_welcome reserva una única entrega por cuenta antes del envío. Solo el servicio tiene acceso. Un resultado incierto de SMTP requiere revisión antes de reintentar. Usar PE_WELCOME_FROM con la dirección completa de Spacemail de pachaeats.com y PE_WELCOME_SMTP_PASSWORD con la contraseña de aplicación de ese buzón. Se usa mail.spacemail.com por TLS en el puerto 465. No almacenar credenciales en el repositorio. Sin los dos secretos la bienvenida de Google queda inactiva. La plantilla de confirmación de altas por contraseña se guardó en Supabase el 19 de diciembre. Verificar la recepción con cada perfil.
