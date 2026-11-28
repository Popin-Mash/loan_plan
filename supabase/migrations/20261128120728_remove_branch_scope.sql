-- Remove branch membership from the loan workspace without dropping rows.

-- Authorization follows active staff roles. Officers retain record ownership.
-- Staff can still read their own profile so sign-in can report inactive accounts.
alter policy staff_read_scope on public.staff_profiles using (
  id = (select auth.uid()) or (select private.current_staff_role()) = 'manager'
);
alter policy customers_read_scope on public.customers using (
  (select private.current_staff_active())
  and (officer_id = (select auth.uid()) or (select private.current_staff_role()) = 'manager')
);
alter policy customers_insert_own on public.customers with check (
  (select private.current_staff_active()) and officer_id = (select auth.uid())
);
alter policy customers_update_own on public.customers using (
  (select private.current_staff_active()) and officer_id = (select auth.uid())
) with check (
  (select private.current_staff_active()) and officer_id = (select auth.uid())
);
alter policy applications_read_scope on public.loan_applications using (
  (select private.current_staff_active())
  and (officer_id = (select auth.uid()) or (select private.current_staff_role()) = 'manager')
);
alter policy applications_insert_own on public.loan_applications with check (
  (select private.current_staff_active())
  and officer_id = (select auth.uid())
  and status in ('draft', 'submitted')
  and exists (
    select 1 from public.customers
    where customers.id = loan_applications.customer_id
  )
);
alter policy loans_read_scope on public.loans using (
  (select private.current_staff_active())
  and (officer_id = (select auth.uid()) or (select private.current_staff_role()) = 'manager')
);
alter policy audit_read_scope on public.staff_audit_events using (
  (select private.current_staff_active())
  and (staff_id = (select auth.uid()) or (select private.current_staff_role()) = 'manager')
);

create or replace function private.set_staff_scope()
returns trigger language plpgsql security definer set search_path = '' as $$
declare profile public.staff_profiles;
begin
  select * into profile from public.staff_profiles where id = (select auth.uid()) and is_active;
  if profile.id is null then raise exception 'Active staff profile required' using errcode = '42501'; end if;
  new.officer_id := profile.id;
  new.updated_at := now();
  return new;
end $$;

create or replace function public.submit_loan_application(p_application_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare app public.loan_applications;
begin
  if not private.current_staff_active() then raise exception 'Active staff profile required' using errcode = '42501'; end if;
  select * into app from public.loan_applications where id = p_application_id for update;
  if app.id is null or (app.officer_id <> (select auth.uid()) and private.current_staff_role() is distinct from 'manager') then raise exception 'Application not accessible' using errcode = '42501'; end if;
  if app.status <> 'draft' then raise exception 'Only a draft can be submitted'; end if;
  update public.loan_applications set status = 'submitted', submitted_at = now(), updated_at = now() where id = app.id;
  insert into public.staff_audit_events(staff_id, action, entity_type, entity_id) values ((select auth.uid()), 'submit_application', 'loan_application', app.id);
  return jsonb_build_object('application_id', app.id, 'status', 'submitted');
end $$;

create or replace function public.review_loan_application(p_application_id uuid, p_approve boolean, p_rejection_reason text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare app public.loan_applications; next_status public.application_status;
begin
  if private.current_staff_role() is distinct from 'manager' then raise exception 'Manager role required' using errcode = '42501'; end if;
  select * into app from public.loan_applications where id = p_application_id for update;
  if app.id is null then raise exception 'Application not found' using errcode = '42501'; end if;
  if app.status not in ('submitted', 'under_review') then raise exception 'Invalid application status transition'; end if;
  if p_approve is null then raise exception 'Approval decision required'; end if;
  if not p_approve and nullif(trim(p_rejection_reason), '') is null then raise exception 'Rejection reason required'; end if;
  next_status := case when p_approve then 'approved' else 'rejected' end;
  update public.loan_applications set status = next_status, reviewed_by = (select auth.uid()), reviewed_at = now(),
    rejection_reason = case when p_approve then null else trim(p_rejection_reason) end, updated_at = now() where id = app.id;
  insert into public.staff_audit_events(staff_id, action, entity_type, entity_id, details)
    values ((select auth.uid()), case when p_approve then 'approve_application' else 'reject_application' end, 'loan_application', app.id, jsonb_build_object('reason', p_rejection_reason));
  return jsonb_build_object('application_id', app.id, 'status', next_status);
end $$;

create or replace function public.disburse_loan(p_application_id uuid, p_disbursement_date date)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare app public.loan_applications; product public.loan_products; new_loan public.loans; n integer;
  regular_principal numeric; principal_part numeric; interest_part numeric; allocated numeric := 0; remaining numeric;
begin
  if private.current_staff_role() is distinct from 'manager' then raise exception 'Manager role required' using errcode = '42501'; end if;
  select * into app from public.loan_applications where id = p_application_id for update;
  if app.id is null then raise exception 'Application not found' using errcode = '42501'; end if;
  if app.status <> 'approved' then raise exception 'Application must be approved'; end if;
  if p_disbursement_date > (now() at time zone 'Asia/Phnom_Penh')::date then raise exception 'Future disbursement is not allowed'; end if;
  if exists(select 1 from public.loans where application_id = app.id) then raise exception 'Application already disbursed' using errcode = '23505'; end if;
  select * into product from public.loan_products where id = app.product_id and is_active;
  if product.id is null or app.term not between product.min_term and product.max_term then raise exception 'Invalid product terms'; end if;
  if app.currency = 'KHR' and app.requested_principal <> round(app.requested_principal, 0) then raise exception 'KHR must be a whole riel amount'; end if;
  insert into public.loans(application_id, customer_id, officer_id, product_id, product_name, repayment_frequency,
    currency, principal, term, periodic_rate_percent, interest_method, first_due_rule, weekend_policy, month_end_rule,
    allocation_order, disbursed_at, disbursed_by)
  values(app.id, app.customer_id, app.officer_id, product.id, product.name, product.repayment_frequency,
    app.currency, app.requested_principal, app.term, coalesce(app.periodic_rate_percent, product.periodic_rate_percent),
    product.interest_method, product.first_due_rule, product.weekend_policy, product.month_end_rule, product.allocation_order,
    (p_disbursement_date::timestamp at time zone 'Asia/Phnom_Penh'), (select auth.uid())) returning * into new_loan;
  regular_principal := private.round_money(app.requested_principal / app.term, app.currency);
  interest_part := private.round_money(app.requested_principal * new_loan.periodic_rate_percent / 100, app.currency);
  remaining := app.requested_principal;
  for n in 1..app.term loop
    principal_part := case when n = app.term then private.round_money(app.requested_principal - allocated, app.currency) else least(regular_principal, private.round_money(app.requested_principal - allocated, app.currency)) end;
    allocated := private.round_money(allocated + principal_part, app.currency);
    remaining := private.round_money(remaining - principal_part, app.currency);
    insert into public.loan_installments(loan_id, installment_number, due_date, principal_due, interest_due, scheduled_remaining_principal)
      values(new_loan.id, n, private.schedule_due_date(p_disbursement_date, product.repayment_frequency, n), principal_part, interest_part, remaining);
  end loop;
  insert into public.staff_audit_events(staff_id, action, entity_type, entity_id, details)
    values((select auth.uid()), 'disburse_loan', 'loan', new_loan.id,
      jsonb_build_object('principal', new_loan.principal, 'currency', new_loan.currency, 'periodic_rate_percent', new_loan.periodic_rate_percent));
  return jsonb_build_object('loan_id', new_loan.id, 'reference', new_loan.reference);
exception when unique_violation then raise exception 'Application already disbursed' using errcode = '23505';
end $$;

create or replace function public.record_loan_payment(p_loan_id uuid, p_amount numeric, p_payment_date date, p_request_id uuid, p_receipt_reference text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare target public.loans; existing public.loan_payments; created public.loan_payments; item public.loan_installments;
  fingerprint text; rounded numeric; open_balance numeric; left_to_apply numeric; interest_part numeric; principal_part numeric;
begin
  if not private.current_staff_active() then raise exception 'Active staff profile required' using errcode = '42501'; end if;
  select * into target from public.loans
  where id = p_loan_id
    and (officer_id = (select auth.uid()) or private.current_staff_role() = 'manager')
  for update;
  if target.id is null then raise exception 'Loan not accessible' using errcode = '42501'; end if;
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
  insert into public.staff_audit_events(staff_id, action, entity_type, entity_id, details)
    values((select auth.uid()), 'record_payment', 'loan_payment', created.id, jsonb_build_object('loan_id', target.id, 'amount', rounded));
  return jsonb_build_object('payment_id', created.id, 'receipt_reference', created.receipt_reference, 'idempotent_replay', false);
exception when unique_violation then
  select * into existing from public.loan_payments where request_id = p_request_id;
  if existing.id is not null and existing.request_fingerprint = fingerprint then return jsonb_build_object('payment_id', existing.id, 'receipt_reference', existing.receipt_reference, 'idempotent_replay', true); end if;
  raise;
end $$;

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
    case when p_submit then 'submitted'::public.application_status
         else 'draft'::public.application_status end,
    case when p_submit then now() else null end
  ) returning * into application;

  if p_submit then
    insert into public.staff_audit_events(
      staff_id, action, entity_type, entity_id
    ) values (
      profile.id, 'submit_application',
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

revoke execute on function private.set_staff_scope() from public, anon, authenticated;
drop function private.current_branch_id();

-- Dropping these columns also removes their dependent indexes. Keep the
-- officer-based lookup indexes used by RLS and the portfolio lists.
alter table public.staff_audit_events drop column branch_id;
alter table public.loans drop column branch_id;
alter table public.loan_applications drop column branch_id;
alter table public.customers drop column branch_id;
alter table public.staff_profiles drop column branch_id;

create index customers_officer_idx on public.customers (officer_id);
create index applications_scope_status_idx on public.loan_applications (officer_id, status);
create index loans_scope_disbursed_idx on public.loans (officer_id, disbursed_at);

-- The employee function uses a server-side service role. Grant its table
-- access explicitly for projects with automatic Data API grants disabled.
grant select, insert, update on public.staff_profiles to service_role;
grant select on public.customers, public.loan_applications, public.loans,
  public.loan_payments, public.staff_audit_events to service_role;
grant insert on public.staff_audit_events to service_role;
