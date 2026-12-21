import {portal} from '../scripts/portal-produccion.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
const records=['customer','merchant','rider','admin'].map((role,i)=>({role,version:'1.1',versionCode:10,channel:'production',verified:true,draft:false,prerelease:false,publishedAt:'2025-12-21T03:00:00Z',sha256:String(i).repeat(64),url:'https://github.com/jeffersonmgr07/PachaEats/releases/download/v1.1/'+role+'.apk'}));
const credit='A & B';
test('cuatro roles, hora de Lima y doce acciones',()=>{
 const html=portal({credit,records});
 assert.equal(html.match(/<article>/g).length,4);
 assert.equal(html.match(/<a /g).length,13);
 assert.match(html,/20\/12\/2025/);assert.match(html,/Desarrollado por Pacha Eats SAC/);
 assert.match(html,/mailto:contact@pachaeats.com/);
 assert.equal(portal({records}),html);
});
test('conserva la estable anterior ante piloto, borrador o versión menor',()=>{
 for(const change of [{draft:true},{prerelease:true},{verified:false},{url:records[0].url.replace('v1.1','qa-piloto')},{versionCode:9}]){
 const html=portal({credit,previous:records,records:[{...records[0],versionCode:11,version:'1.2',...change}]});
 assert(!html.includes('Versión 1.2'));
 }
});
test('impide portal parcial, duplicado',()=>{
 assert.throws(()=>portal({credit,records:records.slice(1)}));

 assert.throws(()=>portal({credit,records:[{...records[0],url:records[1].url},...records.slice(1)]}));
});
