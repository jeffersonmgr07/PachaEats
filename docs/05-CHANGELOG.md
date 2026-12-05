# Changelog
## Reconstrucción — 2026-12-02
- Rama develop basada en main; se conserva la versión publicada.
- Migración inicial Supabase: perfiles, roles, direcciones, comercios, membresías, categorías y productos; RLS, trigger de alta, RPC de rol y permisos mínimos.
- Script de comprobación estructural y configuración reservada sin claves.
- Documentación inicial consolidada. No se atribuye la v2.3.0 de Claude a este código.
- SQL pendiente de ejecución y validación real. Sin cambio funcional del frontend ni despliegue.

## 2026-12-03 — Inicio móvil (develop)
- Home mobile first, navegación inferior, tarjetas, carrusel manual y búsqueda/filtros reales sobre JSON demo.
- Dirección manual o GPS con confirmación y eliminación local. Sin envío al backend ni validación de cobertura.
- Carrito existente reutilizado, prevención de mezclar locales en el home; otras páginas pendientes de unificar.
- Captura del usuario confirma foundation smoke OK; aislamiento RLS entre usuarios pendiente.

## 2026-12-03 — Integración inicial de cliente
- Configuración pública Supabase, catálogo RLS sin fallback, carrito separado y checkout bloqueado.
- Auth cliente, registro, validación de rol, perfil editable, cierre de sesión.
- Rutas anteriores de catálogo redirigen al home conectado; tracking muestra pendiente real. Portales operativos aún demo.
- Fixture opcional de catálogo y pruebas de mapeo. Verificación real pendiente por DNS del entorno.

## 2026-12-03 — Catálogo QA y detalle de comercio
Se preparó fixture SQL para Jijunas y Pacha Wok (18 productos, 5 categorías), usando precios históricos de las cartas HTML, no confirmados. La importación está pendiente: la integración Supabase no aparece disponible en esta sesión. Se agregó vista de comercio dentro del home conectado, portada, logo, estado, búsqueda y filtros por categorías propias, carrito compartido y estados vacíos. Sin pedidos ni cobros. Main intacta; prueba visual y BD real pendientes.

## 2026-12-03 — Complementos y carrito QA
Conexión administrativa Supabase verificada. Catálogo cargado: 2 comercios, 18 productos, 5 categorías. Migración pe_product_extras aplicada, 21 complementos de prueba en 8 platos. SQL con rol anon devuelve 2/18/21 y sin privilegio INSERT en extras. Configurador de cantidad y complementos opcionales, carrito con líneas por configuración y subtotal recalculado desde catálogo. Sin variantes obligatorias, cobertura, pedidos ni pagos. Precios de QA no confirmados; vista previa pública solo para revisión, no producción.

## 2026-12-03 — Portal restaurante QA
Portal restaurantes/portal.html: sesión independiente, membresía SQL, estado abierto, platos, categorías propias y complementos. Migración merchant_catalog_access aplicada; prueba RLS transaccional superada y revertida. Cuentas permanentes pendientes: crear dos usuarios confirmados en Auth Dashboard con contraseñas privadas, después ejecutar supabase/tests/link_qa_merchants.sql. Sin pedidos/pagos; imagen por URL/ruta, no upload; grupos de variantes pendientes. Prueba de navegador pendiente.

## 2026-12-05 — Activación de propietarios QA
Dos usuarios Auth confirmados, jijunas.qa@example.com y pachawok.qa@example.com, asignados como merchant/owner a Jijunas y Pacha Wok respectivamente. Verificado con SQL sobre ambas identidades: una membresía correcta por usuario, actualización de productos propios permitida y actualización cruzada bloqueada. Transacción de pruebas revertida. Conteo final: 2 usuarios, 2 membresías, 2 restaurantes, 18 productos, 21 complementos. Login web real pendiente; no se accedió a contraseñas. Sin pedidos ni pagos reales.

## 2026-12-05 — Complementos reutilizables y portal móvil
Se migraron 21 asignaciones individuales a 5 definiciones compartidas, conservando alcance, precio y estado. pe_shared_extras: scope all (incluye nuevos platos) o selected (IDs propios validados por trigger), RLS por negocio y lectura pública de disponibles. Tabla previa conservada como histórico de solo lectura. Portal: lista de complementos independiente, selector de alcance, búsqueda y checks, edición de precio/estado/alcance, barra compacta, modal inferior y estados visuales. Cliente usa las mismas definiciones; los IDs de complementos cambiaron y el carrito QA descarta configuraciones obsoletas al recargar. Sin pedidos ni pagos. Prueba SQL transaccional de todos/selección y bloqueo cruzado superada. Validación visual en dispositivo pendiente.

## 2026-12-05 — Configuración operativa y cobros QA
Editor de platos añade complementos existentes y crea nuevos mediante RPC invoker transaccional; los complementos generales se aplican automáticamente. Para retirar asociaciones existentes se utiliza Complementos. Badges verde/rojo de disponibilidad. Nueva pestaña Configuración: dirección/distrito, GPS opcional, horario semanal Perú (una franja por día, nocturna y 24 h), pausa manual, delivery propio/plataforma/mixto, ventana mixta de 1 a 15 minutos (5 por defecto, sin despacho todavía), cuenta bancaria/CCI/titular, Yape y Plin opcionales. Datos de cobro separados con RLS solo propietario; sin pagos, ni notificaciones ni asignación real. Cliente usa vista de apertura según hora del servidor al cargar catálogo; menú permanece visible si cerrado, agregar bloqueado. No se cambiaron horarios ni cuentas reales de QA. Pruebas SQL con cuentas QA revertidas: horarios, cruce de negocio, datos privados y creación atómica con extras superadas. Foto desde dispositivo, variantes y combos pendientes de ficha de catálogo. Validación navegador pendiente.

## 2026-12-05 — Ubicación Lima y horarios partidos
Ubicación Jijunas existente confirmada en BD antes de cambios. El selector incluye Lima/Lima y los 43 distritos de la provincia; no equivale a cobertura. Mapa OpenStreetMap con marcador a partir de las coordenadas del formulario (conexión externa requerida); mensajes locales de guardado/error. Horario siempre visible, siete días con check, 24h, hasta 8 franjas por día, y modo mismo horario para toda la semana. service_week JSONB sustituye escritura de service_hours; migración preserva horarios antiguos y apertura manual hasta guardar. Vista de apertura usa hora de Perú y arrastre nocturno, pausa manual prevalece. Delivery mixto: 5 minutos fijos desde aceptación, no editable en DB; despacho y vencimiento real pendientes del módulo pedidos. Sin cambios a ubicación guardada ni cuentas de cobro. Pruebas SQL de permisos y horario; browser pendiente.

## 2026-12-05 — Categorías alfabéticas y ubicación editable
Se retira Orden del editor; se conserva sort_order histórico sin editar. Orden alfabético español en portal, selector de categorías, catálogo conectado y filtros de carta. Mapa Leaflet 1.9.4 con OpenStreetMap: marcador desplazable, selección al tocar mapa, zoom, selección sin GPS, actualización de latitud/longitud, persistencia solo con Guardar ubicación. Librería CDN fijada con SRI. Datos guardados sin cambios. Mapa externo requiere conexión y política de teselas OSM; evaluar proveedor antes de escalar. Validación JS pendiente de navegador.

## 2026-12-05 — Catálogo de prueba ampliado y variantes
Supabase: 23 platos (14 Jijunas, 9 Pacha Wok); 19 disponibles, 4 ocultos (BBQ/Buffalo y dos combos). Ingredientes y nuevos precios referenciales autorizados; preservados precios y disponibilidad previa. 22 platos con grupos de opciones de prueba: hamburguesa simple/doble, alitas 6/12/18, chifa personal/grande y combos con grupos. Cuatro toppings para hamburguesas. JSONB option_groups validado por constraint y edición atómica mediante RPC existente. Cliente selecciona opciones, min/max, precios adicionales y conserva IDs en carrito; no pedidos ni pagos reales. Bucket público exclusivamente para fotos de productos, carga restringida a propietarios/gestores del local, 2 MB por foto; editor carga individual y el importador del ZIP asocia por nombre exacto a productos del local. ZIP local no transferido automáticamente por el conector; pendiente importar desde navegador con cada cuenta. Imágenes referenciales generadas por IA; revisar correspondencia antes del lanzamiento. Validaciones SQL de variantes/aislamiento superadas; navegador y carga real pendientes.

## 2026-12-05 — Correcciones de acceso, fotos y carrito
Auth registró HTTP 200 para Jijunas y conserva rol merchant/owner. Se corrigió e.currentTarget después de await capturando el formulario sincrónicamente; errores de credenciales diferenciados de carga de portal, con reintento sin perder sesión. Ojo de contraseña en cliente/registro y comercio, preparado en pantallas no habilitadas de admin/repartidor. 15 fotos originales del ZIP redimensionadas a hasta 520 px WebP incorporadas a GitHub. Portadas con platos propios de cada local. Isotipo cliente ajustado a 30 px dentro de marco 48 px. Barra flotante carrito con cantidad y subtotal, rediseño de cesta con edición de variantes, cantidades, vaciado y mínimo de S/20. Pago permanece deshabilitado. Prueba móvil y login real pendientes; sin cambiar credenciales ni habilitar pedidos.

## 2026-12-05 — Editor guiado de variantes y personalizaciones
Se diferencia Variante (exactamente una presentación), Personalización (una obligatoria/opcional o varias con mínimo/máximo), y Complementos reutilizables. Ayuda contextual en modal accesible, descripciones opcionales por alternativa, cálculo visual base + adicional. Se preservan IDs, límites y precios previos; grupos legados se clasifican por nombre y regla sin reescribir BD. Metadatos JSONB kind y description opcionales compatibles con el validador existente; selección y precios siguen usando min/max y price_cents. Variantes comparten imagen y disponibilidad del producto (no inventario/SKU individual). Royal y Royal Especial conservadas como platos separados. Carrito de un solo local se mantiene. Isotipo cliente sin contorno y a 48px. Validación de lógica y sintaxis; prueba móvil pendiente.

## 2026-12-05 — Direcciones y cotización QA
Direcciones persistentes en pe_addresses con RLS existente: alta, edición, eliminación, selección privada por sesión, mapa Leaflet editable y GPS. RPC invoker pe_quote_delivery_qa exige rol customer, dirección propia, restaurante activo, distrito Pachacámac y radio 3 km Haversine; tarifa plana provisional S/6 y mínimo S/20. No es ruta vial ni perímetro oficial, ni tarifa comercial; falta validar distrito por polígono, rutas, tarifas y modalidad de reparto. Pacha Wok sin coordenadas; ambos locales sin modalidad definida al verificar. Carrito muestra subtotal, envío y total estimados; compra y cobro siguen deshabilitados. Prueba SQL de CRUD, aislamiento, radio y falta de coordenadas revertida; prueba navegador pendiente. No se modificaron cuentas ni ubicaciones reales.
