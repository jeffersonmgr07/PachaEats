// Canonical application identities for isolated QA builds.
export const roles=Object.freeze({
  customer:Object.freeze({appId:'com.pachaeats.cliente.qa',appName:'Pacha Eats QA',entry:'/index.html',manifest:'manifest-customer.webmanifest'}),
  merchant:Object.freeze({appId:'com.pachaeats.restaurante.qa',appName:'Pacha Eats Restaurantes QA',entry:'/restaurantes/portal.html',manifest:'manifest-merchant.webmanifest'}),
  rider:Object.freeze({appId:'com.pachaeats.repartidor.qa',appName:'Pacha Eats Repartidores QA',entry:'/repartidores/login.html',manifest:'manifest-rider.webmanifest'}),
  admin:Object.freeze({appId:'com.pachaeats.admin.qa',appName:'Pacha Eats Admin QA',entry:'/admin/login.html',manifest:'manifest-admin.webmanifest'})
});
export function getRole(name='customer'){if(!Object.hasOwn(roles,name))throw Error('Unknown mobile role: '+name);return roles[name];}
export function roleConfig(base,name){const role=getRole(name);return {...base,appId:role.appId,appName:role.appName,plugins:{...base.plugins,PushNotifications:{...base.plugins?.PushNotifications,presentationOptions:['sound','alert','banner','list']}},server:{...base.server,appStartPath:role.entry,cleartext:false}};}
export function includePage(page,name){getRole(name);const modules={clientes:'customer',restaurantes:'merchant',repartidores:'rider',admin:'admin'};const folder=page.split('/')[0];if(page.includes('/')&&Object.hasOwn(modules,folder))return modules[folder]===name;const m=page.match(/^manifest-(customer|merchant|rider|admin)\.webmanifest$/);if(m)return m[1]===name;const installs={'instalar.html':'customer','instalar-merchant.html':'merchant','instalar-rider.html':'rider','instalar-admin.html':'admin'};if(Object.hasOwn(installs,page))return installs[page]===name;if(['index.html','legal.html','libro-reclamaciones.html','offline.html','sw.js'].includes(page))return true;return name==='customer';}
