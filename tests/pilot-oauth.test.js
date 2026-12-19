const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
function storage(){
 const m=new Map();
 return {getItem:k=>m.get(k)||null,setItem:(k,v)=>m.set(k,v),removeItem:k=>m.delete(k)};
}
for(const [role,name,page] of [['customer','cliente','clientes/login.html'],['merchant','restaurante','restaurantes/portal.html'],['rider','repartidor','repartidores/login.html']]){
 for(const cold of [false,true])test(role+' OAuth PKCE '+(cold?'cold':'warm'),async()=>{
  const localStorage=storage(),sessionStorage=storage(),url='https://example.test',expected='com.pachaeats.'+name+'.qa://auth/callback';
  let callback,listener,locationUrl,redirect,transferred=0;
  const bridge={addListener:async(_,fn)=>{listener=fn},consume:async()=>{const u=callback;callback=null;return {url:u}},open:async()=>{}};
  function boot(){
   const window={Capacitor:{getPlatform:()=>'android',isNativePlatform:()=>true,Plugins:{SocialAuth:bridge}},
    PE_CONFIG:{supabaseUrl:url},supabase:{createClient:(_,k,c)=>{
     assert.equal(c.auth.flowType,'pkce');
     return {auth:{signInWithOAuth:async({options})=>{redirect=options.redirectTo;return {data:{url:url+'/auth/v1/authorize'}}},
     exchangeCodeForSession:async code=>{assert.equal(code,'mock');return {data:{session:{access_token:'a',refresh_token:'b'}}}}}};
    }}};
   vm.runInNewContext(fs.readFileSync('assets/js/native-oauth.js','utf8'),{window,document:{currentScript:{dataset:{role}}},URL,URLSearchParams,localStorage,sessionStorage,location:{origin:'https://localhost',search:'?next=orders',replace:v=>locationUrl=v}});
   return window.PENativeOAuth;
  }
  const tick=()=>new Promise(r=>setImmediate(r));
  const api=boot();await tick();await api.start('google');assert.equal(redirect,expected);
  for(const bad of ['com.pachaeats.other.qa://auth/callback?code=mock',expected+'#access_token=bad',expected+'?code=mock#bad']){
   callback=bad;await listener();assert.equal(locationUrl,undefined);
  }
  callback=expected+'?code=mock';if(cold)boot();else await listener();await tick();
  assert.equal(locationUrl,'https://localhost/'+page+(role==='customer'?'?next=orders':''));
  const login=boot(),db={auth:{setSession:async s=>{assert.equal(s.access_token,'a');transferred++;return {}}}};
  await login.complete(db,()=>{});await login.complete(db,()=>{});assert.equal(transferred,1);
  callback=expected+'?code=mock';locationUrl=null;await listener();assert.equal(locationUrl,null);
 });
}
