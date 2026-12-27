-- Authenticated customers may read their own orders under the existing RLS policy.
begin;
grant select on public.service_orders to authenticated;
commit;
