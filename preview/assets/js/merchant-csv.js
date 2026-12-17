(function(root){'use strict';
const norm=s=>String(s??'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').trim().toLowerCase();
function parse(text){
 text=String(text).replace(/^\uFEFF/,'');const first=text.split(/\r?\n/,1)[0],sep=first.includes(';')?';':',';const rows=[];let row=[],field='',quoted=false,closed=false;
 function endField(){row.push(field.trim());field='';closed=false;}
 function endRow(){endField();if(row.some(Boolean))rows.push(row);row=[];}
 for(let i=0;i<text.length;i++){const c=text[i];if(quoted){if(c==='"'&&text[i+1]==='"'){field+='"';i++;}else if(c==='"'){quoted=false;closed=true;}else field+=c;}else if(c==='"'&&!field&&!closed)quoted=true;else if(c===sep)endField();else if(c==='\n'||c==='\r'){if(c==='\r'&&text[i+1]==='\n')i++;endRow();}else if(closed&&c.trim())throw Error('CSV inválido: texto después de comillas.');else field+=c;}
 if(quoted)throw Error('CSV inválido: comillas sin cerrar.');endRow();return rows;
}
function validate(text,categories,existing,business){const [header,...rows]=parse(text);if(!header||header.map(norm).join(',')!=='nombre,descripcion,precio,categoria')throw Error('Usa la plantilla: nombre, descripcion, precio, categoria.');if(rows.length<1||rows.length>200)throw Error('Importa entre 1 y 200 platos por archivo.');const names=new Set(existing.map(x=>norm(x.name))),cats=new Map(categories.filter(x=>x.active).map(x=>[norm(x.name),x.id]));return rows.map((r,i)=>{const row=i+2;if(r.length!==4)throw Error('Fila '+row+': se esperan cuatro columnas.');const [name,description,p,category]=r,price=p.replace(',','.');if(!name||name.length>150||description.length>3000||!/^(?:0|[1-9]\d{0,6})(?:\.\d{1,2})?$/.test(price)||Number(price)<=0||Number(price)>1000000)throw Error('Fila '+row+': nombre o precio inválido.');if(names.has(norm(name)))throw Error('Fila '+row+': plato duplicado: '+name);names.add(norm(name));if(category&&!cats.has(norm(category)))throw Error('Fila '+row+': crea primero la categoría '+category+'.');return {business_id:business,name,description,price_cents:Math.round(Number(price)*100),category_id:category?cats.get(norm(category)):null,available:false,option_groups:[]};});}
const api={parse,validate,template:'nombre;descripcion;precio;categoria\r\nEjemplo de plato;Descripción del plato;20.00;\r\n'};
if(typeof module!=='undefined'&&module.exports)module.exports=api;else root.PEMerchantCSV=api;
})(typeof window==='undefined'?globalThis:window);
