# Validación comercial Izipay Online — Pacha Eats
Fecha: 2026-12-20 (Lima).
## Alcance
Revisión previa a la validación del comercio. No equivale a autorización, certificación ni lanzamiento comercial. La integración Izipay REST se encuentra en TEST; no envía pedidos reales.
## Hallazgos de la revisión en navegador
- El dominio principal mostraba una antigua tienda con catálogo JSON, carrito y checkout simulado. Se actualizó el inicio de main para enlazar/redirigir a la tienda actual /preview/. Las rutas históricas no fueron borradas.
- La tienda actual carga catálogo de Supabase, establecimientos, disponibilidad y precios en PEN.
- La página legal pública solo mostraba una política de repartidores; términos generales, privacidad y compras/devoluciones están en borrador en el administrador.
- El checkout web de /preview/ aún confirma pedidos de prueba sin cobro. No activar producción hasta finalizar el flujo real.
- Pantalla Izipay QA: https://pachaeats.com/preview/clientes/izipay-qa.html (solo tester autorizado).
## Lista de cierre
| Requisito | Estado | Aceptación pendiente |
|---|---|---|
| Dominio HTTPS | Revisado | Confirmar redirección y enlaces vigentes |
| Catálogo, carrito, importes en PEN | Catálogo observado | Confirmar aliados y precios capaces de operar |
| Cuenta y registro | Implementados | Prueba de nueva cuenta y recuperación |
| Pedido identificable | Implementado QA | Prueba E2E con un pago aprobado y uno rechazado |
| Integración Izipay segura | IPN de TEST, formulario y backend preparados | Crear formToken real TEST, comprobar IPN firmada, idempotencia, estado y cierre de navegador |
| Identidad de titular | Pendiente | Confirmar si la afiliación se mantendrá como persona natural o empresa; datos fiscales y titular de abono coherentes |
| Marketplace y liquidación | Pendiente confirmación comercial | Consultar expresamente aceptación de cobro de pedidos de restaurantes afiliados y liquidación posterior |
| Términos, privacidad y compras/devoluciones | Borradores | Titular, domicilio comercial, contacto, plazos, revisión jurídica y publicación independiente |
| Atención al cliente | Enlace implementado | Correo, teléfono, horario, canal y plazo de atención real y visible |
| Entrega y seguimiento | Implementado QA | Cobertura, tarifa previa y entrega con PIN; prueba sin cobro y prueba autorizada posterior |
| Libro de Reclamaciones | Página existente | Verificar envío y constancia, identidad del proveedor y tratamiento |
| Seguridad | Solo pruebas | Renovar credenciales expuestas y mantener secretos en Supabase; probar 3DS según medio disponible |
| Producción | No habilitada | Aprobación comercial, credenciales nuevas, webhook PROD separado, prueba real autorizada y reversa si corresponde |
## Fuentes oficiales
- https://online.izipay.pe/static/files/terminos-condiciones-izipay.pdf (comercio electrónico: obligaciones y anexos 2–4).
- https://www.izipay.pe/izipay-online/
- https://secure.micuentaweb.pe/doc/es-PE/guides/ipn/index.html
- https://secure.micuentaweb.pe/doc/es-PE/rest/V4.0/javascript/redirection/quick_start_smartform.html
## Nota
No incorporar logos de proveedores o medios no habilitados como si estuvieran autorizados; no falsear catálogos, actividad o afiliación. No enviar credenciales ni información personal en el repositorio.
