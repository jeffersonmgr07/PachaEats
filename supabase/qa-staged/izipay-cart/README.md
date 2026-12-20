# Izipay: checkout de carrito QA

Estado al 20/12/2026: solo TEST. No habilitar cobros reales.

- Pago aislado S/25: confirmado por Izipay en TEST y registrado como paid en Supabase.
- Migración izipay_cart_qa_reservations instalada; RLS y permisos comprobados. Prueba SQL en transacción revertida: cálculo de importe, rechazo de importes incorrectos y modo producción, reserva única, confirmación repetida sin duplicar pedido y recuperación por referencia. No dejó pedidos ficticios.
- Función pe-izipay-qa v3 desplegada. Mantiene IPN existente y pago aislado; agrega checkout de carrito. PE_IZI_CART_QA_ENABLED=1 confirmado por titular. Acceso limitado a cuenta QA y Jijunas (prueba).
- Seis pruebas locales aprobadas (validación de firma/payload y API simulada). `node --test izipay.test.mjs edge.test.mjs` ejecuta pruebas, requiere Node con stripTypeScriptTypes. Las pruebas de proveedor simulan la respuesta; no sustituyen el pago TEST integral.
- Pantalla separada publicada en main y accesible: https://pachaeats.com/preview/checkout-izipay-qa.html. No reemplazó checkout oficial ni APK.

## Pendientes
1. Probar carrito real en TEST: cuenta QA, Jijunas (prueba), mínimo S/20, recojo local, tarjeta de prueba oficial. Comprobar IPN firmado y un único pedido pendiente del restaurante. Probar rechazo, abandono, recarga y reembolso/conciliación.
2. Validar integración móvil Android y recompilar APK únicamente tras prueba integral satisfactoria.
3. Confirmar con Izipay habilitación de billeteras y aprobación del modelo de negocio marketplace; comprobar requisitos comerciales y fiscales antes de producción. Mantener Yape/Plin pospuestos.

Seguridad: sin claves privadas en el navegador; el resultado del cliente no confirma pagos. Una reserva incierta se concilia antes de reintentar. Las transacciones tardías o con importe no coincidente no crean automáticamente pedidos. Mantener ambientes TEST y producción separados.
