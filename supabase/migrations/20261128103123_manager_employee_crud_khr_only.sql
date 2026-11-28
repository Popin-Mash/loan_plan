-- Manager-scoped employee administration and KHR-only origination.
-- Existing USD history remains readable, but every new or modified application
-- and every newly disbursed loan must use Cambodian riel.

alter table public.staff_profiles
  add column email text,
  add column updated_at timestamptz not null default now();

update public.staff_profiles profile
set email = auth_user.email
from auth.users auth_user
where auth_user.id = profile.id;

alter table public.staff_profiles
  add constraint staff_profiles_email_format check (
    email is null or email = lower(trim(email)) and position('@' in email) > 1
  );

create unique index staff_profiles_email_unique
  on public.staff_profiles (lower(email))
  where email is not null;

create or replace function private.set_updated_at()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  new.updated_at := now();
  return new;
end $$;

create trigger staff_profiles_set_updated_at
before update on public.staff_profiles
for each row execute function private.set_updated_at();

revoke all on function private.set_updated_at() from public, anon, authenticated;

alter table public.staff_audit_events
  drop constraint if exists staff_audit_events_action_check;

alter table public.staff_audit_events
  add constraint staff_audit_events_action_check check (action in (
    'submit_application', 'approve_application', 'reject_application',
    'disburse_loan', 'record_payment', 'create_employee',
    'update_employee', 'delete_employee', 'deactivate_employee'
  ));

alter table public.loan_applications
  alter column currency set default 'KHR',
  add constraint loan_applications_khr_only check (currency = 'KHR') not valid;

alter table public.loans
  alter column currency set default 'KHR',
  add constraint loans_khr_only check (currency = 'KHR') not valid;

create or replace function private.validate_application()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare product public.loan_products;
begin
  select * into product
  from public.loan_products
  where id = new.product_id and is_active;

  if product.id is null then
    raise exception 'Active loan product required';
  end if;
  if new.term not between product.min_term and product.max_term then
    raise exception 'Term outside product limits';
  end if;
  if new.currency <> 'KHR' then
    raise exception 'Only KHR currency is supported' using errcode = '22000';
  end if;
  if new.requested_principal <> round(new.requested_principal, 0) then
    raise exception 'KHR must be a whole riel amount' using errcode = '22000';
  end if;
  if tg_op = 'INSERT' then
    new.periodic_rate_percent := coalesce(
      new.periodic_rate_percent,
      product.periodic_rate_percent
    );
  end if;
  return new;
end $$;

comment on column public.staff_profiles.email is
  'Normalized sign-in email copied from Auth for manager-scoped staff lists.';
comment on constraint loan_applications_khr_only on public.loan_applications is
  'Legacy foreign-currency rows remain readable; all new or updated applications are KHR.';
comment on constraint loans_khr_only on public.loans is
  'Legacy foreign-currency rows remain readable; all new loans are KHR.';

create or replace function public.create_customer_application(
  p_customer_id uuid,
  p_create_customer boolean,
  p_product_id uuid,
  p_principal numeric,
  p_term integer,
  p_full_name text default null,
  p_gender text default null,
  p_date_of_birth date default null,
  p_place_of_birth text default null,
  p_address text default null,
  p_phone text default null,
  p_latitude numeric default null,
  p_longitude numeric default null,
  p_periodic_rate_percent numeric default null,
  p_submit boolean default false,
  p_face_photo_path text default null
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  profile public.staff_profiles;
  product public.loan_products;
  customer public.customers;
  application public.loan_applications;
  rate numeric;
begin
  select * into profile
  from public.staff_profiles
  where id = (select auth.uid()) and is_active;
  if profile.id is null then
    raise exception 'Active staff profile required' using errcode = '42501';
  end if;

  select * into product
  from public.loan_products
  where id = p_product_id and is_active;
  if product.id is null then
    raise exception 'Active loan product required';
  end if;
  if p_principal <= 0 or p_principal >= 1e16 or p_principal <> round(p_principal, 0) then
    raise exception 'KHR principal must be a positive whole riel amount';
  end if;
  if p_term not between product.min_term and product.max_term then
    raise exception 'Term outside product limits';
  end if;
  if p_periodic_rate_percent is not null
    and (
      p_periodic_rate_percent < 0
      or p_periodic_rate_percent > 999.999999
      or p_periodic_rate_percent <> round(p_periodic_rate_percent, 6)
    ) then
    raise exception 'Invalid periodic interest rate';
  end if;

  if p_create_customer then
    if nullif(trim(p_full_name), '') is null
      or nullif(trim(p_place_of_birth), '') is null
      or nullif(trim(p_address), '') is null
      or nullif(trim(p_phone), '') is null
      or p_gender not in ('female', 'male', 'other')
      or p_date_of_birth is null
      or p_latitude is null
      or p_latitude not between -90 and 90
      or p_longitude is null
      or p_longitude not between -180 and 180 then
      raise exception 'Valid customer details are required';
    end if;
    insert into public.customers(
      id, full_name, gender, date_of_birth, place_of_birth,
      current_address, phone, face_photo_path, latitude, longitude
    ) values (
      p_customer_id, trim(p_full_name), p_gender, p_date_of_birth,
      trim(p_place_of_birth), trim(p_address), trim(p_phone),
      p_face_photo_path,
      p_latitude, p_longitude
    ) returning * into customer;
  else
    select * into customer
    from public.customers
    where id = p_customer_id
      and branch_id = profile.branch_id
      and (officer_id = profile.id or profile.role = 'manager');
    if customer.id is null then
      raise exception 'Customer not accessible' using errcode = '42501';
    end if;
  end if;

  rate := coalesce(p_periodic_rate_percent, product.periodic_rate_percent);
  insert into public.loan_applications(
    customer_id, product_id, requested_principal, currency,
    term, periodic_rate_percent, status,
    submitted_at
  ) values (
    customer.id, p_product_id, p_principal, 'KHR',
    p_term, rate,
    case when p_submit then 'submitted' else 'draft' end,
    case when p_submit then now() else null end
  ) returning * into application;

  if p_submit then
    insert into public.staff_audit_events(
      staff_id, branch_id, action, entity_type, entity_id
    ) values (
      profile.id, profile.branch_id, 'submit_application',
      'loan_application', application.id
    );
  end if;

  return jsonb_build_object(
    'application_id', application.id,
    'customer_id', customer.id,
    'status', application.status
  );
end;
$$;

revoke all on function public.create_customer_application(
  uuid, boolean, uuid, numeric, integer, text, text, date,
  text, text, text, numeric, numeric, numeric, boolean, text
) from public, anon;
grant execute on function public.create_customer_application(
  uuid, boolean, uuid, numeric, integer, text, text, date,
  text, text, text, numeric, numeric, numeric, boolean, text
) to authenticated;
