# Distribución manual Android y cobro previo

Las cuatro identidades de producción están registradas en pachaeats-bf627. La ejecución 50395633688 valida paquetes sin firma, identificadores de Firebase y ausencia del indicador de depuración. Usa la configuración pública compartida del proyecto con los identificadores registrados. Pendiente probar FCM y registrar las huellas de producción para cada aplicación y sus redirecciones de acceso. No reutilizar claves de QA. Mantener la clave de firma bajo custodia del titular para conservar la continuidad con Google Play.

## Cobro y despacho

El único medio previsto es Mercado Pago en PEN. La cuenta del titular recibiría el total y el titular liquidaría a cada restaurante. Confirmar con Mercado Pago que esa modalidad está habilitada para este negocio antes de procesar dinero de terceros. No hay reparto automático del importe.

El archivo supabase/release/paid-orders.sql se ensaya en una transacción con supabase/tests/paid-orders-rollback.sql y ROLLBACK. No instalar en la base compartida de QA. El script revoca la creación directa y exige una reserva pagada para cada nuevo pedido. Las funciones son privadas. Falta conectar el adaptador autenticado que fija el receptor, conserva la identidad del comprador y genera una preferencia única para la reserva. El webhook debe verificar firma y vigencia, consultar el pago por ID en Mercado Pago y entregar únicamente la respuesta verificada al procedimiento. No aceptar importes, identidad del cobrador ni confirmaciones del móvil.

## Antes de entregar APK

- Aislar datos, cuentas y dispositivos operativos. Revisar precios, cobertura, horarios y datos ficticios. Desactivar simulaciones y comprobar políticas y documentos antes de recibir datos reales.
- Completar la prueba de pago y la conciliación de rechazos, expiraciones, pagos duplicados, reembolsos y liquidaciones. Si no se puede crear el pedido tras un pago, registrar el caso y resolver la devolución.
- Conectar la pantalla de pago. Actualmente la compilación de distribución corta el envío directo de QA. No distribuir estos binarios.
- Verificar en celulares el pedido pagado, la alarma, aceptación, GPS y entrega con PIN. Firmar en entorno privado y verificar actualización e integridad antes de proporcionar enlaces.
