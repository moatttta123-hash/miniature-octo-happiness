-- Give every current and future account one small trial balance, idempotently.
begin;

create table if not exists public.welcome_point_grants (
  user_id uuid primary key references auth.users(id) on delete cascade,
  granted_at timestamptz not null default now()
);
alter table public.welcome_point_grants enable row level security;
revoke all on public.welcome_point_grants from public, anon, authenticated;
grant all on public.welcome_point_grants to service_role;

create or replace function public.grant_automiq_welcome_points()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_granted_user uuid;
begin
  insert into public.welcome_point_grants(user_id)
  values (new.id)
  on conflict (user_id) do nothing
  returning user_id into v_granted_user;

  if v_granted_user is not null then
    insert into public.credit_accounts(user_id, balance)
    values (new.id, 10)
    on conflict (user_id) do update
      set balance = public.credit_accounts.balance + 10,
          updated_at = now();

    insert into public.credit_transactions(user_id, amount, transaction_type, description)
    values (new.id, 10, 'adjustment', 'رصيد ترحيبي تجريبي لمرة واحدة');
  end if;
  return new;
end;
$$;

revoke all on function public.grant_automiq_welcome_points() from public, anon, authenticated;
drop trigger if exists automiq_welcome_points_after_signup on auth.users;
create trigger automiq_welcome_points_after_signup
after insert on auth.users
for each row execute function public.grant_automiq_welcome_points();

-- Existing accounts also receive the one-time trial balance.
do $$
declare
  v_user record;
begin
  for v_user in select id from auth.users loop
    insert into public.welcome_point_grants(user_id)
    values (v_user.id)
    on conflict (user_id) do nothing;
    if found then
      insert into public.credit_accounts(user_id, balance)
      values (v_user.id, 10)
      on conflict (user_id) do update
        set balance = public.credit_accounts.balance + 10,
            updated_at = now();
      insert into public.credit_transactions(user_id, amount, transaction_type, description)
      values (v_user.id, 10, 'adjustment', 'رصيد ترحيبي تجريبي لمرة واحدة');
    end if;
  end loop;
end;
$$;

commit;
