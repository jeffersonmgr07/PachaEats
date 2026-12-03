# Base de datos
Migración inicial: supabase/migrations/202612020001_foundation.sql.
auth.users es la identidad; pe_profiles y private.pe_user_roles se inicializan desde trigger de registro (rol customer; no se confía en metadata). pe_addresses pertenece al usuario; pe_businesses representa comercios; pe_categories y pe_products forman el catálogo; private.pe_business_members prepara membresías internas.
RLS y privilegios: lectura pública solo de catálogo activo, perfiles y direcciones solo del propietario, roles y membresías privados. Escritura de catálogo no habilitada a clientes. Altas de roles privilegiados solo por procedimiento administrativo futuro; no existe UI.
Precios en céntimos PEN; no usar float monetario. Coordenadas opcionales con validación básica; PostGIS, cobertura y pedidos en migraciones posteriores. Nombres pe_ elegidos para distinguir las tablas nuevas de esquemas históricos; revisar antes de importar una base previa.
