# Manual restaurante — borrador
El portal actual es demostrativo. No recibe pedidos reales ni permite gestionar un catálogo productivo. Onboarding y operación real pendientes.

## 2026-12-03 — Portal restaurante QA
Portal restaurantes/portal.html: sesión independiente, membresía SQL, estado abierto, platos, categorías propias y complementos. Migración merchant_catalog_access aplicada; prueba RLS transaccional superada y revertida. Cuentas permanentes pendientes: crear dos usuarios confirmados en Auth Dashboard con contraseñas privadas, después ejecutar supabase/tests/link_qa_merchants.sql. Sin pedidos/pagos; imagen por URL/ruta, no upload; grupos de variantes pendientes. Prueba de navegador pendiente.
