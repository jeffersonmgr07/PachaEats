# Pacha Eats · 21 de diciembre de 2026 · Lima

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
|A|6, 7, 15, 16, 17, 19, 24, 25, 34, 45, 46, 47|4, 5, 8, 9, 10, 12, 13, 14, 18, 20, 21, 22, 35, 36, 37, 41, 42, 43, 44|0/31|
|B|1, 2, 28|3, 23, 26, 27, 29, 30, 31, 38, 48|0/12|
|C|Ninguno|11, 32, 33, 39, 40 y cobros transversales|0/5|
|D|Generador y control de APK|Publicación, actualización y PWA de los cuatro roles|0/1|

F1 pendiente de cotejar configuración efectiva de compilación con identificadores comerciales. F2 servidor activo, dos políticas publicadas con aprobación y fecha, la función pública filtra por estado. Falta comprobar permisos, aprobación obligatoria y restauración. F3 y F4 cambios de interfaz y pedidos con pruebas aisladas. F5 sin prueba física de ubicación, reparto o reasignación. F6 conserva cobros limitados, sin transacciones nuevas. F7 bloqueada hasta verificar APK y web. Ninguna fase recertificada en producción.

## Verificación y reversión

Ejecutar node --test tests/produccion-pedidos.cjs tests/produccion-portal.mjs y python tests/test_produccion_apk.py. Pasaron seis pruebas Node y una Python con datos locales. La verificación visual requiere Playwright y CHROME configurado para node tests/produccion-movil.cjs. El navegador local no arrancó. Pendientes dispositivos, permisos, sesiones y avisos en segundo plano.

El generador queda aislado de la publicación. Con Python 3.11, aapt y apksigner, ejecutar python scripts/verificar-apk.py entradas.json > verificadas.json y luego node scripts/portal-produccion.mjs verificadas.json salida.html. Entradas contiene credit y records con role, previousApk, downloadedApk, expectedCertificate, sha256, versionCode, version, url, publishedAt UTC, channel, draft y prerelease. Obtener huellas desde fuentes independientes de confianza. Usar el instalador descargado y la versión previa de cada rol. El generador acepta previous con registros verificados de respaldo. Falta conectar la obtención automática desde publicaciones estables y comprobar la instalación por rol. No sustituir las páginas actuales hasta validar las cuatro.

Base de aplicaciones de1271d8. Servidor 28aea538 y portal 8cce5719 permanecen separados. Para descartar esta entrega basta conservar las ramas originales. Antes de desplegar guardar artefactos anteriores, verificar respaldo y restauración, comparar nuevamente las ramas y probar la actualización sin perder sesiones. No se ejecutaron migraciones.
