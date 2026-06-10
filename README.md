# Pacha Eats V3 - Marketplace local pre-backend

Proyecto web tipo Rappi/Uber Eats para clientes, restaurantes, repartidores y administrador.

## Versión actual

Esta versión mantiene el diseño de Pacha Eats y agrega una preparación completa para operar con Google Apps Script como backend MVP.

## Carpetas clave

- `assets/`: estilos, imágenes, datos y scripts del frontend.
- `clientes/`: páginas del cliente.
- `restaurantes/`: login, registro y panel de restaurantes.
- `repartidores/`: login, registro y panel de repartidores.
- `admin/`: panel administrativo.
- `appscript-backend/`: backend MVP listo para copiar en Apps Script.
- `docs/`: roadmap, modelo de negocio y plan técnico.
- `payments/`: notas de integración con pasarelas.

## Cómo probar localmente

```bash
python3 -m http.server 8000
```

Abrir `http://localhost:8000`.

## Backend Apps Script

Revisar `appscript-backend/README_APPS_SCRIPT.md` y `appscript-backend/DEPLOYMENT_GUIDE.md`.
