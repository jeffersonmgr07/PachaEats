// Desktop presentation only. The catalog, session, cart and checkout belong to the customer app.
(() => {
  'use strict';
  const desktop = matchMedia('(min-width: 1024px)');
  const wide = matchMedia('(min-width: 1280px)');
  const byId = id => document.getElementById(id);
  const main = document.querySelector('.pe-main');
  const head = document.querySelector('.pe-head');
  const make = (tag, cls, text) => {
    const el = document.createElement(tag);
    el.className = cls;
    if (text !== undefined) el.textContent = text;
    return el;
  };
  let layout, nav, side;
  const money = cents => PE.money(cents / 100);
  function item({line, product, quote}, open) {
    const row = make('div', 'desk-item');
    const photo = make('img', '');
    photo.alt = '';
    photo.src = product.image;
    const info = make('div', 'desk-info');
    info.append(make('strong', '', product.name));
    for (const extra of quote.extras) info.append(make('small', '', extra.label));
    const step = make('div', 'desk-step');
    function control(delta) {
      const minus = delta < 0;
      const label = minus ? (line.qty === 1 ? 'Quitar' : 'Reducir cantidad de') : 'Aumentar cantidad de';
      const btn = make('button', '', minus ? (line.qty === 1 ? '×' : '−') : '+');
      btn.type = 'button';
      btn.disabled = !minus && (!open || line.qty >= 99);
      btn.setAttribute('aria-label', label + ' ' + product.name);
      btn.onclick = () => {
        const next = PEBasket.changeQuantity(PE.cart, line.key, delta, PE.data.products);
        if (!next) return;
        const index = [...row.parentElement.children].indexOf(row);
        window.PEStats?.changes?.(PE.cart,next);
        PE.cart = next;
        PE.saveCart();
        window.dispatchEvent(new CustomEvent('pe:cart'));
        const target = side.querySelectorAll('.desk-step')[index];
        const button = target?.querySelector(minus ? 'button:first-child' : 'button:last-child');
        (button && !button.disabled ? button : side.querySelector('a')).focus({preventScroll:true});
      };
      return btn;
    }
    step.append(control(-1), String(line.qty), control(1));
    info.append(step);
    row.append(photo, info, make('strong', '', money(line.qty * quote.unitCents)));
    return row;
  }
  function render() {
    if (!nav || !PE.data.products) return;
    const s = PEBasket.summary(PE.cart, PE.data.products);
    nav.querySelector('output').textContent = String(s.count);
    if (!wide.matches) return;
    const store = PE.data.restaurants.find(r => r.id === s.restaurantId);
    const service = PE.data.services?.[s.restaurantId];
    const heading = make('h2', 'desk-row', 'Tu carrito');
    heading.append(make('span', 'desk-count', String(s.count)));
    const link = make('a', 'desk-action', s.count ? 'Ir a la cesta' : 'Explorar productos');
    link.href = s.count ? 'checkout.html' : '#offers-section';
    const scroll = side.querySelector('.desk-items')?.scrollTop || 0;
    side.replaceChildren(heading);
    if (s.count) {
      const lines = make('div', 'desk-items');
      lines.append(...s.lines.map(l => item(l, store?.isOpen)));
      const subtotal = make('div', 'desk-row', 'Subtotal');
      subtotal.append(make('strong', '', money(s.cents)));
      const pickup = service?.pickup && !service.delivery;
      const note = make('small', 'desk-note', pickup ? 'Recojo en el local sin costo' : 'Confirma la entrega y el total en tu cesta.');
      side.append(make('h3', '', store?.name || 'Tu pedido'), lines, subtotal, note, link);
      lines.scrollTop = scroll;
    } else {
      const empty = make('div', 'desk-empty');
      empty.append(nav.querySelector('.desk-cart svg').cloneNode(true),
        make('strong', '', 'Tu carrito está vacío'), make('small', '', 'Agrega tus productos favoritos para verlos aquí.'));
      side.append(empty, link);
    }
  }
  function sync() {
    if (!nav || !PE.data.products) return;
    PE.cart = PEBasket.reconcile(peReadCart(), PE.data.allProducts || PE.data.products);
    window.dispatchEvent(new CustomEvent('pe:cart'));
  }
  // The existing basket bar is updated after initial catalog load and retries.
  const ready = new MutationObserver(() => {
    if (PE.data.products) { ready.disconnect(); render(); }
  });
  function setup() {
    if (!desktop.matches) {
      if (!nav) return;
      ready.disconnect();
      layout.replaceWith(main);
      nav.remove();
      nav = layout = side = null;
      document.body.classList.remove('pe-desktop');
      return;
    }
    nav = make('nav', 'desk-nav');
    nav.setAttribute('aria-label', 'Cuenta y pedidos');
    nav.innerHTML = `
      <a href="index.html#restaurants-section">Locales</a>
      <a href="seguimiento-pedido.html"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="M5 3h14v18l-7-4-7 4ZM8 7h8m-8 4h6"/></svg>Mis pedidos</a>
      <a href="clientes/perfil.html"><svg aria-hidden="true" viewBox="0 0 24 24"><circle cx="12" cy="7" r="4"/><path d="M4 21v-2a8 8 0 0 1 16 0v2Z"/></svg>Mi perfil</a>
      <a class="desk-cart" href="checkout.html"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="M4 8h16l1 13H3ZM8 10V6a4 4 0 0 1 8 0v4"/></svg>Ver mi carrito <output>0</output></a>`;
    side = make('aside', 'desk-side');
    side.setAttribute('aria-label', 'Resumen del carrito');
    side.textContent = 'Cargando carrito…';
    layout = make('div', 'desk-layout');
    main.before(layout);
    layout.append(main, side);
    head.append(nav);
    document.body.classList.add('pe-desktop');
    if (PE.data.products) sync();
    else ready.observe(byId('basket-count'), {childList:true});
  }
  desktop.addEventListener('change', setup);
  wide.addEventListener('change', render);
  window.addEventListener('pe:cart', render);
  window.addEventListener('storage', e => { if (e.key === PE_CART_KEY || e.key === null) sync(); });
  window.addEventListener('pageshow', e => { if (e.persisted) sync(); });
  setup();
})();
