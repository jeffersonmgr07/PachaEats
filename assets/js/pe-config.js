/* Configuración pública de desarrollo. Nunca publicar service_role ni sb_secret. */
window.PE_CONFIG = Object.freeze({
  mode: 'supabase',
  // Hosted Google Maps renderer uses a website-restricted browser key, not localhost or an APK secret.
  googleMapsFrameUrl: 'https://descargas.pachaeats.com/tracking-map.html',
  // Enable only after approved TikTok Login Kit, compatible provider and verified-email onboarding.
  socialTikTokEnabled: false,
  socialMicrosoftEnabled: false, // Enable after Azure provider and callback are configured.
  supabaseUrl: 'https://wxuovtlutdxudjztxqog.supabase.co',
  supabasePublishableKey: 'sb_publishable_5tJS_No0035nuLfiCk6itw_YP1YzV_N'
});
