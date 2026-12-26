# Pacha Eats 1.1.3 · 26 de diciembre de 2026

[Portal de descargas](https://descargas.pachaeats.com/) · [Publicación Android](https://github.com/jeffersonmgr07/PachaEats/releases/tag/android-1.1.3) · 12:28 p. m. de Lima · versión interna 11004.

Las cuatro APK se distribuyen con sus certificados originales. El catálogo de producción devolvió cero comercios disponibles en esta revisión. No se realizaron cobros ni transferencias. Los datos de prueba siguen fuera del catálogo público.

## Guía por rol

- Clientes. En Configuración activa los avisos y acepta el permiso de Android. Un pedido con recojo muestra un intervalo inicial de 15 a 20 minutos desde la aceptación. Espera la confirmación de que ya está listo. Al tocar el aviso se abre el seguimiento. Para solicitar ayuda usa Soporte y conserva el número del caso.
- Restaurantes. Actualiza la aplicación sin desinstalar la anterior. En Configuración del local abre Notificaciones y sonido. El interruptor ahora comparte la sesión del local. Si Android impide activarlo, revisa los permisos de la aplicación. Comprobar sonido reproduce audio local. Para validar el aviso hace falta recibir un pedido. Al marcar Listo, el sistema encola el aviso de recojo. Verifica el abono en Finanzas.
- Repartidores. En Servicios, con permiso de ubicación, el mapa busca locales a 7 km en línea recta. Si falta un logo verás una inicial. La actualización automática funciona mientras la sección está visible. También puedes actualizar manualmente. La consulta del mapa no activa la disponibilidad para repartir.
- Administración. Revisa las incidencias en el panel. Amplía cada una para ver el pedido. Después de intervenir, registra qué hiciste. Atender una alerta no modifica el pedido. Antes de confirmar una liquidación comprueba la transferencia externa y el comprobante.

## Criterios de la entrega

|Observaciones del encargo|Implementación y evidencia|Qué queda abierto|
|---|---|---|
|A · 6, 16, 17, 19, 24, 25, 34, 45, 46, 47|Navegación y pedidos activos e historial probados en navegador móvil|Repaso visual de todas las secciones del menú y tamaños reales|
|A · 7, 8, 18, 20, 42|Actualización por gesto en pedidos y paneles de administración y reparto. Permisos de ubicación e interruptor del comercio probados con adaptador Android simulado|Uniformidad de todos los interruptores y gestos. Permisos reales|
|A · 5, 9, 21, 22, 41, 44|Bandeja y políticas. Dos políticas aprobadas y publicadas. Prueba SQL de bloqueo sin aprobación|Documento real observado, corregido y aceptado. Revisión de lecturas, enlaces directos y permisos|
|A · 4, 35, 36, 37|Alta con marca y color, requisitos por vehículo y consultas de solicitudes separadas probadas|Regularización de cuentas antiguas y ciclo completo con documentos|
|A · 10, 43|Puntuaciones y capacitación existentes|Comprobar editor, segmentación y presentación por audiencia|
|A · 12, 13, 14|Catálogo por rubro, especialidades sin duplicar y exclusión de locales vacíos probados|Recorrido con catálogo de un negocio real|
|A · 15|Pruebas de alternancia entre activos e historial|Entrada de un nuevo pedido en teléfono|
|B · 1, 2, 3|Separación de recojo, aviso al cliente, mapa de servicios, permisos y logos|FCM en primer plano, minimizado y bloqueado. GPS en ruta|
|B · 48|Reglas de contacto con pruebas automatizadas|Verificar apertura de WhatsApp, teléfono y navegación en el momento permitido|
|B · 28, 29|Tiempo desde aceptación e intervalo inicial para recojo|Estimación por producto, carga y trayecto, hora sugerida al repartidor y rendimiento histórico|
|B · 26, 27, 30, 31|Incidencias por demora, liberación, falta de repartidor, espera y custodia. Atención auditada y reintentos|Reasignación automática por inasistencia comprobada, revisión del detalle y alertas con varios administradores|
|B · 23|Filtros por fechas de Lima probados, incluido cambio de año|Contrastar totales con una jornada real|
|B · 38|Soporte aislado probado con cuatro mensajes, cierre, auditoría y bloqueo de lectura ajena|Recorrido real del caso. Libro de Reclamaciones formal pendiente de datos del proveedor y revisión|
|C · 39, 40|Tarifa configurable. Se conservó S/ 6.90 fijo y cobertura de 5 km|Confirmar si se aplica el tramo adicional iniciado después de 3 km|
|C · 11, 32, 33|Liquidaciones semanales y aviso privado con semana ISO e importe al titular. Pruebas aisladas de duplicados, destinatarios y permisos|Conciliación completa con operaciones autorizadas. Las tarjetas siguen pendientes de habilitación verificada|
|D · portal|Se verificaron en el dominio público las cuatro descargas, integridad, archivos web y manifiestos|Instalación limpia, actualización con sesión conservada y uso instalado en Android e iOS. Automatizar publicación de futuras versiones|

## Fases originales y pruebas

F1 conserva los cuatro identificadores. F2 mantiene controles por rol y requiere ensayo de recuperación y restauración. F3 y F4 tienen pruebas de interfaz, catálogo, soporte y pedidos con datos controlados. F5 sigue pendiente de recorrido en campo. F6 conserva Yape y no se certificó un nuevo pago general. F7 tiene distribución verificada y queda la instalación física. Los porcentajes históricos no son una medición actual.

- [Pruebas de interfaz y paquetes](https://github.com/jeffersonmgr07/PachaEats/actions/runs/51982187836) y [compilación Android](https://github.com/jeffersonmgr07/PachaEats/actions/runs/51982187892).
- [Firma y descargas anónimas](https://github.com/jeffersonmgr07/PachaEats/actions/runs/51982568123) y [verificación del portal y web](https://github.com/jeffersonmgr07/PachaEats/actions/runs/51982688154).
- [PostgreSQL aislado, soporte y avisos](https://github.com/jeffersonmgr07/PachaEats/actions/runs/51982754405). Migraciones 20261226172351 y 20261226173005. Función pe-fcm-qa versión 23. El nombre de la función se conserva por compatibilidad.
- El monitor comprueba incidencias cada minuto y el panel consulta cada 20 segundos. Umbrales iniciales de observación en minutos, modificables en private.pe_watch_limits, de 20 para cocina, 10 para espera de recojo, 5 para falta de repartidor y 45 para custodia. No ejecutan cancelaciones, cobros o liberaciones automáticas. Cada dispositivo necesita sesión válida, rol y permiso. La cola evita duplicar eventos y permite hasta cuatro intentos. La aceptación por FCM no garantiza que el teléfono muestre la notificación.

## Recuperación

En caso de fallo, restaurar el portal y la web del commit 83ea045e2eeb11641cc9e9f8956fa9793e253786. El registro de publicación conserva las cuatro URL previas. Para Android ya instalado se necesita un paquete correctivo con código mayor y el mismo certificado. El servidor permite pausar los nuevos avisos con supabase/rollback/avisos_operacion.sql de la rama feature/produccion-politicas-20261221 y recuperar la función anterior. Conservar el historial de pedidos, alertas y liquidaciones.

Desarrollado por Pacha Eats SAC · contact@pachaeats.com
