# Carrito, cobro y liquidación de prueba

La integración del carrito usa pe-checkout-qa. La página antigua clientes/pagos-qa.html solo sirve para diagnóstico de pedidos ya creados. No acredita compras del carrito. La versión pública y las instalaciones anteriores conservan su propio flujo.

## Activación

1. En Pacha Eats, Mercado Pago Developers, seleccionar Webhooks en modo de prueba y el evento de órdenes de Checkout Pro Orders. Usar https://wxuovtlutdxudjztxqog.supabase.co/functions/v1/pe-checkout-qa/webhook
2. Guardar la clave de firma de prueba como PE_MP_QA_WEBHOOK_SECRET en los secretos de Supabase. No colocarla en el frontend, el repositorio ni en parámetros de URL.
3. El servicio verifica la firma con Web Crypto y una tolerancia de cinco minutos. Ignora importes y estados enviados por el cliente o el cuerpo del aviso. Consulta la orden con la credencial del vendedor de prueba. La ruta de carrito usa el JWT del cliente y Auth. El receptor de avisos autentica mediante firma, por lo que el gateway no exige JWT para esta función.
4. Usar solo la cuenta de cliente autorizada en la tabla privada y en el secreto correspondiente. El sistema controla la dirección, precio de productos, opciones, envío, total y coincidencia del vendedor. Cada solicitud tiene una referencia estable. El pago abre una página externa y mantiene todos los parámetros del enlace.
5. Antes de la acreditación no debe aparecer una orden de esa reserva en el restaurante. Pagar con tarjeta ficticia. Con el carrito cerrado comprobar si el aviso firmado habilita exactamente un pedido. Volver al carrito y consultar el pago. Debe abrir el mismo pedido y conservar un carrito diferente.
6. Completar entrega y revisar private.pe_checkout_qa_merchant_ledger. La venta se reconcilia por ID de orden de Mercado Pago, referencia del pago e ID interno. La comisión, IGV y neto proceden del cálculo previo de QA. El informe no incorpora gastos reales del procesador ni envía dinero.

## Alcance

La migración de QA y supabase/tests/checkout-orders-qa.sql validan el recorrido transaccional con una cuenta sintética y rollback. La prueba presupone a Jijunas abierto, con el producto La Clásica disponible. La función de QA rechaza credenciales reales y órdenes de producción. La simulación de un evento sin orden vinculada no acredita pedidos.

No ejecutar supabase/release/paid-orders.sql para Orders. Es un borrador anterior al cambio de API. Antes del corte real hay que separar cuentas y notificaciones de prueba, reemplazar el borrador por el flujo de Orders de producción, deshabilitar la vía directa anterior para todos los pedidos, probar devoluciones y atender pagos tardíos y contracargos. El entorno de prueba no cambia automáticamente una liquidación ya contabilizada si llega una devolución posterior. Las compilaciones de distribución permanecen sin firma y sin cobros hasta la validación de producción.

## Verificación del 18 de diciembre de 2026

El simulador de Mercado Pago envió order.processed con el ID original en mayúsculas. La versión 4 de pe-checkout-qa verificó la firma y respondió HTTP 200. El verificador admite la representación en minúsculas y la original, siempre con la misma comprobación HMAC, identificador de solicitud y ventana temporal. Una solicitud sin firma para la misma orden recibió HTTP 401.

La orden de S/ 26 se había creado por separado. No había reservas vinculadas y el aviso no generó pedidos. Sigue pendiente comprobar los pasos 5 y 6 con un carrito de prueba.
