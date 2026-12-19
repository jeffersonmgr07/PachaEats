# Android · piloto privado del 18 de diciembre de 2026

Versión 1.0.0-piloto.3, versionCode 4. Compilación 50417959378 del commit b27e8b2e252432c1f15030f59515dc6d9c710ae4. Los cuatro paquetes usan los identificadores registrados en pachaeats-bf627, sin depuración. La firma se realizó fuera de GitHub. Se comprobaron las firmas v2 y v3 contra certificados distintos por rol.

## Continuidad de firma

Conservar las cuatro claves PKCS12 con una copia de recuperación cifrada y guardar sus contraseñas por separado. El alias de cada clave coincide con el identificador de su paquete. Ningún secreto de firma debe entrar al repositorio. Para las siguientes versiones usar el mismo paquete y certificado, incrementar versionCode por encima del instalado y probar una actualización conservando datos. Antes de publicar en Google Play comprobar que la clave de firma de la app coincide con la instalada manualmente.

## Prueba en equipos físicos

1. Instalar las nuevas apps. Las versiones .qa usan otro paquete. Evitar dejar abiertas ambas versiones de un mismo rol. Iniciar sesión con correo. Verificar las redirecciones de Google de Cliente, Restaurante y Repartidor y registrar las huellas de firma en Firebase.
2. En Restaurante abrir Jijunas (prueba), aceptar permisos, comprobar las alertas y dejar la app en segundo plano. En Repartidor habilitar notificaciones, ubicación y disponibilidad. Usar una modalidad que solicite repartidor de la plataforma.
3. En Clientes entrar con la cuenta autorizada, añadir dos unidades de La Clásica simple, elegir una dirección de prueba cubierta y revisar el total. Abrir Mercado Pago. Confirmar que el restaurante aún no recibe el pedido. Usar únicamente la tarjeta de prueba del panel y el escenario APRO. Volver al carrito y consultar el resultado.
4. Comprobar que hay un solo pedido y que la alarma cesa al aceptar. Marcar listo, aceptar el reparto, comprobar navegación, recojo y entrega con PIN. Verificar seguimiento, valoración y liquidación simulada en Administración.
5. Repetir con pago rechazado y vencido. Ninguno debe despacharse. Revisar cierre de la app y reintentos sin duplicados.

## Antes del lanzamiento comercial

El piloto usa pe-checkout-qa y órdenes ORDTST. La compilación sin --pilot bloquea los pagos. Seguir docs/checkout-pedido-qa.md. El borrador paid-orders.sql es anterior a Orders y no debe instalarse. Aislar cuentas, datos y notificaciones reales. Validar precios, cobertura, horarios y políticas. Confirmar con Mercado Pago la modalidad de recaudo por cuenta de restaurantes. Preparar las credenciales, la firma y el flujo Orders de producción, impedir pedidos directos sin pago y verificar devoluciones, acreditaciones tardías, duplicados y conciliación. No hay reparto automático del dinero.

## SHA-256 de las APK firmadas

```
9475e69cbab30dd965c34febc3d46e32d6e33fad4cc116f7dceafd6c8cf8c410  PachaEats-Admin-Piloto-1.0.0-3.apk
25ee660b379a36644363cfff9b421d445ed7bf1ef37799d57d7bacbefd1cf502  PachaEats-Clientes-Piloto-1.0.0-3.apk
1b9a9e74a0fb2eafbdbbeb9e142a3d9736e4dc85fab2962454e48f549d025555  PachaEats-Repartidores-Piloto-1.0.0-3.apk
a78d41c7e350a39932ebf8a2f7bdeafa8469ff1e61cfd0af45cc96db691b1dcb  PachaEats-Restaurantes-Piloto-1.0.0-3.apk
```

## Piloto 4 · versión vigente para Android

Compilación 50435089836 del commit 1d1bead524bb456764a58b3dead1f8750c5b1347, versionCode 5. Paquetes, certificados v2/v3 y contenido de scripts verificados. Actualizar encima del Piloto 3. Las aplicaciones antiguas que no usan Mercado Pago ya no pueden crear pedidos directamente. Las versiones de la web pública siguen pendientes de actualización.

- Repartidor. Abrir Completar datos y documentos para la solicitud pendiente. Usar datos ficticios. Registrar correo, celular peruano de 9 dígitos, foto de perfil y documento de identidad. En moto y auto adjuntar también licencia y SOAT. La tarjeta de propiedad se puede entregar después, antes de la aprobación.
- Administración. En Solicitudes, abrir Revisar documentos, visualizar y aceptar cada imagen o solicitar corrección. Guardar la revisión manual. Aprobar solo al completar requisitos. Para comercios comprobar identidad, licencia municipal, autorización sanitaria si corresponde y datos del establecimiento. Las verificaciones son manuales.
- Comercio. Configuración → Servicios del local. Activar delivery, recojo o ambos. Se habilitó recojo en Jijunas (prueba) para el recorrido inicial. Otros locales deben habilitarlo. Reservas en mesa quedan para otra versión.
- Cliente. El catálogo comprueba la disponibilidad a 15 km de cada establecimiento con posiciones de los últimos dos minutos, excluyendo repartidores ocupados. Se vuelve a consultar al cotizar y reservar. No se garantiza disponibilidad posterior al inicio del pago. Elegir Recojo en el local para verificar envío cero y entrega con PIN desde Listo. Confirmar la leyenda Piloto 4 al abrir el carrito y utilizar Mercado Pago con datos ficticios. No procesar pagos reales.
- Operación. La solicitud de ubicación y notificaciones aparece en el portal por sesión. Probar cerrar sesión, entrar, navegar a pedidos y volver. Verificar en celulares la apertura del navegador y el regreso a Clientes con el pago de la reserva.

Pruebas de base de datos con rollback en supabase/tests/pilot-review.sql y pilot-pickup.sql. Se usan cuentas sintéticas. No se aprueban usuarios reales.

### SHA-256 del Piloto 4

```
a9bfc05cf8da1586dc260fef30384c083fee4478648c8dfee5eaeec3f1e085ef  PachaEats-Admin-Piloto-1.0.0-4.apk
e59b0111f9bcb028d8dd2581e2facea644d14c3c1f5ba2941a27c44a364b296e  PachaEats-Clientes-Piloto-1.0.0-4.apk
62e1ce86a57ffcc6ec23a1b85c89adb41c12a887c9d94bd4c21179bb006964ab  PachaEats-Repartidores-Piloto-1.0.0-4.apk
27bbc50b9721a6455b69e1b19030a9a8bc5c2ce30a6dbae26b38e9f09dada878  PachaEats-Restaurantes-Piloto-1.0.0-4.apk
```

## Piloto 5 · distribución pública para pruebas

Versión 1.0.0-piloto.5, versionCode 6, compilación 50436252620 y publicación 50436989468. La página https://descargas.pachaeats.com/ selecciona la última publicación de GitHub que incluye los cuatro paquetes. Verificar que aparezca qa-2026.12.18-piloto-5 antes de descargar. El sitio conserva enlaces anteriores si falla la consulta dinámica. Se requiere GitHub público hasta migrar los enlaces. La APK de administración es pública y el acceso sigue restringido por cuenta y segundo factor.

- Comercios y repartidores usan el correo verificado de su cuenta. El parámetro de correo anterior se ignora. En el alta de repartidores solo se solicita el celular como dato de contacto adicional.
- En delivery, el carrito propone WhatsApp del perfil, luego celular. Si faltan ambos, ingresar el número para el pedido. Se puede cambiar sin modificar el perfil. El recojo en local no lo pide.
- En camino, el repartidor asignado puede abrir el chat de WhatsApp o el marcador telefónico. El teléfono no se envía en ofertas, historial ni a otros repartidores. Se elimina la copia de contacto del pedido al terminar, cancelar o rechazar. El perfil conserva sus propios datos. Prueba transaccional en supabase/tests/pilot-contact.sql. Verificar en Android con dos equipos de confianza. No se inicia automáticamente una llamada ni se envían mensajes.
- Para próximas publicaciones, no reutilizar los archivos de firma pública de este build. El flujo comprueba las huellas de los APK firmados sin recibir claves privadas.

### SHA-256 del Piloto 5

```
02086fd3f1cfbb9b302c4fc02c87c364dcc30a68b2c7579e3706951a52d21941  PachaEats-Admin-Piloto-1.0.0-5.apk
4c1562dc9b3318e9bfbe072854d98ea03e0270a5493fef3d896c677edbe6bc67  PachaEats-Clientes-Piloto-1.0.0-5.apk
5f1089aaa2b8fe172269ae498cdfe901b54513882e5a5150790f83b771dc0917  PachaEats-Repartidores-Piloto-1.0.0-5.apk
debc5de3202181a8201b92f0ba9fb9487360224e92d00aa759497bf8bc614e16  PachaEats-Restaurantes-Piloto-1.0.0-5.apk
```

## Piloto 6 · WhatsApp del cliente

Registro por correo con WhatsApp obligatorio. En el primer acceso social y en cuentas sin WhatsApp, completar el contacto antes de comprar. Perú usa +51 y nueve dígitos con 9 inicial. El teléfono alternativo es opcional. Cambiar el contacto en un pedido no cambia el perfil. Se comprueba el formato sin verificar la titularidad por código.

Comprobar en Android con una cuenta nueva y otra existente. Cerrar sesión, volver a entrar y verificar que no se repita el formulario. Revisar que el repartidor asignado reciba el contacto elegido durante la entrega. Mercado Pago sigue en pruebas.

Pruebas automatizadas locales y en Supabase con transacciones revertidas. Ejecutar npm test y los casos whatsapp, pilot-contact, pilot-pickup y checkout-orders-qa en supabase/tests.
