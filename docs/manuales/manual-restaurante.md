# Manual restaurante — borrador
El portal actual es demostrativo. No recibe pedidos reales ni permite gestionar un catálogo productivo. Onboarding y operación real pendientes.

## 2026-12-03 — Portal restaurante QA
Portal restaurantes/portal.html: sesión independiente, membresía SQL, estado abierto, platos, categorías propias y complementos. Migración merchant_catalog_access aplicada; prueba RLS transaccional superada y revertida. Cuentas permanentes pendientes: crear dos usuarios confirmados en Auth Dashboard con contraseñas privadas, después ejecutar supabase/tests/link_qa_merchants.sql. Sin pedidos/pagos; imagen por URL/ruta, no upload; grupos de variantes pendientes. Prueba de navegador pendiente.

## 2026-12-05 — Activación de propietarios QA
Dos usuarios Auth confirmados, jijunas.qa@example.com y pachawok.qa@example.com, asignados como merchant/owner a Jijunas y Pacha Wok respectivamente. Verificado con SQL sobre ambas identidades: una membresía correcta por usuario, actualización de productos propios permitida y actualización cruzada bloqueada. Transacción de pruebas revertida. Conteo final: 2 usuarios, 2 membresías, 2 restaurantes, 18 productos, 21 complementos. Login web real pendiente; no se accedió a contraseñas. Sin pedidos ni pagos reales.

## 2026-12-05 — Complementos reutilizables y portal móvil
Se migraron 21 asignaciones individuales a 5 definiciones compartidas, conservando alcance, precio y estado. pe_shared_extras: scope all (incluye nuevos platos) o selected (IDs propios validados por trigger), RLS por negocio y lectura pública de disponibles. Tabla previa conservada como histórico de solo lectura. Portal: lista de complementos independiente, selector de alcance, búsqueda y checks, edición de precio/estado/alcance, barra compacta, modal inferior y estados visuales. Cliente usa las mismas definiciones; los IDs de complementos cambiaron y el carrito QA descarta configuraciones obsoletas al recargar. Sin pedidos ni pagos. Prueba SQL transaccional de todos/selección y bloqueo cruzado superada. Validación visual en dispositivo pendiente.
