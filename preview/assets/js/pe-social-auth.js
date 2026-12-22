(function(){
  'use strict';
  const labels={google:'Google',azure:'Microsoft',facebook:'Facebook','custom:tiktok':'TikTok','tiktok-sandbox':'TikTok (prueba)'};
  // Brand symbols are presentation only; OAuth continues to be handled by Supabase.
  // Google Identity branding: https://developers.google.com/identity/branding-guidelines
  // Facebook brand guidance: https://www.meta.com/brand/resources/facebook/logo/
  const icons={
    azure:'<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="#f25022" d="M1 1h10v10H1z"/><path fill="#7fba00" d="M13 1h10v10H13z"/><path fill="#00a4ef" d="M1 13h10v10H1z"/><path fill="#ffb900" d="M13 13h10v10H13z"/></svg>',
    google:'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" aria-hidden="true" focusable="false"><path fill="#4285F4" d="M43.61 24.46c0-1.36-.12-2.66-.35-3.92H24v7.42h11a9.4 9.4 0 0 1-4.08 6.18v5.13h6.6c3.86-3.55 6.09-8.78 6.09-14.81Z"/><path fill="#34A853" d="M24 44c5.52 0 10.15-1.83 13.53-4.95l-6.6-5.13c-1.83 1.23-4.17 1.96-6.93 1.96-5.33 0-9.84-3.6-11.45-8.43H5.73v5.3A20 20 0 0 0 24 44Z"/><path fill="#FBBC05" d="M12.55 27.45a12.02 12.02 0 0 1 0-6.9v-5.3H5.73a20 20 0 0 0 0 17.5l6.82-5.3Z"/><path fill="#EA4335" d="M24 12.12c3 0 5.69 1.03 7.81 3.05l5.86-5.85C34.14 6.03 29.52 4 24 4A20 20 0 0 0 5.73 15.25l6.82 5.3C14.16 15.72 18.67 12.12 24 12.12Z"/></svg>',
    facebook:'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" aria-hidden="true" focusable="false"><circle cx="12" cy="12" r="12" fill="#0866FF"/><path fill="#fff" d="M16.67 15.47l.53-3.47h-3.33V9.75c0-.95.46-1.88 1.95-1.88h1.52V4.92a18.45 18.45 0 0 0-2.69-.23c-2.75 0-4.55 1.67-4.55 4.69V12H7.05v3.47h3.05v8.38a12.2 12.2 0 0 0 3.77 0v-8.38z"/></svg>'
  };
  function brandIcon(provider){
    const icon=document.createElement('span');icon.className='pe-social-icon';icon.setAttribute('aria-hidden','true');
    if(icons[provider])icon.innerHTML=icons[provider];else icon.textContent='♪';
    return icon;
  }
  let audience;
  function mount({form,db,role,status}){
    audience=role;
    if(!form||!db||!['customer','merchant','rider'].includes(role))return;
    if(form.previousElementSibling?.classList.contains('pe-social-auth'))return;
    const native=window.Capacitor?.isNativePlatform?.()===true;
    // Native Android opens an external browser with PKCE; never authenticate inside a WebView.
    if(native&&!window.PENativeOAuth)return;
    const host=document.createElement('section');
    host.className='pe-social-auth';
    host.setAttribute('aria-label','Acceso con redes sociales');
    const providers=role==='customer'?['google','facebook',...(window.PE_CONFIG?.socialTikTokEnabled===true?['custom:tiktok']:[])]:['google',...(role==='merchant'&&window.PE_CONFIG?.socialMicrosoftEnabled===true?['azure']:[])];
    // Explicit browser-only QA entry; normal web and installed APKs remain unchanged.
    if(role==='customer'&&!native&&window.location?.origin==='https://pachaeats.com'&&new URLSearchParams(window.location.search).get('tiktok')==='sandbox')providers.push('tiktok-sandbox');
    const buttons=[];
    for(const provider of providers){
      const button=document.createElement('button');button.type='button';button.className='pe-social-button';
      const icon=brandIcon(provider);
      button.append(icon,document.createTextNode('Continuar con '+labels[provider]));
      button.addEventListener('click',async()=>{
        buttons.forEach(b=>b.disabled=true);
        try{
          if(provider==='tiktok-sandbox'){window.location.assign('https://pachaeats.com/preview/clientes/tiktok-sandbox.html');return;}
          if(native){await window.PENativeOAuth.start(provider);buttons.forEach(b=>b.disabled=false);return;}
          const target=new URL(role==='merchant'?'portal.html':'login.html',location.href);
          // The currently registered allow-list is the canonical Pacha Eats preview domain.
          if(target.origin==='https://jeffersonmgr07.github.io'&&target.pathname.startsWith('/PachaEats/preview/')){status('Abre pachaeats.com para continuar con tu cuenta social.');location.assign('https://pachaeats.com'+target.pathname.replace('/PachaEats',''));return;}
          if(role==='customer'){
            const next=new URLSearchParams(location.search).get('next');
            if(['orders','addresses','addresses-cart'].includes(next))target.searchParams.set('next',next);
          }
          const {data,error}=await db.auth.signInWithOAuth({provider,options:{redirectTo:target.href,skipBrowserRedirect:true,...(provider==='azure'?{scopes:'email'}:{})}});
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
      style.textContent='.pe-social-auth{display:grid;gap:10px;margin:16px 0 10px}.pe-social-auth .pe-social-button{width:100%;display:flex;align-items:center;justify-content:center;gap:10px;background:#fff;color:#1f1f1f;border:1px solid #747775;border-radius:14px;padding:12px 16px;min-height:48px;font:inherit;font-weight:500;line-height:20px;box-shadow:none;margin:0;cursor:pointer;transition:background-color .15s,border-color .15s}.pe-social-auth .pe-social-button:hover:not(:disabled){background:#f8f9fa}.pe-social-auth .pe-social-button:active:not(:disabled){background:#eef0f2}.pe-social-auth .pe-social-button:focus-visible{outline:2px solid #e21f0c;outline-offset:2px}.pe-social-auth .pe-social-button:disabled{opacity:.65}.pe-social-icon{display:inline-flex;align-items:center;justify-content:center;width:20px;height:20px;flex:0 0 20px;line-height:1}.pe-social-icon svg{display:block;width:100%;height:100%}.pe-social-divider{text-align:center;color:#666;font-size:13px;margin:6px 0}';
      document.head.append(style);
    }
  }
  async function complete(db,status){
    if(window.PENativeOAuth)await window.PENativeOAuth.complete(db,status);
    // A welcome email must never block restoration of the Google session.
    try{
      const u=(await db.auth.getSession()).data?.session?.user;
      if(!audience||u?.app_metadata?.provider!=='google'||Date.now()-Date.parse(u.created_at)>43200000)return;
      const key='pe_welcome_'+u.id;
      if(localStorage.getItem(key))return;
      const send=db.functions.invoke('pe-google-welcome',{body:{audience}}).then(r=>{
        if(!r.error&&r.data?.sent)localStorage.setItem(key,'1');
      });
      await Promise.race([send,new Promise(resolve=>setTimeout(resolve,1800))]);
    }catch{}
  }
  window.PESocialAuth=Object.freeze({mount,complete});
})();
