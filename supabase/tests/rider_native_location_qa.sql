begin;
do $$
declare u uuid; sid uuid; cap text; old text; r private.pe_riders_qa%rowtype;
begin
 select a.user_id,s.id into u,sid from private.pe_riders_qa a join auth.sessions s on s.user_id=a.user_id where a.status='approved' and a.vehicle<>'quad' and (a.vehicle not in ('motorcycle','car') or a.vehicle_plate is not null) and (s.not_after is null or s.not_after>now()) limit 1;
 if u is null then raise exception 'Missing rider fixture';end if;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated','session_id',sid)::text,true);perform set_config('request.jwt.claim.sub',u::text,true);
 if public.pe_rider_native_report_qa(repeat('0',64),true,0,0) then raise exception 'Random capability accepted';end if;
 cap:=public.pe_rider_native_begin_qa();
 if not public.pe_rider_native_report_qa(cap,true,-12.1,-76.9) then raise exception 'Valid capability refused';end if;
 select * into r from private.pe_riders_qa where user_id=u;
 if not r.online or r.latitude<>-12.1 then raise exception 'Presence not updated';end if;
 old:=cap;cap:=public.pe_rider_native_begin_qa();
 if public.pe_rider_native_report_qa(old,true,-12.1,-76.9) then raise exception 'Previous capability still active';end if;
 if not public.pe_rider_native_report_qa(cap,true,-12.1,-76.9) then raise exception 'New capability refused';end if;
 perform private.pe_rider_presence_qa(false);
 if public.pe_rider_native_report_qa(cap,true,-12.1,-76.9) then raise exception 'Disconnected capability accepted';end if;
 cap:=public.pe_rider_native_begin_qa();
 update private.pe_rider_location_sessions_qa set expires_at=now()-interval '1 second' where user_id=u;
 if public.pe_rider_native_report_qa(cap,true,-12.1,-76.9) then raise exception 'Expired capability accepted';end if;
 if exists(select 1 from private.pe_riders_qa where user_id=u and online) then raise exception 'Expired rider online';end if;
end;$$;
rollback;