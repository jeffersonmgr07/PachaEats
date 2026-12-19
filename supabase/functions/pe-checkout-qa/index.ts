import {handle} from './checkout.mjs';
Deno.serve((req:Request)=>handle(req,(key:string)=>Deno.env.get(key)));
