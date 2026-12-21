import {receive} from './events.mjs';
Deno.serve(req=>receive(req,(key:string)=>Deno.env.get(key)));
