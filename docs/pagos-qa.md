# Pagos de prueba en Perú

La página clientes/pagos-qa.html es independiente y requiere una sesión de cliente de QA. No se incluye en las APK del 18 de diciembre firmadas antes de este cambio. La función pe-payments-qa usa el JWT del usuario y consulta pe_list_orders_qa sin privilegios de servicio. Solo procesa pedidos ya creados en estado pending_restaurant. No detiene el flujo de restaurante ni cobra pedidos reales.

## Mercado Pago Checkout Pro

Configurar únicamente en secretos de Supabase PE_MP_QA_ACCESS_TOKEN (credencial TEST-), PE_MP_QA_COLLECTOR_ID (ID numérico del vendedor de prueba) y PE_MP_QA_CUSTOMER_ID (UUID del cliente de prueba en Pacha Eats). Sin esos valores la función queda inactiva para pagos. Nunca introducir datos bancarios ni credenciales de producción.

1. Crear un pedido QA sin aceptarlo en restaurante. Abrir la página con el mismo usuario.
2. Preparar la preferencia y abrir el enlace sandbox en navegador externo. Usar el comprador de prueba y los medios de prueba de Mercado Pago Perú.
3. Consultar el ID de pago en la página. Validar por separado rechazo, aprobación, devolución y otra cuenta. Solo una respuesta del proveedor compatible se muestra como aprobada en pruebas.
4. Antes de producción crear una reserva de pedido previa al despacho, una preferencia reutilizable por intento y un registro transaccional que impida liquidar dos veces. Implementar webhooks autenticados con consulta al proveedor, conciliación de devoluciones y contracargos, políticas de expiración, límites y pruebas de concurrencia. La pantalla de retorno no acredita pagos.

## Yape y Plin

El contrato walletHint compara proveedor, cuenta receptora, importe en céntimos, PEN y código conservando ceros iniciales. Solo prepara la revisión. El QR, el lector y la conciliación todavía no están habilitados. Requerir consentimiento en el equipo receptor, limitar el origen a la billetera autorizada y descartar el texto original. Si falta un campo, pedir conciliación manual. Contrastar el abono con el movimiento oficial, su fecha y su identificador único en la cuenta. Registrar una operación una sola vez y auditar quién aprobó. No asumir comisión cero.
