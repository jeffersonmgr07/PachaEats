const test=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const {actions}=require('../assets/js/pe-orders.js');
test('Local pickup has PIN handoff and never dispatches a rider',()=>{
 const o={status:'ready',pickup_local:true,fulfillment:'own',can_request_rider:true};
 assert.deepEqual(actions(o),[['deliver','Confirmar recojo con PIN']]);
 assert.deepEqual(actions({...o,pin_locked:true}),[]);
});
test('No couriers hides delivery-only businesses and menu items without discarding the basket catalog',async()=>{
 const b=[{id:'a',name:'A',status:'active'},{id:'b',name:'B',status:'active'}];
 const rows={pe_businesses:b,pe_products:b.map(x=>({id:x.id,business_id:x.id,name:'Meal',price_cents:2000,available:true}))};
 const db={from:n=>({select:()=>({order:()=>({range:async()=>({data:rows[n]||[]})})})}),rpc:async n=>({data:n==='pe_services_pilot'?{a:{pickup:true,delivery:false},b:{pickup:false,delivery:false}}:[]})};
 const location={pathname:'/index.html'},window={location,PE_CONFIG:{mode:'supabase',supabaseUrl:'mock',supabasePublishableKey:'sb_publishable_test'},supabase:{createClient:()=>db}};
 let banner;
 const document={createElement:()=>({setAttribute(){},style:{}}),getElementById:()=>null,querySelector:()=>({prepend:b=>banner=b.textContent})};
 vm.runInNewContext(fs.readFileSync('assets/js/pe-backend.js','utf8'),{window,location,document,URL});
 const r=await window.PEBackend.loadCatalog();
 assert.equal(r.restaurants.length,1);assert.equal(r.restaurants[0].id,'a');assert.equal(r.products.length,1);assert.equal(r.allProducts.length,2);
 assert.equal(banner,'⚠️ Por el momento, solo ofrecemos recojo en el local.');
});
test('A completed setup is scoped to one auth session across portal reloads',async()=>{
 const map=new Map([['pe_onboard_merchant','same']]);
 const localStorage={getItem:k=>map.get(k),setItem:(k,v)=>map.set(k,v)};
 const window={Capacitor:{getPlatform:()=> 'android',Plugins:{InstallPreferences:{status:async()=>({completed:true})}}}};
 const document={createElement(){throw Error('new dialog attempted')}};
 vm.runInNewContext(fs.readFileSync('assets/js/native-onboarding.js','utf8'),{window,localStorage,document});
 assert.equal(await window.PENativeOnboarding.show({role:'merchant',session:'same'}),false);
 await assert.rejects(window.PENativeOnboarding.show({role:'merchant',session:'new'}),/new dialog attempted/);
});
