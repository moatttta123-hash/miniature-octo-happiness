-- Allow clients to read active catalog items through PostgREST.
begin;
grant select on public.service_catalog to anon, authenticated;
drop policy if exists "Public can view active services" on public.service_catalog;
create policy "Public can view active services"
  on public.service_catalog for select to anon, authenticated
  using (is_active = true);
commit;
