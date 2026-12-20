# Izipay: checkout de carrito QA (pendiente de validación integral)

No activar producción. Este directorio es staging y **no** una migración automática. La función de S/25 ya desplegada conserva su comportamiento.

## Prueba y orden de despliegue
1. Validar primero la pantalla aislada /preview/clientes/izipay-qa.html con la cuenta de cliente QA y los datos oficiales TEST. Confirmar webhook firmado y estado paid en Supabase.
2. Revisar y probar migration.sql en una base de desarrollo antes de aplicar: exige cuenta QA, carrito cotizado, reserva única y guard de pedidos; no altera datos de producción ni permite pedido sin confirmación. Probar rechazo, repetición, monto alterado, vencimiento, carreras MP/Izipay y recuperación tras recarga.
3. Sustituir los archivos de la función pe-izipay-qa por index.ts e izipay.mjs, únicamente después de la migración QA y con PE_IZI_CART_QA_ENABLED deshabilitado inicialmente. Configurar URL IPN TEST existente. Mantener JWT de usuario verificado en acciones de cliente; IPN con HMAC validado y contraseña REST TEST en servidor.
4. Habilitar PE_IZI_CART_QA_ENABLED=1 solo para prueba autorizada. Publicar checkout-izipay-qa.html y sus JS con orden y entorno QA. Probar ciclo completo y reconciliación, incluidos rechazo/reembolso. No publicar como checkout oficial antes de estas comprobaciones.
5. Solicitar a Izipay aprobación de los medios de pago (tarjeta, Yape/Plin si habilitados) y el modelo marketplace. Activar RUC y comprobantes, titular, Libro formal y políticas definitivas antes de cobros comerciales.

Seguridad: sin claves privadas en navegador; sin aceptar respuesta de cliente como confirmación, sin generar dos sesiones ante una respuesta incierta, sin registrar pedidos por transacciones tardías o monto no coincidente. Una reserva incierta requiere conciliación manual. Este staging todavía no ha sido ejecutado sobre Postgres ni probado con una transacción real TEST de Izipay; los tests locales cubren solo validación de payload/firma.
