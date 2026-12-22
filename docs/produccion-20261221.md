# Pacha Eats · Distribución del 22 de diciembre de 2026

La versión Android 1.1.1 (código 11002) se publicó a las 2:25 a. m. de Lima. Sustituye a la 1.1.0, publicada a las 2:18 a. m. La corrección retira advertencias incorrectas de simulación en pedidos e ingresos, actualiza la configuración de instalación y filtra el catálogo comercial bajo la ruta web /preview/.

- [Portal](https://descargas.pachaeats.com/) · [Cuatro APK](https://github.com/jeffersonmgr07/PachaEats/releases/tag/android-1.1.1) · [Compilación](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50999366217) · [Validación de certificados y descargas](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50999867670).
- [Aplicaciones web](https://github.com/jeffersonmgr07/PachaEats/commit/0560f5a50fb3fd69994ded9ea9bfb735658397a9) · [Prueba de navegación y manifiestos en Chrome](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50999554106) · [Comprobación pública del portal](https://github.com/jeffersonmgr07/PachaEats/actions/runs/51000245396).
- Actualizar sobre la versión instalada sin borrar datos. La firma de cada rol coincide con su certificado anterior. Ante una regresión, detener la distribución afectada y emitir una compilación correctiva con versión superior. La lista anterior se conserva en releases/android.json.
- La publicación distribuye las aplicaciones. Los cuatro comercios existentes son de prueba. En la revisión posterior no había comercios disponibles, cobros pendientes ni transferencias registradas. No se activó el pago por tarjeta.
- Faltan comprobaciones físicas de actualización, GPS, recepción de avisos con Android bloqueado y cerrado e instalación web en iPhone. Probar con un establecimiento real autorizado los recorridos de recojo y reparto, acreditación de Yape, notificación, conciliación y cierre. Solo el titular puede realizar operaciones monetarias.
- Revisar antes de usar con datos reales los avisos de documentos y el Libro de Reclamaciones. Quedan pendientes las comprobaciones de soporte, incidentes y automatizaciones descritas en la matriz original. El historial siguiente contiene las condiciones de pruebas anteriores.

## SHA-256 de los instaladores 1.1.1

- [PachaEats-Clientes-1.1.1-2026-12-22.apk](https://github.com/jeffersonmgr07/PachaEats/releases/download/android-1.1.1/PachaEats-Clientes-1.1.1-2026-12-22.apk) · 9b6c86ff7d3d30419061dbf2e5eaef015433759ab29fa3a8f9655b0576f32c78
- [PachaEats-Restaurantes-1.1.1-2026-12-22.apk](https://github.com/jeffersonmgr07/PachaEats/releases/download/android-1.1.1/PachaEats-Restaurantes-1.1.1-2026-12-22.apk) · 79f2eeefafbeed805751c0d8ce4d18cc5d2c1aea2bc067b4b8a8ece88a0d92c6
- [PachaEats-Repartidores-1.1.1-2026-12-22.apk](https://github.com/jeffersonmgr07/PachaEats/releases/download/android-1.1.1/PachaEats-Repartidores-1.1.1-2026-12-22.apk) · de29f029db0ec7048b8334fa9afd80cb2cdd1b412e592ea5d4fc256330e2033b
- [PachaEats-Administracion-1.1.1-2026-12-22.apk](https://github.com/jeffersonmgr07/PachaEats/releases/download/android-1.1.1/PachaEats-Administracion-1.1.1-2026-12-22.apk) · 8eff598786753a6f77edeb2749d6969164cf81499adbd98e6d09da0ecd8b2efa

# Pacha Eats · Candidata 1.1.0 RC1 · 21 de diciembre de 2026, Lima

Los APK se compilaron desde [2e2aea5](https://github.com/jeffersonmgr07/PachaEats/commit/2e2aea5798f65d0488b0d32509b8e390d4616134) con versión Android 11001, sin depuración. Cada instalador se firmó con su identidad original y se verificó con apksigner. El portal conserva Clientes 1.0.1.3 y Piloto 9 en los otros tres roles. RC1 se entrega por separado para pruebas físicas. No se ha publicado una versión comercial.

## Evidencia

- [Compilación de cuatro APK](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50975996693) y [comprobación de certificados anteriores](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50976266210).
- [34 pruebas Node, control Python, preparación móvil y Chrome](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50975996683). Las pruebas de navegador usan usuarios y servicios simulados.
- [Validación de PostgreSQL y Orders con respuestas ficticias](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50976103296). En Supabase se instalaron cierre semanal, carrito Yape, tarifas, reasignación, catálogo e ingresos. El servicio pe-yape-cart v1 comprueba la identidad mediante Auth, cotiza con la sesión del cliente y usa credenciales del servidor para reservar el intento. Tarjetas no habilitadas. Falta verificar un pedido comercial completo y el tratamiento operativo de cobros tardíos y pendientes sin conexión.
- La comprobación de las 23:53 de Lima registró cuatro comercios de prueba, catálogo comercial vacío, dos servicios pagados en simulación y ningún servicio por liquidar. Los dos cobros Yape originales suman S/ 6.00 y se conservaron. Su neto de S/ 5.30 no se incorporó a la deuda real. No se ejecutaron transferencias ni reembolsos.
- F1 y F2 tienen comprobaciones de identidad y permisos. Queda ensayar la restauración integral. F3 y F4 requieren comprobar toda la interfaz, soporte y alertas. F5 necesita pruebas en campo. F6 requiere validación comercial. F7 tiene cuatro candidatas firmadas y quedan instalación, PWA y publicación.
 
## Operación por rol

- Clientes. El mínimo de productos es S/ 20. El recojo no incluye envío. Ante una confirmación incierta, volver al carrito para consultar el mismo intento. No repetir el pago.
- Comercios. Mis ingresos separa cobros verificados del historial de prueba. Revisar el desglose y el comprobante de la semana. Antes de abrir pedidos se necesita un comercio real aprobado con productos disponibles y servicio configurado.
- Repartidores. Al renunciar antes del recojo se reinicia la búsqueda y cambia el PIN. Después del recojo se mantiene la asignación. Informar a Administración ante un problema de custodia.
- Administración. En Tarifas y cobertura se puede mantener el importe fijo o elegir tramos iniciados o proporcionales. Rige S/ 6.90 fijo con radio de 5 km. Los 3 km incluidos y S/ 1 adicional no se aplican mientras siga la modalidad fija. En Liquidaciones registrar solo una transferencia efectivamente realizada, con número de operación e imagen. La tarea comprueba cada hora si procede cerrar desde el lunes a la 1 a. m. de Lima, con pago previsto para el martes. Falta verificar notificación al beneficiario.
- Verificación antes de publicar. Actualizar las versiones anteriores en dos tamaños de Android. Confirmar acceso, GPS y alertas con pantalla bloqueada y app cerrada. Verificar ambos recorridos, primera asignación y sustitución, apertura de mapa y contactos, anulación y revocación de datos. Verificar recuperación de sesión, instalación web y los enlaces de cada rol. No utilizar los establecimientos de prueba para un cobro real.

## SHA-256 de los candidatos firmados

- dae000ea00ea0713247c6d94c18d5157b9560789693f496a6897c9f9de86f8a9  PachaEats-Administracion-1.1.0-RC1.apk
- b8e30f8548396092f9dd37db68f6558d47d0ec44af17ad2b13660e2bcc2f79fa  PachaEats-Clientes-1.1.0-RC1.apk
- 091d47faedbb3db6e60cb83ce0f07f9cd5a392f9d7b7ca4cbbbfe4340a206013  PachaEats-Repartidores-1.1.0-RC1.apk
- 2f61c937995c23b1d048537ef155d43b9edb1b6a6fc71ec471739db81f59d597  PachaEats-Restaurantes-1.1.0-RC1.apk

## Historial anterior al cierre de RC1

Los apartados siguientes registran estados intermedios. Prevalece la verificación de RC1 descrita arriba.

# Pacha Eats · 21 de diciembre de 2026 · Lima

## Estado actualizado · Supabase activo

El 21 de diciembre a las 16:57 de Lima se instaló la versión 20261221215747. Reúne los seis cambios previamente probados por separado. Las referencias posteriores a migraciones pendientes corresponden al historial de entregas anteriores. No aplicar de nuevo los seis archivos antiguos.

- El SQL del [servidor](https://github.com/jeffersonmgr07/PachaEats/commit/90be48df9dc29981a647994676de61ead22aab01) coincide con el guardado en el historial de Supabase. Se comprobó la igualdad mediante SHA-256.
- Se validó la restricción de publicación de políticas y la protección de la tabla privada de inicialización de categorías. Las seis funciones de catálogo, panel, vehículos, conciliación y contactos bloquean ejecución anónima. Falta probar los recorridos con usuarios reales por rol.
- La verificación anterior y posterior registró dos pedidos y dos cobros confirmados por S/ 6.00 en total. Se conservan los antecedentes de cierre simulado. La revisión comercial de la transferencia sigue pendiente.
- Se conserva la reversión en supabase/rollback/produccion_20261221.sql. [Comprobación aislada de la versión instalada](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50909057098). Guardar la definición previa de restricciones y probar la reversión no equivale a verificar una copia completa de la base.
- La instalación es de servidor. No se publicaron las aplicaciones ni se habilitaron nuevos medios de pago.

## Registro de cambios y notas para capacitación

- Clientes y comercios. Mis pedidos y Pedidos abren los activos. Ver historial conserva la selección hasta que llega un nuevo pedido activo. Sin activos se ordena el historial por fecha descendente. Deslizar desde arriba actualiza la lista. La consulta actual devuelve hasta 100 pedidos.
- Clientes. Ver en el mapa abre las coordenadas disponibles del recojo activo. Revisar en campo que correspondan al local. Ayuda y soporte queda antes de cerrar sesión.
- Comercios. En preparación aparece la referencia de 15 a 20 minutos. El recojo local usa el PIN y queda fuera de las acciones de despacho y solicitud de repartidor.
- Repartidores. Revisar Mi vehículo, Configuración en Android y Términos y políticas al final del menú.
- Administración. Desde Clientes acceder a Libro de reclamaciones. Revisar filtros de pedidos y restaurantes con texto ampliado.

## Control de las 48 observaciones

Se cuenta una observación completa por número y un criterio adicional para el portal. El cierre requiere evidencia de todas las condiciones de cada punto. Parcial y bloqueado cuentan como pendientes. Esta medición cubre la nueva entrega, no mide el porcentaje de desarrollo histórico.

|Fase|Con cambios parciales|Pendiente de completar o verificar|Cierre integral|
|---|---|---|---|
|A|4, 6, 7, 8, 10, 12, 13, 14, 15, 16, 17, 18, 19, 20, 24, 25, 34, 35, 36, 37, 42, 45, 46, 47|5, 9, 21, 22, 41, 43, 44|0/31|
|B|1, 2, 23, 26, 27, 28, 48|3, 29, 30, 31, 38|0/12|
|C|11, 32, 33, 39, 40|Validación comercial, notificaciones y cobros transversales|0/5|
|D|Generador, compilación y firma de cuatro APK|Publicación, actualización y PWA de los cuatro roles|0/1|

F1 pendiente de cotejar configuración efectiva de compilación con identificadores comerciales. F2 servidor activo, dos políticas publicadas con aprobación y fecha, la función pública filtra por estado. Falta comprobar permisos, aprobación obligatoria y restauración. F3 y F4 cambios de interfaz y pedidos con pruebas aisladas. F5 sin prueba física de ubicación, reparto o reasignación. F6 conserva cobros limitados, sin transacciones nuevas. F7 bloqueada hasta verificar APK y web. Ninguna fase recertificada en producción.

## Verificación y reversión

Ejecutar node --test tests/produccion-pedidos.cjs tests/produccion-portal.mjs y python tests/test_produccion_apk.py. Pasaron seis pruebas Node y una Python con datos locales. La verificación visual requiere Playwright y CHROME configurado para node tests/produccion-movil.cjs. El navegador local no arrancó. Pendientes dispositivos, permisos, sesiones y avisos en segundo plano.

El generador queda aislado de la publicación. Con Python 3.11, aapt y apksigner, ejecutar python scripts/verificar-apk.py entradas.json > verificadas.json y luego node scripts/portal-produccion.mjs verificadas.json salida.html. La autoría fija es Pacha Eats SAC y el contacto es contact@pachaeats.com. Entradas contiene records con role, previousApk, downloadedApk, expectedCertificate, sha256, versionCode, version, url, publishedAt UTC, channel, draft y prerelease. Obtener huellas desde fuentes independientes de confianza. Usar el instalador descargado y la versión previa de cada rol. El generador acepta previous con registros verificados de respaldo. Falta conectar la obtención automática desde publicaciones estables y comprobar la instalación por rol. No sustituir las páginas actuales hasta validar las cuatro.

Base de aplicaciones de1271d8. Servidor 28aea538 y portal 8cce5719 permanecen separados. Para descartar esta entrega basta conservar las ramas originales. Antes de desplegar guardar artefactos anteriores, verificar respaldo y restauración, comparar nuevamente las ramas y probar la actualización sin perder sesiones. No se ejecutaron migraciones.

## Segunda entrega · catálogo y portal

- Clientes. Se excluyen locales sin productos disponibles y categorías vacías, ocultas o de otro local. El menú respeta el orden de categorías.
- Restaurantes y comercios. Mi carta para restaurantes y Mi catálogo para mercados y farmacias. Al iniciar el catálogo se proponen familias según rubro y especialidades combinadas. En Categorías usar Subir, Bajar o Eliminar. Si hay productos se requiere una categoría de destino activa del mismo establecimiento. Los grupos generales heredados se mantienen cuando tienen productos.
- Repartidores. Estrellas amarillas e insignias en español. Los códigos internos de los niveles se conservan.
- Administración. No habilitar la aplicación nueva sin validar antes la migración 20261221143000_pe_catalog_by_store.sql en la rama de servidor. Confirmar que el usuario de un local no puede gestionar otro, que se conservan productos y que el segundo inicio no recupera categorías eliminadas. Una categoría de farmacia no autoriza la venta de productos restringidos.
- Pruebas. Se repitieron diez pruebas de Node, incluyendo tests/produccion-catalogo.cjs, y una de Python. Las once pasaron con datos de prueba. La confirmación de la prueba SQL con tablas temporales caducó. Quedan pendientes esa prueba, la verificación con sesiones de dos locales y la comprobación visual. No se desplegaron cambios en producción.
- Reversión. Mantener la aplicación anterior y conservar las categorías existentes. Si la migración ya estuviera instalada, suspender el acceso a la nueva función antes de retirar el cliente nuevo y conservar el registro de inicialización para evitar duplicados.

## Tercera entrega · administración y vehículo

- Administración. Resumen y Pedidos filtran por fecha de creación en Lima. El rango incluye los dos días elegidos. Los importes son ventas registradas de pedidos entregados. No acreditan conciliación bancaria. La conexión de repartidores aplica la misma ventana de dos minutos del servicio existente. Las tarjetas marcadas «ahora» reflejan el último refresco. La lista de pedidos en curso es actual.
- Pedidos. El detalle separa productos, complementos, modalidad, comisiones disponibles, pago vinculado, historial y reseñas. Requieren revisión incluye PIN bloqueado, discrepancias del pago vinculado y calificaciones de una o dos estrellas. El umbral es provisional. Faltan las demoras, la revisión de comentarios e incidencias y las alertas de abandono.
- Solicitudes. Los enlaces de cada rol seleccionan la consulta. Los cambios de vehículo pendientes se consultan en Repartidores o en el acceso general. El filtro Por resolver se conserva aun si no hay resultados.
- Repartidores. Registrar marca y color. En Mi vehículo completar la marca ausente una vez y editar el color. Para reemplazar el vehículo aprobado usar Solicitar cambio. Se conservan las validaciones de foto y documentos del registro anterior. Las rutas anteriores siguen disponibles por compatibilidad. Revisarlas antes de exigir estas reglas en todas las versiones.
- Servidor. Aplicar primero en un entorno aislado las migraciones pe_admin_period y pe_vehicle_profile, verificar sesiones por rol y segundo factor, revocaciones y cuentas anteriores. Las consultas de lectura internas del informe devolvieron dos entregados, S/ 6.00 en productos y S/ 0.00 en envío. No se instaló ninguna función. La confirmación de la prueba temporal de catálogo volvió a caducar.
- Pruebas locales. Pasaron 22 casos Node y uno Python. Ejecutar node --test tests/produccion-{admin,catalogo,pedidos,solicitudes,vehiculo}.cjs tests/produccion-portal.mjs y python tests/test_produccion_apk.py. Pendientes la integración con las funciones, el diseño móvil y la verificación física.
- Publicación. Conservar la versión anterior del portal y de las aplicaciones hasta completar y verificar el conjunto. Para revertir, volver al cliente anterior y retirar los permisos de las funciones nuevas sin eliminar registros de vehículos ni pedidos.

## Cuarta entrega · 21 de diciembre de 2026

Se resolvieron los bloqueos del navegador y del ensayo de categorías con ejecutores aislados en GitHub Actions. Las notas de intentos anteriores se mantienen como historial.

- [Pruebas de interfaz y paquetes](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50895884627). Pasaron 25 casos Node y uno Python, la preparación de los recursos móviles de cuatro roles y las pruebas en Chrome de menús, filtros, pedidos y conciliación. Las sesiones y las respuestas del servidor se sustituyen por datos de prueba. Los paquetes preparados son recursos web, sin compilación ni firma APK.
- [Pruebas de PostgreSQL 17](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50895248800). Se instalaron cinco migraciones en una instancia desechable con tablas ficticias. Se verificaron aislamiento y reasignación de categorías conservando los dos productos, aprobación documental, segundo factor, fecha de Lima, actualización de color, cambio de año ISO, importes y duplicados. Las dependencias preexistentes de autenticación y registro se simularon. No se modificó Supabase activo.
- Administración. Liquidaciones permite filtrar, ver desglose y exportar la selección. Los registros con cobros confirmados y antecedentes de cierre simulado se apartan del neto ordinario y se muestran en revisión. La pantalla es de consulta. No admite registrar transferencias. El reporte no cambia la contabilidad anterior ni genera obligaciones.
- Comercio. En Android, abrir Configuración del local para activar avisos y comprobar el sonido sin enviar un mensaje remoto. La reproducción local no confirma recepción con pantalla bloqueada.
- Repartidor. En Configuración, permitir la ubicación precisa. Para revocarla, el interruptor abre los ajustes de Android y vuelve a comprobar el estado al regresar.
- Para integrar el reporte se necesita pe_admin_weekly_review con acceso administrativo y segundo factor. Revertir primero la interfaz y retirar el permiso de ejecución de la función nueva si se necesita desactivar el informe. Conservar los registros de cobros, servicios y liquidaciones originales.
- Pendientes críticos. Verificar respaldo y restauración de la base activa, integrar migraciones con sesiones reales, resolver la conciliación histórica, automatizar cierres y comprobantes, completar cobros generales y reparto, ejecutar pruebas físicas de los cuatro roles y verificar APK, PWA y portal antes de publicar.

## Quinta entrega · contactos, recuperación de pagos y reversión

- Clientes. Al reabrir el carrito, recuperar la conexión o regresar a la pantalla, se consulta el identificador local del intento de pago pendiente. El proceso de recuperación solo consulta el estado. Si se confirma, abre el pedido. Ante una respuesta inconclusa conserva el identificador. No se generalizó la oferta limitada ni se habilitaron tarjetas.
- Comercios. Durante el recojo en local, los controles de contacto del cliente se habilitan desde un minuto después de Listo. Para reparto por la plataforma, se muestra el contacto del repartidor asignado mientras el pedido está listo.
- Repartidores. Contactar al local antes de recoger y al cliente en camino. WhatsApp abre un borrador editable que incluye el código del pedido. El marcador requiere la acción del usuario. La aplicación consulta de nuevo el permiso antes de abrir una acción. La foto del repartidor y la apertura de aplicaciones en Android real siguen pendientes.
- Servidor. Se incorporó pe_active_contact y se verificó la retirada del permiso al cambiar de repartidor, la cancelación, la prioridad del contacto temporal y el límite de 60 segundos. [Pruebas de seis migraciones y reversión](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50901548108). El ensayo usa tablas y sesiones ficticias y verifica que se conserven documentos, productos y registros financieros.
- Instalación. La solicitud a Supabase para las primeras cinco migraciones caducó y se verificó que las funciones nuevas seguían ausentes. La sexta migración de contactos se incorporó después. El plan de reversión se encuentra en supabase/rollback/produccion_20261221.sql de la rama de servidor. Preparar copia de seguridad de la base activa antes de la instalación.
- Pruebas locales. Pasaron 32 casos Node y uno Python. La validación de Android con aplicaciones externas y la conciliación desde el servidor tras cierre completo siguen pendientes. No ejecutar cobros para verificar estos controles.
- [Validación de las aplicaciones](https://github.com/jeffersonmgr07/PachaEats/actions/runs/50902037232). Pasaron la preparación de recursos móviles y las pruebas de Chrome de las cuatro aplicaciones.
