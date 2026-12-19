from playwright.sync_api import sync_playwright
with sync_playwright() as w:
 b=w.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--disable-dev-shm-usage'])
 page=b.new_page(viewport={'width':360,'height':760})
 page.set_default_timeout(2600)
 page.on('pageerror',lambda e:print('error',str(e)[:100]))
 page.route("https://**/*",lambda r:r.abort())
 page.add_init_script("""window.supabase={createClient:()=>({auth:{getSession:async()=>({data:{}}),getUser:async()=>({data:{user:{id:'fake'}}}),signUp:async()=>({data:{session:null}})},rpc:async n=>({data:n==='pe_favorites_qa'?[]:{saved:[],suggested:[]}})})};""")
 def go(path):
  page.goto('http://127.0.0.1:8321/'+path)
  page.wait_for_timeout(250)
 for path in ['checkout.html','libro-reclamaciones.html']:
  go(path);page.click('.pe-module-nav summary');assert page.locator('.pe-module-nav nav').is_visible();print(path,'menu',page.locator('.pe-module-nav summary').bounding_box())
 go('clientes/favoritos.html');print(page.locator('main').inner_text()[:230])
 go('repartidores/login.html')
 page.click('#sign-up')
 page.fill('#register-form input[type=email]','demo@example.invalid')
 page.fill('#register-form input[type=password]','Ejemplo45!abc')
 page.click('#register-submit');page.wait_for_selector('dialog.pe-sheet')
 print(page.locator('dialog.pe-sheet').inner_text())
 page.click('.pe-sheet .pe-primary')
 page.evaluate("""document.body.innerHTML='<label>País<select name="country">'+Array.from({length:35},(_,i)=>'<option>Perú +'+i+'</option>').join('')+'</select></label><input type="date"><input type="time"><input type="checkbox">'""")
 page.click('.pe-pacha-select button');page.fill('.pe-pacha-search','+23');page.click('.pe-pacha-option:visible')
 assert page.locator('select').input_value()=='Perú +23'
 page.locator('.pe-picker-trigger').first.click();page.click('.pe-calendar button:not([disabled])')
 assert page.locator('input[type=date]').input_value()
 page.locator('.pe-picker-trigger').last.click();page.click('button:text("Aceptar")')
 assert page.locator('input[type=time]').input_value()=='09:00'
 print('controls OK')
