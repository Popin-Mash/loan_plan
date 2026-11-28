begin;
select '1..1';

insert into auth.users(id, email) values
  ('e1000000-0000-0000-0000-000000000001', 'scope-officer@example.test'),
  ('e1000000-0000-0000-0000-000000000002', 'scope-manager@example.test'),
  ('e1000000-0000-0000-0000-000000000003', 'scope-other@example.test');

insert into public.staff_profiles(id, full_name, role) values
  ('e1000000-0000-0000-0000-000000000001', 'Scope Officer', 'officer'),
  ('e1000000-0000-0000-0000-000000000002', 'Scope Manager', 'manager'),
  ('e1000000-0000-0000-0000-000000000003', 'Other Officer', 'officer');

insert into public.loan_products(id, name, repayment_frequency, default_term, min_term, max_term, periodic_rate_percent)
values ('e2000000-0000-0000-0000-000000000001', 'Scope Test', 'daily', 5, 1, 10, 0.25);

set local role authenticated;
do $$
declare
  officer constant uuid := 'e1000000-0000-0000-0000-000000000001';
  manager constant uuid := 'e1000000-0000-0000-0000-000000000002';
  other_officer constant uuid := 'e1000000-0000-0000-0000-000000000003';
  product constant uuid := 'e2000000-0000-0000-0000-000000000001';
  customer constant uuid := 'e3000000-0000-0000-0000-000000000001';
  application uuid;
  issued_loan uuid;
  business_day date := (now() at time zone 'Asia/Phnom_Penh')::date;
begin
  perform set_config('request.jwt.claim.sub', officer::text, true);
  application := (public.create_customer_application(
    customer, true, product, 1000, 5,
    'Scope Customer', 'other', date '1990-01-01',
    'Phnom Penh', 'Phnom Penh', '015000001', 11.55, 104.93
  )->>'application_id')::uuid;
  if not exists(select 1 from public.loan_applications where id = application and officer_id = officer) then
    raise exception 'An officer could not read their own draft';
  end if;

  perform set_config('request.jwt.claim.sub', other_officer::text, true);
  if exists(select 1 from public.customers where id = customer)
    or exists(select 1 from public.loan_applications where id = application) then
    raise exception 'Another officer could read the customer or application';
  end if;
  begin
    perform public.create_customer_application(customer, false, product, 1000, 5);
    raise exception 'Another officer could open a loan for this customer';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.review_loan_application(application, true);
    raise exception 'An officer could approve a loan';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub', manager::text, true);
  if (select count(*) from public.staff_profiles where id in (officer, manager, other_officer)) <> 3
    or not exists(select 1 from public.customers where id = customer) then
    raise exception 'The manager could not see all workspace staff or customers';
  end if;
  perform public.submit_loan_application(application);
  perform public.review_loan_application(application, true);
  issued_loan := (public.disburse_loan(application, business_day)->>'loan_id')::uuid;
  perform public.record_loan_payment(
    issued_loan, 10, business_day, 'e4000000-0000-0000-0000-000000000001', 'SCOPE-001'
  );
  if not exists(select 1 from public.loan_payments where loan_id = issued_loan)
    or not exists(select 1 from public.staff_audit_events where entity_id = application and staff_id = manager) then
    raise exception 'The manager could not read the saved payment and audit event';
  end if;

  perform set_config('request.jwt.claim.sub', other_officer::text, true);
  if exists(select 1 from public.loans where id = issued_loan)
    or exists(select 1 from public.loan_payments where loan_id = issued_loan) then
    raise exception 'Another officer could read the issued loan or payment';
  end if;
end $$;

reset role;
update public.staff_profiles set is_active = false
where id = 'e1000000-0000-0000-0000-000000000001';

set local role authenticated;
set local "request.jwt.claim.sub" = 'e1000000-0000-0000-0000-000000000001';
do $$
begin
  if exists(select 1 from public.customers where id = 'e3000000-0000-0000-0000-000000000001')
    or exists(select 1 from public.loans where officer_id = (select auth.uid())) then
    raise exception 'An inactive officer retained access to portfolio data';
  end if;
end $$;

select 'ok 1 - managers see the workspace and officers retain active ownership checks';
rollback;
