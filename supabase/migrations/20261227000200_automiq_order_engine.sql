-- AUTOMIQ order engine for the existing customer_profiles/service_orders schema.
-- Safe to apply after the initial table setup; no customer credits are granted here.
begin;

create table if not exists public.credit_accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  balance integer not null default 0 check (balance >= 0),
  updated_at timestamptz not null default now()
);

alter table public.service_orders
  add column if not exists idempotency_key text;

create unique index if not exists service_orders_user_idempotency_uidx
  on public.service_orders(user_id, idempotency_key)
  where idempotency_key is not null;

create index if not exists credit_transactions_user_created_idx
  on public.credit_transactions(user_id, created_at desc);

alter table public.credit_accounts enable row level security;

drop policy if exists "Customers view own credit account" on public.credit_accounts;
create policy "Customers view own credit account"
  on public.credit_accounts for select to authenticated
  using (user_id = auth.uid());

drop policy if exists "Admins manage credit accounts" on public.credit_accounts;
create policy "Admins manage credit accounts"
  on public.credit_accounts for all to authenticated
  using (exists (
    select 1 from public.admin_users a where a.user_id = auth.uid()
  ))
  with check (exists (
    select 1 from public.admin_users a where a.user_id = auth.uid()
  ));

grant select on public.credit_accounts to authenticated;
grant all on public.credit_accounts to service_role;

create or replace function public.submit_service_order(
  p_service_id uuid,
  p_input jsonb,
  p_idempotency_key text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid := auth.uid();
  v_service public.service_catalog%rowtype;
  v_balance integer;
  v_order public.service_orders%rowtype;
begin
  if v_user is null then
    raise exception 'unauthorized';
  end if;
  if p_idempotency_key is null
     or length(btrim(p_idempotency_key)) < 12
     or length(p_idempotency_key) > 128 then
    raise exception 'invalid_idempotency_key';
  end if;

  select * into v_service
  from public.service_catalog
  where id = p_service_id and is_active = true;
  if not found then
    raise exception 'service_unavailable';
  end if;
  if v_service.base_points < 1 then
    raise exception 'invalid_service_cost';
  end if;

  insert into public.credit_accounts(user_id, balance)
  values (v_user, 0)
  on conflict (user_id) do nothing;

  -- Serialize each customer's submissions so retries cannot charge twice.
  select balance into v_balance
  from public.credit_accounts
  where user_id = v_user
  for update;

  select * into v_order
  from public.service_orders
  where user_id = v_user and idempotency_key = p_idempotency_key
  limit 1;
  if found then
    return jsonb_build_object(
      'order_id', v_order.id,
      'status', v_order.status,
      'duplicate', true,
      'points_cost', v_order.points_cost
    );
  end if;

  if v_balance < v_service.base_points then
    raise exception 'insufficient_points';
  end if;

  update public.credit_accounts
  set balance = balance - v_service.base_points, updated_at = now()
  where user_id = v_user
  returning balance into v_balance;

  insert into public.service_orders(
    user_id, service_id, status, points_cost, input_data, idempotency_key
  )
  values (
    v_user, v_service.id, 'queued', v_service.base_points,
    coalesce(p_input, '{}'::jsonb), p_idempotency_key
  )
  returning * into v_order;

  insert into public.credit_transactions(
    user_id, amount, transaction_type, description, reference_id
  )
  values (
    v_user, -v_service.base_points, 'usage',
    'خصم نقاط مقابل طلب خدمة ' || v_service.service_key, v_order.id
  );

  insert into public.automation_jobs(order_id, job_type, status)
  values (v_order.id, v_service.service_key, 'queued');

  insert into public.service_order_events(order_id, event_type, event_data)
  values (v_order.id, 'queued', jsonb_build_object(
    'points_cost', v_service.base_points,
    'balance_after', v_balance
  ));

  return jsonb_build_object(
    'order_id', v_order.id,
    'status', v_order.status,
    'duplicate', false,
    'points_cost', v_service.base_points,
    'balance', v_balance
  );
end;
$$;

revoke all on function public.submit_service_order(uuid, jsonb, text) from public;
grant execute on function public.submit_service_order(uuid, jsonb, text) to authenticated;
grant execute on function public.submit_service_order(uuid, jsonb, text) to service_role;

create or replace function public.refund_failed_service_order(
  p_order_id uuid,
  p_reason text default 'execution_failed'
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.service_orders%rowtype;
  v_balance integer;
begin
  select * into v_order
  from public.service_orders
  where id = p_order_id
  for update;

  if not found or v_order.status <> 'failed' then
    raise exception 'order_not_failed';
  end if;

  if exists (
    select 1 from public.credit_transactions
    where transaction_type = 'refund' and reference_id = p_order_id
  ) then
    return;
  end if;

  insert into public.credit_accounts(user_id, balance)
  values (v_order.user_id, 0)
  on conflict (user_id) do nothing;

  update public.credit_accounts
  set balance = balance + v_order.points_cost, updated_at = now()
  where user_id = v_order.user_id
  returning balance into v_balance;

  insert into public.credit_transactions(
    user_id, amount, transaction_type, description, reference_id
  )
  values (
    v_order.user_id, v_order.points_cost, 'refund',
    left(coalesce(p_reason, 'execution_failed'), 200), p_order_id
  );

  insert into public.service_order_events(order_id, event_type, event_data)
  values (p_order_id, 'refunded', jsonb_build_object(
    'points_refunded', v_order.points_cost,
    'balance_after', v_balance
  ));
end;
$$;

revoke all on function public.refund_failed_service_order(uuid, text) from public;
grant execute on function public.refund_failed_service_order(uuid, text) to service_role;

-- Admin-only credit adjustment for setup and support; billing webhooks will use
-- a separate verified integration when payment is implemented.
create or replace function public.admin_adjust_customer_points(
  p_user_id uuid,
  p_amount integer,
  p_description text default 'admin adjustment'
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_balance integer;
begin
  if auth.uid() is null or not exists (
    select 1 from public.admin_users a where a.user_id = auth.uid()
  ) then
    raise exception 'admin_required';
  end if;
  if p_user_id is null or p_amount = 0 then
    raise exception 'invalid_adjustment';
  end if;

  insert into public.credit_accounts(user_id, balance)
  values (p_user_id, 0)
  on conflict (user_id) do nothing;

  select balance into v_balance
  from public.credit_accounts
  where user_id = p_user_id
  for update;

  if v_balance + p_amount < 0 then
    raise exception 'adjustment_exceeds_balance';
  end if;

  update public.credit_accounts
  set balance = balance + p_amount, updated_at = now()
  where user_id = p_user_id
  returning balance into v_balance;

  insert into public.credit_transactions(
    user_id, amount, transaction_type, description
  )
  values (
    p_user_id, p_amount, 'adjustment',
    left(coalesce(p_description, 'admin adjustment'), 200)
  );

  return v_balance;
end;
$$;

revoke all on function public.admin_adjust_customer_points(uuid, integer, text) from public;
grant execute on function public.admin_adjust_customer_points(uuid, integer, text) to authenticated;

commit;
