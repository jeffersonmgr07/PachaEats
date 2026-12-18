# Pacha Eats · Plan de mejoras — primer bloque (18/12/2026)

Rama base: develop `ccbed03d4372e934f555e9dd87113a6e6359c509`. Versión pública conservada: main `9c40f82dfb6dc9ae840519794a79ae17c3e75399`. Este bloque no modifica pedidos, carrito, PIN, GPS operativo, alertas de pedido, identidad gráfica, firmas, ID de paquetes, ni pagos.

## Implementación candidata
- Registro de mercados, minimarkets y bodegas, conservando la solicitud pendiente y aprobación manual vigente. Farmacias/boticas se pueden registrar, quedan bloqueadas para activación hasta habilitar revisión de autorización y catálogo permitido. Filtrado de cliente por rubro real del local. Ruta y app Restaurantes conservan su identidad.
- Centro de aprendizaje: cinco lecciones por perfil operativo, contenidos iniciales sin video, editor de enlaces YouTube y publicación administrativa con MFA, progreso individual, RLS y acceso por perfil/sesión. Pendiente agregar videos por administración.
- Avisos privados de cambios de estado del comercio, bandeja para el solicitante y repartidor. Avisos Android opcionales de estado de solicitud con registro y canal separados. Los documentos se notifican en la bandeja.
- Cobertura: mapa administrativo con contornos editables en borrador para Pachacámac Cercado, Picapiedra, Quebrada Verde, Guayabo y sectores de Lurín por confirmar. Manchay excluido del editor. PostGIS habilitado en QA. Los polígonos no alteran las reglas de cotización existentes hasta aprobar límites reales, probar bordes y migrar en una segunda fase. Conteo real por zona durante 30 días, sin domicilios, suprimido cuando hay menos de cinco clientes. Sin cifras ni límites inventados.
- Programa de ventas: simulador de 10% base y 15% en ventas elegibles si la venta total llega a 3 veces la base. No cambia comisiones, crea campañas ni aplica cobros. Atribución, periodos comparables, devoluciones, IGV, contrato y aceptación pendientes.

## Verificación de QA del 18 de diciembre de 2026

Dominio confirmado por el titular **pachaeats.com**. Descargas en **https://descargas.pachaeats.com**. Ignorar variantes de transcripción.

- En Administración → Solicitudes → Revisar documentos, indicar el documento y qué se necesita ver. Las opciones se adaptan al rubro o vehículo. Las solicitudes son manuales. La aceptación de evidencia no sustituye el checklist, las comprobaciones del administrador ni habilita farmacias.
- Comercios y repartidores abren Avisos de mi solicitud → Documentos. Subir únicamente imágenes ficticias de QA. Se admiten JPG, PNG y WebP de hasta 10 MB de entrada y se convierten a JPEG de hasta 512 KiB. Revisar la vista previa antes del envío. Para corregir, abrir nuevamente la solicitud y reemplazar la foto observada.
- El administrador necesita segundo factor y sesión vigente para ver la imagen. Cada decisión comprueba la revisión de la foto y retira la copia de la tabla al aceptar u observar. Mientras haya solicitudes documentales pendientes, no se puede aprobar ni con seguimiento. Las imágenes sin revisar quedan en la base privada. Antes de usar documentos reales, definir conservación, borrado de pendientes y copias, validación de imágenes en servidor y tratamiento de datos.
- Cobertura y demanda muestra contornos guardados y pedidos por zona para 30 días. Los colores agrupan 5–19, 20–49, 50–99 y 100 o más pedidos. Con menos de cinco clientes se oculta la cifra. No sumar zonas superpuestas. Los contornos no alteran pedidos ni tarifas.
- Se validaron las cinco migraciones candidatas juntas con rollback, incluidas cuentas ficticias de administrador, repartidor y comercio, MFA, revisión obsoleta, foto corregida, bloqueo de aprobación, permisos y cola sin despacho. 99 pruebas Node y empaquetado local de los cuatro perfiles.


- Se aplicaron las cinco migraciones en QA. Los identificadores de GitHub se sincronizan con el historial asignado por Supabase. El ensayo transaccional se repitió después de instalarlas. La prueba independiente en supabase/tests/market_academy_coverage_qa.sql revierte los datos al terminar y requiere una cola desactivada sin dispositivos.
- Se desplegó pe-fcm-qa v9. La validación de Firebase sin entrega y la verificación de despacho con cola vacía devolvieron HTTP 200. Falta comprobar la recepción y el sonido en Android, con y sin la pantalla bloqueada.
- El simulador permite deducir devoluciones por separado, comparar con el periodo anterior de igual duración y ver la diferencia en comisión y la distancia a la meta. No modifica la tarifa aplicada ni genera un cobro.
- Antes de publicar, validar el recorrido en teléfonos con imágenes ficticias, revisar el consentimiento y la gestión de los archivos, comprobar el funcionamiento de las alertas en segundo plano y verificar la instalación sobre la versión anterior. Conservar los paquetes, firmas y la versión anterior. La página de descarga pública debe apuntar exclusivamente a una release comprobada de cuatro APK.
