# Manual cliente — borrador demo
Se puede navegar por restaurantes y productos y añadir al carrito local. El checkout y el seguimiento son simulaciones; no enviar dinero ni datos personales reales. Registro, direcciones guardadas y pedidos productivos pendientes. Se actualizará al conectar Auth.

## Nuevo inicio móvil
Abre Inicio, busca un plato o local, toca una categoría para filtrar y usa los puntos del banner para cambiar de campaña. Toca la dirección para escribir una referencia o solicitar GPS; confirma para guardarla solo en ese navegador, o quítala desde el mismo diálogo. El GPS requiere permiso y HTTPS/localhost; no valida cobertura. Pulsa + para añadir un plato disponible de un local abierto; el inicio impide mezclar comercios. El botón del carrito abre el checkout anterior, que sigue simulado. No ingresar datos reales ni pagar en demo. Navegación inferior: Inicio, Locales, Ofertas, Pedidos y Mi perfil (las otras pantallas siguen en el diseño anterior).

## Modo conectado en develop
El inicio muestra los comercios activos de Supabase. Si no hay registros, se muestra vacío. Inicia sesión o crea cuenta con correo y contraseña; confirma correo si se solicita. Mi perfil permite cambiar el nombre y cerrar sesión. El carrito muestra subtotal de productos; no permite confirmar pedidos ni pagar. No usar datos personales reales hasta validar seguridad.

## Carta de un restaurante
Selecciona un local para ver su portada, logo, estado y carta. Usa el buscador y categorías del propio menú. Pulsa + para añadir un producto de un local abierto; el carrito no mezcla establecimientos. Regresa con Todos los locales. Los restaurantes identificados como prueba y sus precios no son ofertas reales. El checkout sigue bloqueado.

Pulsa + en un producto para abrir su ficha, seleccionar cantidad y complementos opcionales disponibles. El total se actualiza al marcar opciones. El carrito separa las configuraciones y permite quitar cada línea. Los complementos aparecen en ocho productos de prueba; otros solo permiten cantidad. No se confirma pedido ni pago.

## 2026-12-05 — Correcciones de acceso, fotos y carrito
Auth registró HTTP 200 para Jijunas y conserva rol merchant/owner. Se corrigió e.currentTarget después de await capturando el formulario sincrónicamente; errores de credenciales diferenciados de carga de portal, con reintento sin perder sesión. Ojo de contraseña en cliente/registro y comercio, preparado en pantallas no habilitadas de admin/repartidor. 15 fotos originales del ZIP redimensionadas a hasta 520 px WebP incorporadas a GitHub. Portadas con platos propios de cada local. Isotipo cliente ajustado a 30 px dentro de marco 48 px. Barra flotante carrito con cantidad y subtotal, rediseño de cesta con edición de variantes, cantidades, vaciado y mínimo de S/20. Pago permanece deshabilitado. Prueba móvil y login real pendientes; sin cambiar credenciales ni habilitar pedidos.

## 2026-12-05 — Direcciones y cotización QA
Direcciones persistentes en pe_addresses con RLS existente: alta, edición, eliminación, selección privada por sesión, mapa Leaflet editable y GPS. RPC invoker pe_quote_delivery_qa exige rol customer, dirección propia, restaurante activo, distrito Pachacámac y radio 3 km Haversine; tarifa plana provisional S/6 y mínimo S/20. No es ruta vial ni perímetro oficial, ni tarifa comercial; falta validar distrito por polígono, rutas, tarifas y modalidad de reparto. Pacha Wok sin coordenadas; ambos locales sin modalidad definida al verificar. Carrito muestra subtotal, envío y total estimados; compra y cobro siguen deshabilitados. Prueba SQL de CRUD, aislamiento, radio y falta de coordenadas revertida; prueba navegador pendiente. No se modificaron cuentas ni ubicaciones reales.
