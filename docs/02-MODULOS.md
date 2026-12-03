# Módulos
Cliente: catálogo JSON y carrito local existentes; checkout y tracking simulados. Perfil/login sin Auth real.
Comercio, repartidor y administración: pantallas parciales con datos demo; no se acredita operación real.
Fundación Supabase: migración escrita para perfiles, roles, direcciones y catálogo; sin desplegar.
Pendiente: autenticación frontend, ciclo de pedidos, gestión de comercios, repartidores, RBAC admin, pagos, mapas, notificaciones y PWA.

## Inicio cliente — actualización
Nueva interfaz de inicio en index.html, customer-home.css y customer-home.js. Búsqueda combinada con categorías, carrusel manual, acceso al carrito, selector de dirección. Modo demo explícito; no hay geocodificación ni cobertura, navegación inferior por ahora solo en inicio. Las demás páginas mantienen el diseño anterior.

## 2026-12-03 — Catálogo QA y detalle de comercio
Se preparó fixture SQL para Jijunas y Pacha Wok (18 productos, 5 categorías), usando precios históricos de las cartas HTML, no confirmados. La importación está pendiente: la integración Supabase no aparece disponible en esta sesión. Se agregó vista de comercio dentro del home conectado, portada, logo, estado, búsqueda y filtros por categorías propias, carrito compartido y estados vacíos. Sin pedidos ni cobros. Main intacta; prueba visual y BD real pendientes.
