# Base de datos
Migración inicial: supabase/migrations/202612020001_foundation.sql.
auth.users es la identidad; pe_profiles y private.pe_user_roles se inicializan desde trigger de registro (rol customer; no se confía en metadata). pe_addresses pertenece al usuario; pe_businesses representa comercios; pe_categories y pe_products forman el catálogo; private.pe_business_members prepara membresías internas.
RLS y privilegios: lectura pública solo de catálogo activo, perfiles y direcciones solo del propietario, roles y membresías privados. Escritura de catálogo no habilitada a clientes. Altas de roles privilegiados solo por procedimiento administrativo futuro; no existe UI.
Precios en céntimos PEN; no usar float monetario. Coordenadas opcionales con validación básica; PostGIS, cobertura y pedidos en migraciones posteriores. Nombres pe_ elegidos para distinguir las tablas nuevas de esquemas históricos; revisar antes de importar una base previa.

## 2026-12-03 — Complementos y carrito QA
Conexión administrativa Supabase verificada. Catálogo cargado: 2 comercios, 18 productos, 5 categorías. Migración pe_product_extras aplicada, 21 complementos de prueba en 8 platos. SQL con rol anon devuelve 2/18/21 y sin privilegio INSERT en extras. Configurador de cantidad y complementos opcionales, carrito con líneas por configuración y subtotal recalculado desde catálogo. Sin variantes obligatorias, cobertura, pedidos ni pagos. Precios de QA no confirmados; vista previa pública solo para revisión, no producción.

## 2026-12-03 — Portal restaurante QA
Portal restaurantes/portal.html: sesión independiente, membresía SQL, estado abierto, platos, categorías propias y complementos. Migración merchant_catalog_access aplicada; prueba RLS transaccional superada y revertida. Cuentas permanentes pendientes: crear dos usuarios confirmados en Auth Dashboard con contraseñas privadas, después ejecutar supabase/tests/link_qa_merchants.sql. Sin pedidos/pagos; imagen por URL/ruta, no upload; grupos de variantes pendientes. Prueba de navegador pendiente.
