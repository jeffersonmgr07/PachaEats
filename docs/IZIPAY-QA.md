# Izipay Smartform — fase QA independiente
Nunca guarda información de tarjetas, no modifica pedidos, saldos ni Mercado Pago. Solamente modo TEST con monto fijo de S/ 25.00. La pantalla es `clientes/izipay-qa.html`; usa la sesión cliente de Pacha Eats. No publicar en APK de producción.
    
1. En Supabase Edge Functions → Secrets, configurar directamente en el panel:
   - PE_IZI_QA_SHOP_ID: identificador de tienda (no ID de usuario Back Office).
   - PE_IZI_QA_API_PASSWORD: contraseña REST de TEST, no la clave del formulario ni clave HMAC. No compartirla.
   - PE_IZI_QA_PUBLIC_KEY: clave pública REST de TEST.
   - PE_IZI_QA_ENABLED: 1, solo después de revisar la configuración.
   - PE_MP_QA_CUSTOMER_ID: reutiliza el ID ya configurado de la cuenta cliente QA. No modificar su valor.
2. Aplicar la migración QA y desplegar `pe-izipay-qa` con verificación JWT de gateway deshabilitada (la función valida sesión mediante Auth y firma en webhook). URL de notificación al final del pago en formato API REST, únicamente TEST: `https://wxuovtlutdxudjztxqog.supabase.co/functions/v1/pe-izipay-qa/webhook`.
3. En una vista previa de la app en un origen permitido, abrir `clientes/izipay-qa.html` con la sesión del cliente QA. Usar tarjeta oficial de prueba; contrastar métodos habilitados por comercio.
4. Confirmar el pago en Back Office TEST y visualizar confirmación IPN aunque se cierre la pantalla. Probar firma inválida, estado no pagado, webhook repetido, monto incorrecto, y separación entre TEST/PRODUCTION. Ejecutar `node --test supabase/functions/pe-izipay-qa/izipay.test.mjs`.
5. No habilitar producción, QR o medios de pago hasta verificar contrato, permisos comerciales, integración real y pruebas extremo a extremo. La fase siguiente conectará la orden e idempotencia de negocio y verificará retorno en web/Android.
    
Documentación: https://secure.micuentaweb.pe/doc/es-PE/rest/V4.0/javascript/redirection/quick_start_smartform.html
IPN: https://secure.micuentaweb.pe/doc/es-PE/guides/ipn/index.html
