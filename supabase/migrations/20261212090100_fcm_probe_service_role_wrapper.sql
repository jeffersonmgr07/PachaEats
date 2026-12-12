alter function public.pe_fcm_probe_authorize_qa(text) security definer;
revoke all on function public.pe_fcm_probe_authorize_qa(text) from public,anon,authenticated;
grant execute on function public.pe_fcm_probe_authorize_qa(text) to service_role;