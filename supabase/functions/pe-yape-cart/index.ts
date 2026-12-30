import {handle} from './orders.mjs';
Deno.serve(req=>handle(req,(key:string)=>Deno.env.get(key)));

