(function(){
  'use strict';
  const labels={google:'Google',facebook:'Facebook','custom:tiktok':'TikTok'};
  const icons={google:'G',facebook:'f','custom:tiktok':'♪'};
  const colors={google:'#4285f4',facebook:'#1877f2','custom:tiktok':'#111'};
  function mount({form,db,role,status}){
    if(!form||!db||!['customer','merchant','rider'].includes(role))return;
    if(form.previousElementSibling?.classList.contains('pe-social-auth'))return;
    const native=window.Capacitor?.isNativePlatform?.()===true;
    // Native Android opens an external browser with PKCE; never authenticate inside a WebView.
    if(native&&!window.PENativeOAuth)return;
    const host=document.createElement('section');
    host.className='pe-social-auth';
    host.setAttribute('aria-label','Acceso con redes sociales');
    const providers=role==='customer'?['google','facebook',...(window.PE_CONFIG?.socialTikTokEnabled===true?['custom:tiktok']:[])]:['google'];
    const buttons=[];
    for(const provider of providers){
      const button=document.createElement('button');button.type='button';button.className='pe-social-button';
      const icon=document.createElement('span');icon.className='pe-social-icon';icon.textContent=icons[provider];icon.style.color=colors[provider];icon.setAttribute('aria-hidden','true');
      button.append(icon,document.createTextNode('Continuar con '+labels[provider]));
      button.addEventListener('click',async()=>{
        buttons.forEach(b=>b.disabled=true);
        try{
          if(native){await window.PENativeOAuth.start(provider);buttons.forEach(b=>b.disabled=false);return;}
          const target=new URL(role==='merchant'?'portal.html':'login.html',location.href);
          // The currently registered allow-list is the canonical Pacha Eats preview domain.
          if(target.origin==='https://jeffersonmgr07.github.io'&&target.pathname.startsWith('/PachaEats/preview/')){status('Abre pachaeats.com para continuar con tu cuenta social.');location.assign('https://pachaeats.com'+target.pathname.replace('/PachaEats',''));return;}
          if(role==='customer'){
            const next=new URLSearchParams(location.search).get('next');
            if(['orders','addresses','addresses-cart'].includes(next))target.searchParams.set('next',next);
          }
          const {data,error}=await db.auth.signInWithOAuth({provider,options:{redirectTo:target.href,skipBrowserRedirect:true}});
          if(error||!data?.url)throw Error('OAuth no disponible');
          const url=new URL(data.url);
          if(url.protocol!=='https:'||url.origin!==new URL(window.PE_CONFIG.supabaseUrl).origin)throw Error('Destino OAuth no válido');
          location.assign(url.href);
        }catch{status('No pudimos conectar con '+labels[provider]+'. Intenta nuevamente o usa tu correo.');buttons.forEach(b=>b.disabled=false);}
      });
      buttons.push(button);host.append(button);
    }
    const separator=document.createElement('p');separator.className='pe-social-divider';separator.textContent='O continúa con tu correo';host.append(separator);
    form.before(host);
    // Callers await the native callback before restoring existing sessions.
    if(!document.getElementById('pe-social-style')){
      const style=document.createElement('style');style.id='pe-social-style';
      style.textContent='.pe-social-auth{display:grid;gap:10px;margin:16px 0 10px}.pe-social-auth .pe-social-button{width:100%;display:flex;align-items:center;justify-content:center;gap:10px;background:#fff;color:#222;border:1px solid #d6d6d6;border-radius:14px;padding:12px;min-height:48px;font:inherit;font-weight:600;box-shadow:none;margin:0}.pe-social-auth .pe-social-button:focus-visible{outline:2px solid #e21f0c;outline-offset:2px}.pe-social-auth .pe-social-button:disabled{opacity:.65}.pe-social-icon{font-size:22px;font-weight:800;line-height:1}.pe-social-divider{text-align:center;color:#666;font-size:13px;margin:6px 0}';
      document.head.append(style);
    }
  }
  async function complete(db,status){if(window.PENativeOAuth)await window.PENativeOAuth.complete(db,status);}
  window.PESocialAuth=Object.freeze({mount,complete});
})();
