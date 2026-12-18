-- Role-scoped Academy. No videos are published until an administrator adds a valid YouTube ID.
create table private.pe_academy_lessons_qa (
 id text primary key check(id ~ '^[a-z0-9-]{3,64}$'),
 audience text not null check(audience in ('merchant','rider')),
 title text not null check(length(title) between 3 and 120),
 description text not null check(length(description) <= 500),
 sort_order integer not null check(sort_order>=0),
 youtube_id text check(youtube_id ~ '^[A-Za-z0-9_-]{11}$'),
 published boolean not null default false,
 updated_at timestamptz not null default now(),
 check(not published or youtube_id is not null)
);
create table private.pe_academy_progress_qa (
 user_id uuid not null references public.pe_profiles(id) on delete cascade,
 lesson_id text not null references private.pe_academy_lessons_qa(id) on delete cascade,
 completed_at timestamptz not null default now(),
 primary key(user_id,lesson_id)
);
alter table private.pe_academy_lessons_qa enable row level security;
alter table private.pe_academy_progress_qa enable row level security;
revoke all on private.pe_academy_lessons_qa,private.pe_academy_progress_qa from public,anon,authenticated;
insert into private.pe_academy_lessons_qa(id,audience,title,description,sort_order) values
 ('merchant-start','merchant','Primeros pasos','Configura el establecimiento y sus horarios.',10),
 ('merchant-catalog','merchant','Tu catálogo','Organiza productos, variantes, complementos e imágenes.',20),
 ('merchant-orders','merchant','Gestión de pedidos','Aceptación, preparación y entrega.',30),
 ('merchant-finance','merchant','Ingresos y liquidaciones','Consulta ventas, comisiones y liquidaciones.',40),
 ('merchant-support','merchant','Soporte y calidad','Atención al cliente y resolución de incidencias.',50),
 ('rider-start','rider','Primeros pasos','Conoce tu solicitud y la configuración de la aplicación.',10),
 ('rider-safety','rider','Seguridad en el reparto','Buenas prácticas de seguridad y entrega.',20),
 ('rider-orders','rider','Realizar una entrega','Aceptación, recojo, navegación y confirmación de entrega.',30),
 ('rider-income','rider','Ingresos y liquidaciones','Consulta servicios, ingresos y pagos.',40),
 ('rider-support','rider','Soporte y asistencia','Solicita ayuda y reporta incidencias.',50);
create function private.pe_academy_qa(p_audience text,p_mode text default 'list',p_lesson text default null,p_youtube text default null,p_publish boolean default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); role_name text; is_admin boolean:=false; sid uuid:=nullif(auth.jwt()->>'session_id','')::uuid;
begin
 if u is null or p_audience is null or p_audience not in ('merchant','rider') then raise exception 'Acceso requerido' using errcode='42501';end if;
 if sid is null or not exists(select 1 from auth.sessions where id=sid and user_id=u and (not_after is null or not_after>now())) then raise exception 'Sesión requerida' using errcode='42501';end if;
 select role into role_name from private.pe_user_roles where user_id=u;
 is_admin:=coalesce(role_name='superadmin' and auth.jwt()->>'aal'='aal2',false);
 if not is_admin and not coalesce(role_name=p_audience or (role_name='customer' and p_audience='rider' and exists(select 1 from private.pe_riders_qa where user_id=u)),false) then
  raise exception 'Contenido reservado al módulo correspondiente' using errcode='42501';
 end if;
 if p_mode='save' then
  if not is_admin then raise exception 'Acceso administrativo con MFA requerido' using errcode='42501';end if;
  if p_publish is null or (p_youtube is not null and p_youtube !~ '^[A-Za-z0-9_-]{11}$') or (p_publish and p_youtube is null) then raise exception 'Video inválido';end if;
  update private.pe_academy_lessons_qa set youtube_id=p_youtube,published=p_publish,updated_at=now() where id=p_lesson and audience=p_audience;
  if not found then raise exception 'Lección no encontrada';end if;
  insert into private.pe_admin_audit_qa(actor_id,action,reason,details) values(u,'academy_edit','Actualización de material de capacitación',jsonb_build_object('lesson',p_lesson,'audience',p_audience,'published',p_publish));
 elsif p_mode='complete' then
  if is_admin then raise exception 'La administración no registra progreso de alumnos';end if;
  if not exists(select 1 from private.pe_academy_lessons_qa where id=p_lesson and audience=p_audience and published) then raise exception 'La lección no está disponible';end if;
  insert into private.pe_academy_progress_qa(user_id,lesson_id) values(u,p_lesson) on conflict do nothing;
 elsif p_mode is distinct from 'list' then raise exception 'Acción inválida';end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'title',l.title,'description',l.description,'published',l.published,'youtube_id',case when l.published or is_admin then l.youtube_id end,'completed',p.completed_at is not null) order by l.sort_order,l.id),'[]'::jsonb)
 from private.pe_academy_lessons_qa l left join private.pe_academy_progress_qa p on p.lesson_id=l.id and p.user_id=u where l.audience=p_audience);
end $$;
revoke all on function private.pe_academy_qa(text,text,text,text,boolean) from public,anon,authenticated;
grant execute on function private.pe_academy_qa(text,text,text,text,boolean) to authenticated;
create function public.pe_academy_qa(p_audience text,p_mode text default 'list',p_lesson text default null,p_youtube text default null,p_publish boolean default null)
returns jsonb language sql security invoker set search_path='' as $$ select private.pe_academy_qa(p_audience,p_mode,p_lesson,p_youtube,p_publish) $$;
revoke all on function public.pe_academy_qa(text,text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.pe_academy_qa(text,text,text,text,boolean) to authenticated;
