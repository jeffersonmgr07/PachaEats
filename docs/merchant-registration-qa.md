# Registro de restaurantes — QA 17/12/2026

Google y correo confirmado comparten la misma solicitud. La autoridad para aprobar es el administrador con MFA. El establecimiento pendiente queda cerrado; la solicitud privada guarda el documento y el domicilio fiscal, que no se publican en la ficha de clientes. Tras la aprobación se solicita completar ubicación de recojo, horarios y modalidad de entrega. Una solicitud inicial por cuenta, por ahora; las sucursales adicionales mantienen el mecanismo de asignación administrativa existente y no se crean automáticamente.

## Catálogos y cobertura
- Perú por defecto; 25 departamentos (incluyendo Callao), 196 provincias y 1893 distritos, mediante códigos UBIGEO del catálogo SISCONCODE 2026 del INEI: https://www.inei.gob.pe/. Referencia de códigos y nombres: https://github.com/Rodasluis/Peru-maps/blob/main/salida/ubigeos_2026.csv. Solo se reutilizan hechos (nombres y códigos), no geometrías ni código del repositorio; se conservan la grafía y códigos de Lima utilizados por el sistema operativo.
- Países y territorios: ISO 3166-1, nombres en español y prefijos internacionales de https://github.com/google/libphonenumber (Apache-2.0). Los números se normalizan a E.164; se valida formato, no titularidad ni existencia del WhatsApp. DNI/RUC se validan por formato, no contra RENIEC/SUNAT.
- País extranjero: domicilio fiscal mediante campos libres de región/ciudad; la ubicación operativa permanece en Perú. El registro de domicilios nacionales no amplía la cobertura de pedidos, que se sigue administrando por separado.

## Operación y pruebas
- Migración 20261217075952: reemplaza el check antiguo de Lima por una relación válida de departamento/provincia/distrito, añade datos privados, compatibilidad de solicitudes antiguas y RPC de revisión exclusiva del administrador.
- Prueba transaccional de Supabase con sesiones sintéticas Google y correo, datos ficticios, rechazo de entradas inválidas, revisión y aprobación, separación fiscal/recojo, RLS de negocio pendiente y rollback.
- Prueba unitaria de catálogo y formulario. CI ejecuta pruebas de regresión, prueba de formulario móvil y compilación/firma/verificación de las cuatro APK QA antes del release.
- Pendiente comprobación presencial de OAuth y correo de confirmación, aprobación, configuración y alta de un restaurante real.
- El flujo y mapa de pedidos conservan OpenStreetMap. No se activa facturación Google Maps.
- Para la marca de acceso Google: configurar nombre y logo en Google Auth Platform > Branding y verificar dominio. El host del callback Supabase no se cambia desde el formulario; un dominio personalizado auth.pachaeats.com requiere configuración DNS/OAuth, plan y complemento de Supabase. No se activa ni se modifica billing.
