# Instalación Supabase — desarrollo
1. Crear un proyecto Supabase de desarrollo, preferiblemente vacío. No ejecutar sobre una base existente sin revisar tablas y respaldos.
2. En SQL Editor, ejecutar el contenido de supabase/migrations/202612020001_foundation.sql una sola vez. La migración está envuelta en una transacción; no incluye borrados de tablas.
3. Ejecutar supabase/tests/foundation_smoke.sql; debe retornar foundation smoke: OK. No sustituye pruebas de autorización con dos cuentas.
4. En Authentication, crear dos usuarios de prueba y comprobar creación de perfiles y rol customer. No usar datos reales. Verificar que una sesión no pueda leer ni modificar direcciones de otra y que anon no lea perfiles.
5. Conservar URL y clave publishable para la siguiente fase; nunca enviar ni publicar service_role, contraseña de base de datos o claves privadas. pe-config.js todavía no está conectado al sitio.
6. No publicar ni cambiar main hasta probar Auth y RLS. Para ver demo estático ejecutar python3 -m http.server 8000 desde raíz.

## Configuración ya incorporada en develop (2026-12-03)
No repetir la migración. En Authentication > URL Configuration, agregar URL exacta de clientes/login.html del entorno de prueba a Redirect URLs; mantener Email habilitado. Clonar develop y servir con python -m http.server 8000; agregar http://localhost:8000/clientes/login.html a redirect URLs. Crear dos cuentas de prueba confirmadas. Probar login, editar perfil, logout y registro. Ejecutar opcionalmente supabase/tests/catalog_fixture.sql solo en entorno de prueba si catálogo vacío. No desplegar main todavía. Si falla la red no habrá catálogo demo automático.

## Catálogo QA de Jijunas y Pacha Wok
En el proyecto de prueba, ejecutar `supabase/tests/catalog_jijunas_pacha_wok.sql` en SQL Editor. Devuelve 10 productos de Jijunas y 8 de Pacha Wok. No ejecutar en producción. Los slugs e IDs están protegidos contra colisiones y los precios son históricos. No reemplaza datos existentes. La importación real y su verificación están pendientes. Al abrir develop servido localmente, entrar en Inicio > local y comprobar filtros, búsqueda y carrito.
