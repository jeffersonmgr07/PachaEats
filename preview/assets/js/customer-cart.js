(async function(){
  const state=document.getElementById('cart-state'),items=document.getElementById('cart-items'),subtotal=document.getElementById('cart-subtotal');
  const render=()=>{items.replaceChildren();let cents=0;for(const line of PE.cart){
    const p=PE.data.products.find(x=>x.id===line.id);if(!p)continue;
    const quote=window.PEBasket.quote(p,line.extraIds||[]);if(!quote)continue;
    const row=document.createElement('div');row.className='cart-line';
    const name=document.createElement('div');const label=document.createElement('span');label.textContent=line.qty+' × '+p.name;name.append(label);
    if(quote.extras.length){const extra=document.createElement('small');extra.style.display='block';extra.textContent=quote.extras.map(e=>e.label).join(' · ');name.append(extra);}
    const price=document.createElement('strong');const value=quote.unitCents*line.qty;cents+=value;price.textContent=PE.money(value/100);
    const b=document.createElement('button');b.type='button';b.className='btn btn-soft';b.style.width='auto';b.style.margin='0';b.textContent='Quitar';
    b.addEventListener('click',()=>{PE.remove(window.PEBackend.live?line.key:p.id);render();});row.append(name,price,b);items.append(row);
  }state.textContent=items.children.length?'Revisa tus productos.':'Tu carrito está vacío.';subtotal.textContent='Subtotal: '+PE.money(cents/100);};
  try{await PE.load();render();}catch{state.textContent='No pudimos cargar el catálogo. Vuelve al inicio e intenta nuevamente.';}
})();