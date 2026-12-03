# Estado real — 2026-12-02
## Completado
Diagnóstico de main: catálogo JSON y carrito básico local; pantallas de los cuatro módulos. No se ha reproducido la validación previa de Claude.
## En desarrollo
Fundación Supabase reconstruida en SQL; ejecución y verificación en proyecto de desarrollo pendientes. Frontend no conectado.
## Siguiente
Desplegar fundación en desarrollo y probar RLS; luego Auth y catálogo con separación estricta de demo/producción.
## Backlog
Ciclo persistente de pedidos y PIN, paneles reales, ubicación/cobertura, pagos, PWA, capacitación.
## Errores conocidos
Crítico para producción: login y checkout simulados; backend Apps Script antiguo acepta datos monetarios no confiables y tiene credenciales demo; no activar. Alto: carrito mezcla comercios, tracking estático, datos simulados y falta de aislamiento de modos.
## Deuda técnica
Cartas HTML independientes y duplicación de imágenes; conservar hasta consolidar. Documentos históricos de Apps Script no son arquitectura vigente.
## Validación
Migración y script smoke escritos, no ejecutados contra PostgreSQL/Supabase; sin pruebas de navegador en este avance.

## Avance 2026-12-03 — Inicio móvil del cliente
El usuario aportó captura con `foundation smoke: OK` en Supabase: comprobación estructural ejecutada con éxito; pruebas de aislamiento entre cuentas y conexión web pendientes. Home rediseñado con navegación inferior, filtros/búsqueda del catálogo demo, banners manuales y dirección local con GPS bajo permiso explícito. Sin cobertura real, geocodificación, mapa, sesión Supabase ni pedidos reales. No se modifican las otras pantallas. Pruebas de lógica incluidas; validar visualmente y GPS en navegador HTTPS antes de publicar.

## Integración cliente 2026-12-03
Configuración pública suministrada por usuario; catálogo y Auth cliente implementados en develop, pruebas reales pendientes. Se intentó acceso de lectura REST desde entorno de trabajo y falló resolución DNS; no se confirmó conexión. Checkout y tracking sin simulación de pedidos en vistas nuevas. Los portales de comercio, rider y admin siguen demo. RLS con cuentas independientes pendiente. Direcciones locales no migradas. No hay datos productivos confirmados.

## 2026-12-03 — Catálogo QA y detalle de comercio
Se preparó fixture SQL para Jijunas y Pacha Wok (18 productos, 5 categorías), usando precios históricos de las cartas HTML, no confirmados. La importación está pendiente: la integración Supabase no aparece disponible en esta sesión. Se agregó vista de comercio dentro del home conectado, portada, logo, estado, búsqueda y filtros por categorías propias, carrito compartido y estados vacíos. Sin pedidos ni cobros. Main intacta; prueba visual y BD real pendientes.
