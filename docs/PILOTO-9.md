# Pacha Eats · Piloto 9 · 19 de diciembre de 2026

## Notas del manual

- **Clientes.** En Mis direcciones, permite el acceso a ubicación y verifica el marcador. Si hay poca precisión, toca el mapa. Agrega productos del mismo local hasta reunir S/ 20 sin envío. La advertencia temporal indica el importe faltante.
- **Entrega.** En el resumen, toca el lápiz y guarda otro número si lo necesitas. También puedes cambiarlo en Mis pedidos mientras la entrega siga activa. El cambio pertenece al pedido. Para recojo no aparece la tarjeta.
- **Pago.** Usa una cuenta de cliente habilitada. Toca Confirmar pedido. Completa Checkout Pro con datos ficticios de comprador y tarjeta de prueba de Perú. Regresa y pulsa Consultar pago si continúa pendiente. No repitas un pago en revisión.
- **Repartidores.** Registra nombres, apellidos, celular, foto de perfil e identidad. Para auto o moto agrega placa, licencia y SOAT. Usa imágenes ficticias durante el piloto. Permite las notificaciones en Android para recibir avisos de la revisión. Abre la observación para corregir la foto. Espera a ver En línea antes de esperar ofertas. En camino, llama o abre WhatsApp desde el pedido asignado.
- **Administración.** Revisa las fotos con la cuenta protegida por verificación en dos pasos. Acepta cada documento obligatorio o indica una corrección. Guarda la revisión de seguridad y placa cuando corresponda. Aprobar y habilitar repartidor sigue siendo una acción manual. Antecedentes, propiedad y otros documentos son adicionales.
- **Restaurantes.** Revisa la recepción del pedido después de la acreditación y prueba la alarma con la pantalla bloqueada.

## Notas técnicas

- La rama de entrega conserva los paquetes y certificados. La fuente Android de esta compilación es 501a7cd6e777de4361689fb7ed1dc84e6a13d997. Las firmas públicas se combinan con los binarios originales de Actions y se validan por SHA-256. Las claves privadas quedan fuera del repositorio.
- Supabase valida la cuenta en pe_checkout_qa_testers. La función pe-checkout-qa usa la sesión autenticada para reservar y comprobar la propiedad. El webhook verifica firma y consulta la orden del proveedor. Continúan los controles de vendedor de prueba, monto, moneda, identificador, vigencia e idempotencia. Android abre una pestaña personalizada del navegador con la dirección validada de Mercado Pago. No se habilitaron pagos reales.
- La migración pilot_delivery_review conserva la aprobación con segundo factor y limita el bloqueo documental según vehículo. Los avisos de documentos usan el evento informativo rider_observation y el canal pe_application_notices_v1. Se conserva el sonido normal definido por Android y el canal de pedidos independiente.
- pe_order_contact_pilot bloquea la fila del pedido para editar, exige propietario y entrega activa. La lectura del repartidor continúa restringida al asignado en camino. La función de cierre existente elimina el contacto temporal al finalizar.
- Clientes reutiliza el complemento Android de ubicación de Restaurantes. La web usa geolocalización del navegador. Se conserva Leaflet. Repartidores mantiene su servicio nativo. Se retiraron las reglas globales que sobrescribían los interruptores existentes.

## Verificación

Pasaron 144 pruebas de Node, incluidas 15 de PWA. Parte de la nueva cobertura comprueba la estructura del código. En Chromium móvil simulado se ejercitaron los controles, el contacto válido e inválido, la advertencia del mínimo y una observación documental. Las cuatro compilaciones de Android y la verificación de certificados pasaron.

Las pruebas SQL con reversión cubrieron reservas de recojo y delivery, mínimo, bloqueo sin pago, repetición de pago, contacto alternativo, altas de bicicleta y moto y solicitud de documentos adicionales antes y después de aprobar. No se enviaron pedidos reales.

Falta verificar en teléfonos la apertura y vuelta de Checkout Pro, acreditación y notificación al comercio, precisión GPS de las tres apps, permisos Android y sonidos, cámara, teclado del modal, controles en las cuatro apps y contacto del repartidor. No habilitar cobros reales hasta cerrar la prueba integral.
