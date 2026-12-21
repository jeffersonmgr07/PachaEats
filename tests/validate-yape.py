from playwright.sync_api import sync_playwright
import zipfile,re
z=zipfile.ZipFile('live-unsigned.apk')
read=lambda p:z.read('assets/public/'+p).decode()
with sync_playwright() as pw:
 b=pw.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-sandbox'])
 page=b.new_page(viewport={'width':360,'height':740})
 page.set_default_timeout(3000)
 page.on('pageerror',lambda e:print(str(e)[:140]))
 page.route('**/*',lambda r:r.fulfill(body=re.sub('<script.*?</script>','',read('checkout.html'),flags=re.S),content_type='text/html') if r.request.url.endswith('checkout.html') else r.fulfill(body='ok'))
 page.goto('https://localhost/checkout.html')
 page.add_script_tag(content=read('assets/js/pe-basket.js'))
 page.evaluate("""()=>{
 const id='1d59cce1-5fb7-415d-ad92-adaa81aa5326',restaurantId='eaf03000-0000-4000-8000-000000000001';
 const p={id,restaurantId,name:'Porción de papas fritas',priceCents:300,price:3,available:true,optionGroups:[],extras:[],image:'x'};
 const store={id:restaurantId,isOpen:true,name:'Jijunas (prueba)',address:'Jijunas',district:'Pachacámac'};
 window.PE={load:async()=>{},saveCart:()=>{},money:c=>'S/ '+c.toFixed(2),data:{restaurants:[store],products:[p]},cart:[{id,qty:1,extraIds:[],key:PEBasket.key(id,[])}]};
 window.PEBackend={client:()=>({rpc:async()=>({data:{[restaurantId]:{pickup:true,delivery:true}}}),functions:{invoke:async(n,{body})=>({data:body.action==='config'?{state:'ready',publicKey:'key'}:body.action==='status'?{state:'confirmed',order:'123'}:{state:'check'}})}})};
 window.PEAddresses={user:async()=>({id:'tester'})};
 window.MercadoPago=class{yape(){return {create:async()=>({id:'fixture123'})}}};
 }""")
 for f in ['pe-orders','pe-checkout','customer-cart']:page.add_script_tag(content=read('assets/js/'+f+'.js'))
 print(page.locator('body').inner_text()[:420])
 page.locator('#confirm-order').click()
 page.locator('.yapeBox input').first.fill('900000001')
 page.locator('.yapeBox input').last.fill('123456')
 page.locator('.yapeBox button[type=submit]').click()
 page.wait_for_url('**/seguimiento-pedido.html?order=123')
 print('cart > Yape > tracking OK')
 b.close()