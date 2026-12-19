import { createClient } from "npm:@supabase/supabase-js@2.95.0";
const headers = {"Access-Control-Allow-Origin":"*", "Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info", "Access-Control-Allow-Methods":"POST, OPTIONS"};
const reply=(status:number,sent=false)=>Response.json({sent},{status,headers});
const messages:Record<string,[string,string]>={
  customer:["¡Bienvenido a Pacha Eats!","Completa tu WhatsApp y elige tu dirección para descubrir los sabores de tu zona."],
  merchant:["¡Bienvenido a Pacha Eats Comercios!","Registra tu local y completa la información de tu negocio en la app para que podamos revisar tu solicitud."],
  rider:["¡Bienvenido al equipo de repartidores!","Completa tus datos y adjunta los documentos de tu vehículo en la app. Podrás recibir pedidos cuando aprobemos tu solicitud."]
};
Deno.serve(async req=>{
  if(req.method==='OPTIONS')return new Response(null,{headers});
  if(req.method!=='POST')return reply(405);
  const jwt=req.headers.get('authorization')?.match(/^Bearer (\S+)$/i)?.[1];
  if(!jwt)return reply(401);
  try {
    const auth=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_ANON_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
    const {data:{user},error}=await auth.auth.getUser(jwt);
    if(error||!user)return reply(401);
    const age=Date.now()-Date.parse(user.created_at);
    if(!user.email_confirmed_at||!user.email||user.app_metadata.provider!=='google'||!(age>=0&&age<43200000))return reply(403);
    const {audience}=await req.json();
    if(typeof audience!=='string'||!Object.hasOwn(messages,audience))return reply(400);
    const key=Deno.env.get('PE_WELCOME_RESEND_KEY'),from=Deno.env.get('PE_WELCOME_FROM');
    if(!key||!from||!/^[-a-z0-9._+]+@(?:[a-z0-9-]+\.)*pachaeats\.com$/i.test(from))return reply(503);
    const [subject,body]=messages[audience];
    const html='<div style="background:#f6f6f8;padding:24px 12px;font:16px/1.6 Arial,sans-serif;color:#25252b"><div style="max-width:510px;margin:auto;background:white;border-radius:20px;overflow:hidden"><div style="background:#e21f0c;color:white;font-size:25px;font-weight:bold;padding:20px 26px">Pacha Eats</div><div style="padding:26px"><h1 style="font-size:24px;line-height:1.2">'+subject+'</h1><p>Tu cuenta ya está vinculada con Google.</p><p>'+body+'</p><p style="border-top:1px solid #eee;padding-top:16px;font-size:14px;color:#666">Gracias por sumarte a Pacha Eats · Pachacámac</p></div></div></div>';
    const r=await fetch('https://api.resend.com/emails',{method:'POST',headers:{Authorization:'Bearer '+key,'Content-Type':'application/json','Idempotency-Key':'welcome/'+user.id},body:JSON.stringify({from:'Pacha Eats <'+from+'>',to:[user.email],subject,html,text:subject+' '+body}),signal:AbortSignal.timeout(8000)});
    return r.ok?reply(200,true):reply(502);
  } catch {return reply(500);}
});
