import test from 'node:test'
import assert from 'node:assert/strict'
import ux from '../assets/js/delivery-ux.js'
test('Recojo en local',()=>{
 for(const flags of [{pickup_local:true},{address:{service:'pickup'}}]){
  for(const [status,index] of Object.entries({pending_restaurant:0,accepted:1,preparing:1,ready:2,delivered:-1})){
   const steps=ux.customerProgress({...flags,status})
   assert.deepEqual(steps.map(x=>x.label),['Recibido','En preparación','Listo','Recogido'])
   assert.equal(steps.findIndex(x=>x.current),index)
   assert.equal(steps.filter(x=>x.done).length,index<0?4:index)
  }
 }
})
test('Delivery conserva su ruta',()=>{
 const steps=ux.customerProgress({pickup_local:false,status:'on_the_way'})
 assert.equal(steps.length,5)
 assert.equal(steps.find(x=>x.current).label,'En camino')
})
