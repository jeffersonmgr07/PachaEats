# Manual restaurante — borrador
El portal actual es demostrativo. No recibe pedidos reales ni permite gestionar un catálogo productivo. Onboarding y operación real pendientes.

## 2026-12-03 — Portal restaurante QA
Portal restaurantes/portal.html: sesión independiente, membresía SQL, estado abierto, platos, categorías propias y complementos. Migración merchant_catalog_access aplicada; prueba RLS transaccional superada y revertida. Cuentas permanentes pendientes: crear dos usuarios confirmados en Auth Dashboard con contraseñas privadas, después ejecutar supabase/tests/link_qa_merchants.sql. Sin pedidos/pagos; imagen por URL/ruta, no upload; grupos de variantes pendientes. Prueba de navegador pendiente.

## 2026-12-05 — Activación de propietarios QA
Dos usuarios Auth confirmados, jijunas.qa@example.com y pachawok.qa@example.com, asignados como merchant/owner a Jijunas y Pacha Wok respectivamente. Verificado con SQL sobre ambas identidades: una membresía correcta por usuario, actualización de productos propios permitida y actualización cruzada bloqueada. Transacción de pruebas revertida. Conteo final: 2 usuarios, 2 membresías, 2 restaurantes, 18 productos, 21 complementos. Login web real pendiente; no se accedió a contraseñas. Sin pedidos ni pagos reales.
