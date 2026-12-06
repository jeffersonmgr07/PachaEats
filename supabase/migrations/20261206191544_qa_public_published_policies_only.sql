create or replace function public.pe_public_policies_qa() returns jsonb language sql stable security definer set search_path='' as $$select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'body',body,'audience',audience,'version',version,'published_at',published_at) order by audience),'[]') from private.pe_policies_qa where status='published'$$;
revoke all on function private.pe_public_policies_qa() from anon;
revoke all on function public.pe_public_policies_qa() from public,anon,authenticated;
grant execute on function public.pe_public_policies_qa() to anon,authenticated;