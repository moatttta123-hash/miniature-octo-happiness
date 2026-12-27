-- AUTOMIQ self-service SaaS foundation
create extension if not exists pgcrypto;

create table if not exists public.service_catalog (
  id text primary key,
  name_ar text not null,
  name_en text not null,
  description_ar text not null default '',
  credits_cost integer not null check (credits_cost > 0),
  is_active boolean not null default true,
  execution_mode text not null default 'text' check (execution_mode in ('text','image','workflow','website','analysis')),
  created_at timestamptz not null default now()
);

create table if not exists public.subscription_plans (
  id text primary key,
  name_ar text not null,
  monthly_price_sar numeric(10,2) not null check (monthly_price_sar >= 0),
  monthly_credits integer not null check (monthly_credits >= 0),
  features jsonb not null default '[]'::jsonb,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.customer_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text,
  company_name text,
  preferred_language text not null default 'ar' check (preferred_language in ('ar','en')),
  created_at timestamptz not null default now()
);

create table if not exists public.customer_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  plan_id text not null references public.subscription_plans(id),
  status text not null default 'pending' check (status in ('pending','active','past_due','cancelled','expired')),
  billing_provider text,
  provider_subscription_id text unique,
  current_period_start timestamptz,
  current_period_end timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists customer_subscriptions_user_idx on public.customer_subscriptions(user_id,status);

create table if not exists public.credit_accounts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  balance integer not null default 0 check (balance >= 0),
  updated_at timestamptz not null default now()
);

create table if not exists public.credit_ledger (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  amount integer not null check (amount <> 0),
  balance_after integer not null check (balance_after >= 0),
  entry_type text not null check (entry_type in ('subscription_grant','purchase','job_debit','job_refund','admin_adjustment')),
  reference_id text,
  idempotency_key text unique,
  description text not null default '',
  created_at timestamptz not null default now()
);
create index if not exists credit_ledger_user_created_idx on public.credit_ledger(user_id,created_at desc);

create table if not exists public.service_jobs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  service_id text not null references public.service_catalog(id),
  status text not null default 'queued' check (status in ('queued','processing','completed','failed','cancelled')),
  input jsonb not null default '{}'::jsonb,
  result jsonb,
  error_code text,
  credits_charged integer not null check (credits_charged > 0),
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz
);
create index if not exists service_jobs_user_created_idx on public.service_jobs(user_id,created_at desc);
create index if not exists service_jobs_queue_idx on public.service_jobs(status,created_at) where status='queued';

insert into public.service_catalog(id,name_ar,name_en,description_ar,credits_cost,execution_mode) values
('social_post','تصميم منشور','Social post design','إنشاء فكرة ونص وتوجيه تصميم لمنشور اجتماعي',10,'text'),
('logo_brief','تصور شعار وهوية','Logo concept','إعداد موجز وتصور إبداعي أولي للشعار والهوية',35,'text'),
('article','كتابة مقال','Article writing','كتابة مقال منظم وفق الموضوع والجمهور',15,'text'),
('product_copy','وصف منتج','Product description','كتابة وصف تسويقي لمنتج',5,'text'),
('landing_page','محتوى صفحة هبوط','Landing page copy','إعداد هيكل ونصوص صفحة هبوط',30,'text'),
('business_report','تحليل وتقرير','Business report','تحليل معلومات يزودنا بها العميل وإعداد تقرير',25,'text')
on conflict(id) do nothing;

insert into public.subscription_plans(id,name_ar,monthly_price_sar,monthly_credits,features) values
('starter','البداية',99,100,'["خدمات المحتوى الأساسية","سجل الطلبات","تنفيذ المهام تلقائياً"]'::jsonb),
('professional','الأعمال',299,400,'["رصيد شهري أكبر","جميع خدمات المحتوى","أولوية في قائمة التنفيذ"]'::jsonb),
('business','الشركات',799,1200,'["رصيد للشركات","مساحة عمل للفريق لاحقاً","تقارير استخدام"]'::jsonb)
on conflict(id) do nothing;

alter table public.service_catalog enable row level security;
alter table public.subscription_plans enable row level security;
alter table public.customer_profiles enable row level security;
alter table public.customer_subscriptions enable row level security;
alter table public.credit_accounts enable row level security;
alter table public.credit_ledger enable row level security;
alter table public.service_jobs enable row level security;

drop policy if exists "Public can view active services" on public.service_catalog;
create policy "Public can view active services" on public.service_catalog for select using (is_active);
drop policy if exists "Public can view active plans" on public.subscription_plans;
create policy "Public can view active plans" on public.subscription_plans for select using (is_active);
drop policy if exists "Users manage own profile" on public.customer_profiles;
create policy "Users manage own profile" on public.customer_profiles for all to authenticated using (auth.uid()=user_id) with check (auth.uid()=user_id);
drop policy if exists "Users view own subscriptions" on public.customer_subscriptions;
create policy "Users view own subscriptions" on public.customer_subscriptions for select to authenticated using (auth.uid()=user_id);
drop policy if exists "Users view own credits" on public.credit_accounts;
create policy "Users view own credits" on public.credit_accounts for select to authenticated using (auth.uid()=user_id);
drop policy if exists "Users view own ledger" on public.credit_ledger;
create policy "Users view own ledger" on public.credit_ledger for select to authenticated using (auth.uid()=user_id);
drop policy if exists "Users view own jobs" on public.service_jobs;
create policy "Users view own jobs" on public.service_jobs for select to authenticated using (auth.uid()=user_id);

create or replace function public.submit_service_job(p_service_id text,p_input jsonb,p_idempotency_key text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare v_user uuid:=auth.uid(); v_service public.service_catalog%rowtype; v_balance integer; v_job uuid;
begin
 if v_user is null then raise exception 'unauthorized'; end if;
 if p_idempotency_key is null or length(p_idempotency_key)<12 then raise exception 'invalid_idempotency_key'; end if;
 if exists(select 1 from public.credit_ledger where idempotency_key=p_idempotency_key and user_id=v_user) then
   select (reference_id)::uuid into v_job from public.credit_ledger where idempotency_key=p_idempotency_key and user_id=v_user;
   return jsonb_build_object('job_id',v_job,'duplicate',true);
 end if;
 select * into v_service from public.service_catalog where id=p_service_id and is_active=true;
 if not found then raise exception 'service_unavailable'; end if;
 insert into public.credit_accounts(user_id,balance) values(v_user,0) on conflict(user_id) do nothing;
 select balance into v_balance from public.credit_accounts where user_id=v_user for update;
 if v_balance < v_service.credits_cost then raise exception 'insufficient_credits'; end if;
 update public.credit_accounts set balance=balance-v_service.credits_cost,updated_at=now() where user_id=v_user returning balance into v_balance;
 insert into public.service_jobs(user_id,service_id,input,credits_charged) values(v_user,p_service_id,coalesce(p_input,'{}'::jsonb),v_service.credits_cost) returning id into v_job;
 insert into public.credit_ledger(user_id,amount,balance_after,entry_type,reference_id,idempotency_key,description)
 values(v_user,-v_service.credits_cost,v_balance,'job_debit',v_job::text,p_idempotency_key,'خصم مقابل طلب خدمة '||p_service_id);
 return jsonb_build_object('job_id',v_job,'status','queued','credits_charged',v_service.credits_cost,'balance',v_balance);
end; $$;
revoke all on function public.submit_service_job(text,jsonb,text) from public;
grant execute on function public.submit_service_job(text,jsonb,text) to authenticated;
grant execute on function public.submit_service_job(text,jsonb,text) to service_role;

create or replace function public.refund_failed_service_job(p_job_id uuid,p_reason text default 'execution_failed')
returns void language plpgsql security definer set search_path=public as $$
declare v_job public.service_jobs%rowtype; v_balance integer;
begin
 select * into v_job from public.service_jobs where id=p_job_id for update;
 if not found or v_job.status<>'failed' then raise exception 'job_not_failed'; end if;
 if exists(select 1 from public.credit_ledger where entry_type='job_refund' and reference_id=p_job_id::text) then return; end if;
 insert into public.credit_accounts(user_id,balance) values(v_job.user_id,0) on conflict(user_id) do nothing;
 update public.credit_accounts set balance=balance+v_job.credits_charged,updated_at=now() where user_id=v_job.user_id returning balance into v_balance;
 insert into public.credit_ledger(user_id,amount,balance_after,entry_type,reference_id,description)
 values(v_job.user_id,v_job.credits_charged,v_balance,'job_refund',p_job_id::text,p_reason);
end; $$;
revoke all on function public.refund_failed_service_job(uuid,text) from public;
grant execute on function public.refund_failed_service_job(uuid,text) to service_role;
