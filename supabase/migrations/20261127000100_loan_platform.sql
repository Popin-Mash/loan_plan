-- Loan Plan core schema. Business dates are evaluated in Asia/Phnom_Penh.
create extension if not exists pgcrypto with schema extensions;
create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

create type public.staff_role as enum ('officer', 'manager');
create type public.loan_currency as enum ('USD', 'KHR');
create type public.repayment_frequency as enum ('daily', 'weekly', 'monthly');
create type public.application_status as enum ('draft', 'submitted', 'under_review', 'approved', 'rejected');

create sequence public.application_reference_seq;
create sequence public.loan_reference_seq;

create table public.staff_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (length(trim(full_name)) >= 2),
  role public.staff_role not null,
  branch_id text not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.customers (
  id uuid primary key default gen_random_uuid(),
  full_name text not null check (length(trim(full_name)) >= 2),
  gender text not null check (gender in ('female', 'male', 'other')),
  date_of_birth date not null check (date_of_birth <= current_date),
  place_of_birth text not null,
  current_address text not null,
  phone text not null,
  face_photo_path text,
  latitude numeric(9,6) not null check (latitude between -90 and 90),
  longitude numeric(9,6) not null check (longitude between -180 and 180),
  officer_id uuid not null references public.staff_profiles(id),
  branch_id text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.loan_products (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  repayment_frequency public.repayment_frequency not null,
  default_term integer not null check (default_term between 1 and 365),
  min_term integer not null check (min_term > 0),
  max_term integer not null check (max_term >= min_term),
  periodic_rate_percent numeric(9,6) not null check (periodic_rate_percent >= 0),
  interest_method text not null default 'flat_original_principal' check (interest_method = 'flat_original_principal'),
  first_due_rule text not null default 'one_period_after_disbursement' check (first_due_rule = 'one_period_after_disbursement'),
  weekend_policy text not null default 'following_monday' check (weekend_policy = 'following_monday'),
  month_end_rule text not null default 'preserve_month_end' check (month_end_rule = 'preserve_month_end'),
  allocation_order text not null default 'oldest_interest_then_principal' check (allocation_order = 'oldest_interest_then_principal'),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  check (default_term between min_term and max_term)
);

create table public.loan_applications (
  id uuid primary key default gen_random_uuid(),
  reference text not null unique default ('APP-' || to_char(clock_timestamp() at time zone 'Asia/Phnom_Penh', 'YYYY') || '-' || lpad(nextval('public.application_reference_seq')::text, 6, '0')),
  customer_id uuid not null references public.customers(id),
  product_id uuid not null references public.loan_products(id),
  requested_principal numeric(18,2) not null check (requested_principal > 0),
  currency public.loan_currency not null,
  term integer not null check (term > 0),
  status public.application_status not null default 'draft',
  officer_id uuid not null references public.staff_profiles(id),
  branch_id text not null,
  submitted_at timestamptz,
  reviewed_by uuid references public.staff_profiles(id),
  reviewed_at timestamptz,
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((status <> 'submitted') or submitted_at is not null),
  check ((status <> 'rejected') or rejection_reason is not null),
  check ((reviewed_at is null and reviewed_by is null) or (reviewed_at is not null and reviewed_by is not null))
);

create table public.loans (
  id uuid primary key default gen_random_uuid(),
  reference text not null unique default ('LN-' || to_char(clock_timestamp() at time zone 'Asia/Phnom_Penh', 'YYYY') || '-' || lpad(nextval('public.loan_reference_seq')::text, 6, '0')),
  application_id uuid not null unique references public.loan_applications(id),
  customer_id uuid not null references public.customers(id),
  officer_id uuid not null references public.staff_profiles(id),
  branch_id text not null,
  product_id uuid not null references public.loan_products(id),
  product_name text not null,
  repayment_frequency public.repayment_frequency not null,
  currency public.loan_currency not null,
  principal numeric(18,2) not null check (principal > 0),
  term integer not null check (term > 0),
  periodic_rate_percent numeric(9,6) not null check (periodic_rate_percent >= 0),
  interest_method text not null,
  first_due_rule text not null,
  weekend_policy text not null,
  month_end_rule text not null,
  allocation_order text not null,
  disbursed_at timestamptz not null,
  disbursed_by uuid not null references public.staff_profiles(id),
  created_at timestamptz not null default now()
);

create table public.loan_installments (
  id uuid primary key default gen_random_uuid(),
  loan_id uuid not null references public.loans(id) on delete restrict,
  installment_number integer not null check (installment_number > 0),
  due_date date not null,
  principal_due numeric(18,2) not null check (principal_due >= 0),
  interest_due numeric(18,2) not null check (interest_due >= 0),
  principal_paid numeric(18,2) not null default 0 check (principal_paid >= 0 and principal_paid <= principal_due),
  interest_paid numeric(18,2) not null default 0 check (interest_paid >= 0 and interest_paid <= interest_due),
  scheduled_remaining_principal numeric(18,2) not null check (scheduled_remaining_principal >= 0),
  fully_paid_at timestamptz,
  created_at timestamptz not null default now(),
  unique (loan_id, installment_number)
);

create table public.loan_payments (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  request_fingerprint text not null,
  loan_id uuid not null references public.loans(id),
  receipt_reference text not null,
  amount numeric(18,2) not null check (amount > 0),
  payment_date date not null,
  recorded_by uuid not null references public.staff_profiles(id),
  recorded_at timestamptz not null default now(),
  unique (loan_id, receipt_reference)
);

create table public.loan_payment_allocations (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.loan_payments(id) on delete restrict,
  installment_id uuid not null references public.loan_installments(id) on delete restrict,
  principal_amount numeric(18,2) not null default 0 check (principal_amount >= 0),
  interest_amount numeric(18,2) not null default 0 check (interest_amount >= 0),
  created_at timestamptz not null default now(),
  unique (payment_id, installment_id),
  check (principal_amount + interest_amount > 0)
);

create table public.staff_audit_events (
  id bigint generated always as identity primary key,
  staff_id uuid not null references public.staff_profiles(id),
  branch_id text not null,
  action text not null check (action in ('submit_application', 'approve_application', 'reject_application', 'disburse_loan', 'record_payment')),
  entity_type text not null,
  entity_id uuid not null,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index customers_name_search_idx on public.customers using gin (to_tsvector('simple', full_name));
create index customers_phone_idx on public.customers (phone);
create index customers_officer_idx on public.customers (officer_id, branch_id);
create index applications_scope_status_idx on public.loan_applications (branch_id, officer_id, status);
create index loans_scope_disbursed_idx on public.loans (branch_id, officer_id, disbursed_at);
create index installments_due_open_idx on public.loan_installments (due_date, loan_id) where fully_paid_at is null;
create index payments_loan_date_idx on public.loan_payments (loan_id, payment_date);
create index allocations_installment_idx on public.loan_payment_allocations (installment_id);
create index audit_staff_date_idx on public.staff_audit_events (staff_id, created_at desc);

create or replace function private.current_staff_active()
returns boolean language sql stable security definer set search_path = ''
as $$ select coalesce((select is_active from public.staff_profiles where id = (select auth.uid())), false) $$;
create or replace function private.current_staff_role()
returns public.staff_role language sql stable security definer set search_path = ''
as $$ select role from public.staff_profiles where id = (select auth.uid()) and is_active $$;
create or replace function private.current_branch_id()
returns text language sql stable security definer set search_path = ''
as $$ select branch_id from public.staff_profiles where id = (select auth.uid()) and is_active $$;

revoke all on all functions in schema private from public, anon;
grant execute on all functions in schema private to authenticated;

create or replace function private.set_staff_scope()
returns trigger language plpgsql security definer set search_path = '' as $$
declare profile public.staff_profiles;
begin
  select * into profile from public.staff_profiles where id = (select auth.uid()) and is_active;
  if profile.id is null then raise exception 'Active staff profile required' using errcode = '42501'; end if;
  new.officer_id := profile.id;
  new.branch_id := profile.branch_id;
  new.updated_at := now();
  return new;
end $$;

create or replace function private.validate_application()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare product public.loan_products;
begin
  select * into product from public.loan_products where id = new.product_id and is_active;
  if product.id is null then raise exception 'Active loan product required'; end if;
  if new.term not between product.min_term and product.max_term then raise exception 'Term outside product limits'; end if;
  if new.currency = 'KHR' and new.requested_principal <> round(new.requested_principal, 0) then raise exception 'KHR must be a whole riel amount'; end if;
  return new;
end $$;

create trigger customers_set_scope before insert on public.customers for each row execute function private.set_staff_scope();
create trigger applications_set_scope before insert on public.loan_applications for each row execute function private.set_staff_scope();
create trigger applications_validate before insert or update of product_id, term, requested_principal, currency on public.loan_applications for each row execute function private.validate_application();

create or replace function private.round_money(value numeric, currency public.loan_currency)
returns numeric language sql immutable set search_path = ''
as $$ select round(value, case when currency = 'USD' then 2 else 0 end) $$;

create or replace function private.schedule_due_date(start_date date, frequency public.repayment_frequency, period_number integer)
returns date language plpgsql immutable set search_path = '' as $$
declare result date; target_month date; target_last date; source_last date;
begin
  if period_number < 1 then raise exception 'Period must be positive'; end if;
  if frequency = 'daily' then result := start_date + period_number;
  elsif frequency = 'weekly' then result := start_date + (period_number * 7);
  else
    target_month := (date_trunc('month', start_date)::date + make_interval(months => period_number))::date;
    target_last := (target_month + interval '1 month - 1 day')::date;
    source_last := (date_trunc('month', start_date)::date + interval '1 month - 1 day')::date;
    result := make_date(extract(year from target_month)::int, extract(month from target_month)::int,
      case when start_date = source_last then extract(day from target_last)::int else least(extract(day from start_date)::int, extract(day from target_last)::int) end);
  end if;
  if extract(isodow from result) = 6 then result := result + 2;
  elsif extract(isodow from result) = 7 then result := result + 1;
  end if;
  return result;
end $$;

create or replace function public.submit_loan_application(p_application_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare app public.loan_applications;
begin
  if not private.current_staff_active() then raise exception 'Active staff profile required' using errcode = '42501'; end if;
  select * into app from public.loan_applications where id = p_application_id for update;
  if app.id is null or app.officer_id <> (select auth.uid()) then raise exception 'Application not accessible' using errcode = '42501'; end if;
  if app.status <> 'draft' then raise exception 'Only a draft can be submitted'; end if;
  update public.loan_applications set status = 'submitted', submitted_at = now(), updated_at = now() where id = app.id;
  insert into public.staff_audit_events(staff_id, branch_id, action, entity_type, entity_id) values ((select auth.uid()), app.branch_id, 'submit_application', 'loan_application', app.id);
  return jsonb_build_object('application_id', app.id, 'status', 'submitted');
end $$;

create or replace function public.review_loan_application(p_application_id uuid, p_approve boolean, p_rejection_reason text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare app public.loan_applications; next_status public.application_status;
begin
  if private.current_staff_role() <> 'manager' then raise exception 'Manager role required' using errcode = '42501'; end if;
  select * into app from public.loan_applications where id = p_application_id and branch_id = private.current_branch_id() for update;
  if app.id is null then raise exception 'Application not in manager scope' using errcode = '42501'; end if;
  if app.status not in ('submitted', 'under_review') then raise exception 'Invalid application status transition'; end if;
  if not p_approve and nullif(trim(p_rejection_reason), '') is null then raise exception 'Rejection reason required'; end if;
  next_status := case when p_approve then 'approved' else 'rejected' end;
  update public.loan_applications set status = next_status, reviewed_by = (select auth.uid()), reviewed_at = now(),
    rejection_reason = case when p_approve then null else trim(p_rejection_reason) end, updated_at = now() where id = app.id;
  insert into public.staff_audit_events(staff_id, branch_id, action, entity_type, entity_id, details)
    values ((select auth.uid()), app.branch_id, case when p_approve then 'approve_application' else 'reject_application' end, 'loan_application', app.id, jsonb_build_object('reason', p_rejection_reason));
  return jsonb_build_object('application_id', app.id, 'status', next_status);
end $$;

create or replace function public.disburse_loan(p_application_id uuid, p_disbursement_date date)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare app public.loan_applications; product public.loan_products; new_loan public.loans; n integer;
  regular_principal numeric; principal_part numeric; interest_part numeric; allocated numeric := 0; remaining numeric;
begin
  if private.current_staff_role() <> 'manager' then raise exception 'Manager role required' using errcode = '42501'; end if;
  select * into app from public.loan_applications where id = p_application_id and branch_id = private.current_branch_id() for update;
  if app.id is null then raise exception 'Application not in manager scope' using errcode = '42501'; end if;
  if app.status <> 'approved' then raise exception 'Application must be approved'; end if;
  if p_disbursement_date > (now() at time zone 'Asia/Phnom_Penh')::date then raise exception 'Future disbursement is not allowed'; end if;
  if exists(select 1 from public.loans where application_id = app.id) then raise exception 'Application already disbursed' using errcode = '23505'; end if;
  select * into product from public.loan_products where id = app.product_id and is_active;
  if product.id is null or app.term not between product.min_term and product.max_term then raise exception 'Invalid product terms'; end if;
  if app.currency = 'KHR' and app.requested_principal <> round(app.requested_principal, 0) then raise exception 'KHR must be a whole riel amount'; end if;
  insert into public.loans(application_id, customer_id, officer_id, branch_id, product_id, product_name, repayment_frequency,
    currency, principal, term, periodic_rate_percent, interest_method, first_due_rule, weekend_policy, month_end_rule,
    allocation_order, disbursed_at, disbursed_by)
  values(app.id, app.customer_id, app.officer_id, app.branch_id, product.id, product.name, product.repayment_frequency,
    app.currency, app.requested_principal, app.term, product.periodic_rate_percent, product.interest_method, product.first_due_rule,
    product.weekend_policy, product.month_end_rule, product.allocation_order,
    (p_disbursement_date::timestamp at time zone 'Asia/Phnom_Penh'), (select auth.uid())) returning * into new_loan;
  regular_principal := private.round_money(app.requested_principal / app.term, app.currency);
  interest_part := private.round_money(app.requested_principal * product.periodic_rate_percent / 100, app.currency);
  remaining := app.requested_principal;
  for n in 1..app.term loop
    principal_part := case when n = app.term then private.round_money(app.requested_principal - allocated, app.currency) else least(regular_principal, private.round_money(app.requested_principal - allocated, app.currency)) end;
    allocated := private.round_money(allocated + principal_part, app.currency);
    remaining := private.round_money(remaining - principal_part, app.currency);
    insert into public.loan_installments(loan_id, installment_number, due_date, principal_due, interest_due, scheduled_remaining_principal)
      values(new_loan.id, n, private.schedule_due_date(p_disbursement_date, product.repayment_frequency, n), principal_part, interest_part, remaining);
  end loop;
  insert into public.staff_audit_events(staff_id, branch_id, action, entity_type, entity_id, details)
    values((select auth.uid()), new_loan.branch_id, 'disburse_loan', 'loan', new_loan.id, jsonb_build_object('principal', new_loan.principal, 'currency', new_loan.currency));
  return jsonb_build_object('loan_id', new_loan.id, 'reference', new_loan.reference);
exception when unique_violation then raise exception 'Application already disbursed' using errcode = '23505';
end $$;

create or replace function public.record_loan_payment(p_loan_id uuid, p_amount numeric, p_payment_date date, p_request_id uuid, p_receipt_reference text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare target public.loans; existing public.loan_payments; created public.loan_payments; item public.loan_installments;
  fingerprint text; rounded numeric; open_balance numeric; left_to_apply numeric; interest_part numeric; principal_part numeric;
begin
  select * into target from public.loans where id = p_loan_id for update;
  if target.id is null then raise exception 'Loan not found'; end if;
  if not private.current_staff_active() or not (target.officer_id = (select auth.uid()) or (private.current_staff_role() = 'manager' and target.branch_id = private.current_branch_id())) then
    raise exception 'Loan not in staff scope' using errcode = '42501';
  end if;
  rounded := private.round_money(p_amount, target.currency);
  if p_amount <= 0 or p_amount <> rounded then raise exception 'Amount has invalid currency precision'; end if;
  if p_payment_date > (now() at time zone 'Asia/Phnom_Penh')::date then raise exception 'Future payment is not allowed'; end if;
  if nullif(trim(p_receipt_reference), '') is null then raise exception 'Receipt reference required'; end if;
  fingerprint := encode(extensions.digest(concat_ws('|', p_loan_id::text, rounded::text, p_payment_date::text, trim(p_receipt_reference)), 'sha256'), 'hex');
  select * into existing from public.loan_payments where request_id = p_request_id;
  if existing.id is not null then
    if existing.request_fingerprint <> fingerprint then raise exception 'Request ID reused with different data' using errcode = '22000'; end if;
    return jsonb_build_object('payment_id', existing.id, 'receipt_reference', existing.receipt_reference, 'idempotent_replay', true);
  end if;
  select coalesce(sum((principal_due - principal_paid) + (interest_due - interest_paid)), 0) into open_balance from public.loan_installments where loan_id = target.id;
  if rounded > open_balance then raise exception 'Payment exceeds open loan balance'; end if;
  insert into public.loan_payments(request_id, request_fingerprint, loan_id, receipt_reference, amount, payment_date, recorded_by)
    values(p_request_id, fingerprint, target.id, trim(p_receipt_reference), rounded, p_payment_date, (select auth.uid())) returning * into created;
  left_to_apply := rounded;
  for item in select * from public.loan_installments where loan_id = target.id and (principal_paid < principal_due or interest_paid < interest_due) order by due_date, installment_number for update loop
    exit when left_to_apply = 0;
    interest_part := least(left_to_apply, private.round_money(item.interest_due - item.interest_paid, target.currency));
    left_to_apply := private.round_money(left_to_apply - interest_part, target.currency);
    principal_part := least(left_to_apply, private.round_money(item.principal_due - item.principal_paid, target.currency));
    left_to_apply := private.round_money(left_to_apply - principal_part, target.currency);
    update public.loan_installments set interest_paid = interest_paid + interest_part, principal_paid = principal_paid + principal_part,
      fully_paid_at = case when interest_paid + interest_part = interest_due and principal_paid + principal_part = principal_due then (p_payment_date::timestamp at time zone 'Asia/Phnom_Penh') else fully_paid_at end where id = item.id;
    if interest_part + principal_part > 0 then insert into public.loan_payment_allocations(payment_id, installment_id, principal_amount, interest_amount) values(created.id, item.id, principal_part, interest_part); end if;
  end loop;
  if left_to_apply <> 0 then raise exception 'Payment allocation failed'; end if;
  insert into public.staff_audit_events(staff_id, branch_id, action, entity_type, entity_id, details)
    values((select auth.uid()), target.branch_id, 'record_payment', 'loan_payment', created.id, jsonb_build_object('loan_id', target.id, 'amount', rounded));
  return jsonb_build_object('payment_id', created.id, 'receipt_reference', created.receipt_reference, 'idempotent_replay', false);
exception when unique_violation then
  select * into existing from public.loan_payments where request_id = p_request_id;
  if existing.id is not null and existing.request_fingerprint = fingerprint then return jsonb_build_object('payment_id', existing.id, 'receipt_reference', existing.receipt_reference, 'idempotent_replay', true); end if;
  raise;
end $$;

create or replace function public.portfolio_dashboard(p_from_date date, p_report_date date, p_frequency public.repayment_frequency default null, p_currency public.loan_currency default null)
returns table(currency public.loan_currency, total_disbursed numeric, outstanding_principal numeric, due_today numeric, collected_today numeric, overdue_amount numeric)
language sql stable security invoker set search_path = '' as $$
  with visible_loans as (
    select l.* from public.loans l
    where (l.disbursed_at at time zone 'Asia/Phnom_Penh')::date <= p_report_date
      and (p_frequency is null or l.repayment_frequency = p_frequency)
      and (p_currency is null or l.currency = p_currency)
  ), allocation_to_report as (
    select a.installment_id, sum(a.principal_amount) principal_paid, sum(a.interest_amount) interest_paid
    from public.loan_payment_allocations a join public.loan_payments p on p.id = a.payment_id
    where p.payment_date <= p_report_date group by a.installment_id
  ), loan_principal_paid as (
    select i.loan_id, sum(coalesce(a.principal_paid, 0)) paid
    from public.loan_installments i left join allocation_to_report a on a.installment_id = i.id group by i.loan_id
  ), currencies(code) as (values ('USD'::public.loan_currency), ('KHR'::public.loan_currency))
  select c.code,
    coalesce((select sum(l.principal) from visible_loans l where l.currency = c.code and (l.disbursed_at at time zone 'Asia/Phnom_Penh')::date between p_from_date and p_report_date), 0),
    coalesce((select sum(l.principal - coalesce(pp.paid, 0)) from visible_loans l left join loan_principal_paid pp on pp.loan_id = l.id where l.currency = c.code), 0),
    coalesce((select sum((i.principal_due + i.interest_due) - (coalesce(a.principal_paid, 0) + coalesce(a.interest_paid, 0))) from public.loan_installments i join visible_loans l on l.id = i.loan_id left join allocation_to_report a on a.installment_id = i.id where l.currency = c.code and i.due_date = p_report_date), 0),
    coalesce((select sum(p.amount) from public.loan_payments p join visible_loans l on l.id = p.loan_id where l.currency = c.code and p.payment_date = p_report_date), 0),
    coalesce((select sum(greatest((i.principal_due + i.interest_due) - (coalesce(a.principal_paid, 0) + coalesce(a.interest_paid, 0)), 0)) from public.loan_installments i join visible_loans l on l.id = i.loan_id left join allocation_to_report a on a.installment_id = i.id where l.currency = c.code and i.due_date < p_report_date), 0)
  from currencies c where p_currency is null or c.code = p_currency order by c.code;
$$;

revoke all on function public.submit_loan_application(uuid) from public, anon;
revoke all on function public.review_loan_application(uuid, boolean, text) from public, anon;
revoke all on function public.disburse_loan(uuid, date) from public, anon;
revoke all on function public.record_loan_payment(uuid, numeric, date, uuid, text) from public, anon;
grant execute on function public.submit_loan_application(uuid), public.review_loan_application(uuid, boolean, text), public.disburse_loan(uuid, date), public.record_loan_payment(uuid, numeric, date, uuid, text) to authenticated;
revoke all on function public.portfolio_dashboard(date, date, public.repayment_frequency, public.loan_currency) from public, anon;
grant execute on function public.portfolio_dashboard(date, date, public.repayment_frequency, public.loan_currency) to authenticated;

alter table public.staff_profiles enable row level security;
alter table public.customers enable row level security;
alter table public.loan_products enable row level security;
alter table public.loan_applications enable row level security;
alter table public.loans enable row level security;
alter table public.loan_installments enable row level security;
alter table public.loan_payments enable row level security;
alter table public.loan_payment_allocations enable row level security;
alter table public.staff_audit_events enable row level security;

revoke all on all tables in schema public from anon, authenticated;
revoke all on sequence public.application_reference_seq, public.loan_reference_seq from anon, authenticated;
grant usage, select on sequence public.application_reference_seq to authenticated;
grant select on public.staff_profiles, public.loan_products, public.customers, public.loan_applications, public.loans, public.loan_installments, public.loan_payments, public.loan_payment_allocations, public.staff_audit_events to authenticated;
grant insert, update on public.customers to authenticated;
grant insert on public.loan_applications to authenticated;

create policy staff_read_scope on public.staff_profiles for select to authenticated using (id = (select auth.uid()) or (private.current_staff_role() = 'manager' and branch_id = private.current_branch_id()));
create policy products_read on public.loan_products for select to authenticated using (private.current_staff_active());
create policy customers_read_scope on public.customers for select to authenticated using (officer_id = (select auth.uid()) or (private.current_staff_role() = 'manager' and branch_id = private.current_branch_id()));
create policy customers_insert_own on public.customers for insert to authenticated with check (officer_id = (select auth.uid()) and branch_id = private.current_branch_id());
create policy customers_update_own on public.customers for update to authenticated using (officer_id = (select auth.uid())) with check (officer_id = (select auth.uid()) and branch_id = private.current_branch_id());
create policy applications_read_scope on public.loan_applications for select to authenticated using (officer_id = (select auth.uid()) or (private.current_staff_role() = 'manager' and branch_id = private.current_branch_id()));
create policy applications_insert_own on public.loan_applications for insert to authenticated with check (officer_id = (select auth.uid()) and branch_id = private.current_branch_id() and status in ('draft', 'submitted'));
create policy loans_read_scope on public.loans for select to authenticated using (officer_id = (select auth.uid()) or (private.current_staff_role() = 'manager' and branch_id = private.current_branch_id()));
create policy installments_read_scope on public.loan_installments for select to authenticated using (exists(select 1 from public.loans where loans.id = loan_installments.loan_id));
create policy payments_read_scope on public.loan_payments for select to authenticated using (exists(select 1 from public.loans where loans.id = loan_payments.loan_id));
create policy allocations_read_scope on public.loan_payment_allocations for select to authenticated using (exists(select 1 from public.loan_payments where loan_payments.id = loan_payment_allocations.payment_id));
create policy audit_read_scope on public.staff_audit_events for select to authenticated using (staff_id = (select auth.uid()) or (private.current_staff_role() = 'manager' and branch_id = private.current_branch_id()));

insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('customer-faces', 'customer-faces', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

create policy customer_faces_read on storage.objects for select to authenticated using (
  bucket_id = 'customer-faces' and exists(select 1 from public.customers where customers.id::text = (storage.foldername(name))[1])
);
create policy customer_faces_insert on storage.objects for insert to authenticated with check (
  bucket_id = 'customer-faces' and exists(select 1 from public.customers where customers.id::text = (storage.foldername(name))[1] and customers.officer_id = (select auth.uid()))
);
create policy customer_faces_update on storage.objects for update to authenticated using (
  bucket_id = 'customer-faces' and exists(select 1 from public.customers where customers.id::text = (storage.foldername(name))[1] and customers.officer_id = (select auth.uid()))
) with check (
  bucket_id = 'customer-faces' and exists(select 1 from public.customers where customers.id::text = (storage.foldername(name))[1] and customers.officer_id = (select auth.uid()))
);

comment on table public.loan_installments is 'Saved official schedule. Flat interest on original principal; first due one product period after disbursement; weekends move forward to Monday; month-end is preserved; USD rounds to cents and KHR to whole riel.';
comment on column public.loans.allocation_order is 'Snapshot rule: allocate oldest due installment, interest before principal.';
