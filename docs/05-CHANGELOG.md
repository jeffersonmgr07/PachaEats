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
