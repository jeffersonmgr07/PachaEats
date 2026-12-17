// A private, ephemeral browser test. Never deploy the demo key or record a trace.
import { readFile } from 'node:fs/promises';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const key = process.env.GOOGLE_MAPS_DEMO_KEY;
let browser;
let stage = 'validar configuración';
const googleErrors = new Set();
try {
  if (!key || !/^AIza[A-Za-z0-9_-]+$/.test(key)) throw new Error('missing or invalid key');
  const { chromium } = require(process.env.PE_PLAYWRIGHT_CORE);
  browser = await chromium.launch({
    executablePath: process.env.PE_CHROME_PATH,
    headless: true,
    args: ['--no-sandbox', '--disable-dev-shm-usage', '--enable-unsafe-swiftshader']
  });
  const page = await browser.newPage({ viewport: { width: 520, height: 720 } });
  // Only log recognized diagnostic codes; never log console text, request URLs or exception objects.
  page.on('console', msg => {
    for (const match of msg.text().matchAll(/\b(?:InvalidKeyMapError|ExpiredKeyMapError|BillingNotEnabledMapError|ApiNotActivatedMapError|RefererNotAllowedMapError|OverQuotaMapError|ApiTargetBlockedMapError|REQUEST_DENIED|OVER_QUERY_LIMIT|PERMISSION_DENIED|RESOURCE_EXHAUSTED)\b/g)) googleErrors.add(match[0]);
  });
  const parent = `<!doctype html><meta charset="utf-8"><style>iframe{width:500px;height:650px;border:0}</style>
  <script>
  window.events=[];
  window.eta='';
  const token='local-smoke';
  const dest={lat:-12.1228,lng:-77.0305};
  const pos={lat:-12.1198,lng:-77.0298};
  let iframe;
  function send(type,extra={}){iframe.contentWindow.postMessage({type,token,...extra},location.origin);}
  addEventListener('message',e=>{
    if(e.origin!==location.origin||e.source!==iframe.contentWindow||e.data?.token!==token)return;
    window.events.push(e.data.type);
    if(e.data.type==='pe-map-ready')send('pe-map-start',{dest});
    if(e.data.type==='pe-map-started')send('pe-map-position',{pos,fresh:true});
    if(e.data.type==='pe-map-eta')window.eta=e.data.text;
  });
  window.addEventListener('load',()=>{
    iframe=document.createElement('iframe');iframe.src='/tracking-map.html';
    iframe.onload=()=>send('pe-map-hello');document.body.append(iframe);
  });
  window.move=()=>send('pe-map-position',{pos:{lat:-12.1201,lng:-77.0299},fresh:false});
  window.stop=()=>send('pe-map-stop');
  </script>`;
  // Fulfill only local test origin requests. Config lives in memory, not in Git checkout or an artifact.
  const frame = await readFile('tracking-map.html','utf8');
  const frameJs = await readFile('assets/js/google-tracking-frame.js','utf8');
  const pages = new Map([
    ['/qa', ['text/html',parent]],
    ['/tracking-map.html',['text/html',frame]],
    ['/assets/js/google-tracking-frame.js',['application/javascript',frameJs]],
    ['/assets/js/google-tracking-config.js',['application/javascript','window.PE_GOOGLE_TRACKING_CONFIG=Object.freeze('+JSON.stringify({googleMapsApiKey:key,googleMapsMapId:'DEMO_MAP_ID'})+');']]
  ]);
  await page.route('https://localhost/**', async route=>{
    const entry=pages.get(new URL(route.request().url()).pathname);
    await route.fulfill(entry ? {status:200,contentType:entry[0],body:entry[1],headers:{'Cache-Control':'no-store'}} : {status:404,body:''});
  });
  stage='cargar mapa y autenticar clave';
  await page.goto('https://localhost/qa',{waitUntil:'domcontentloaded',timeout:15000});
  await page.waitForFunction(()=>events.includes('pe-map-started')||events.includes('pe-map-unavailable'),null,{timeout:45000});
  if(await page.evaluate(()=>events.includes('pe-map-unavailable'))) throw new Error('unavailable');
  const map=page.frameLocator('iframe');
  await map.locator('.gm-style').first().waitFor({state:'visible',timeout:20000});
  await map.locator('.pe-tracking-marker').waitFor({state:'visible',timeout:20000});
  if(googleErrors.size) throw new Error('google error');
  console.log('PASS: carga del mapa, puente con iframe y marcador del repartidor.');
  stage='calcular ruta y ETA';
  await page.waitForFunction(()=>eta!==''||events.includes('pe-map-unavailable'),null,{timeout:45000});
  if(!await page.evaluate(()=>/^Llegada estimada: \d+ min$/.test(eta)&&!events.includes('pe-map-unavailable'))) throw new Error('route unavailable');
  console.log('PASS: una ruta y tiempo estimado de llegada con coordenadas sintéticas.');
  stage='actualizar ubicación y detener mapa';
  await page.evaluate(()=>move());
  await page.waitForTimeout(750);
  if(await page.evaluate(()=>events.includes('pe-map-unavailable'))) throw new Error('unavailable');
  await page.evaluate(()=>stop());
  await map.locator('#map').locator('.pe-tracking-marker').waitFor({state:'detached',timeout:5000});
  console.log('PASS: mensaje de actualización aceptado y cierre del mapa.');
} catch {
  console.error('FAIL: '+stage+(googleErrors.size?' ('+[...googleErrors].join(', ')+')':'')+'. Sin credenciales ni datos de cliente en este registro.');
  process.exitCode=1;
} finally {
  if(browser) await browser.close().catch(()=>{});
}
