import {handle} from './payments.mjs';
Deno.serve((request: Request)=>handle(request,(name: string)=>Deno.env.get(name)));
