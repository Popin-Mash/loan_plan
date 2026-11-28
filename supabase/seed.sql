-- Fictional portfolio for local and test projects.
-- Create officer@demo.kh and manager@demo.kh in Supabase Auth first,
-- or use scripts/configure-local-database.ps1 -SeedDemo on the local stack.
do $$
declare
  business_today constant date := (now() at time zone 'Asia/Phnom_Penh')::date;
  officer uuid;
  manager uuid;
  scenario record;
  application_id uuid;
  inserted_id uuid;
  payment record;
  payment_amount numeric;
begin
  insert into public.loan_products (
    id, name, repayment_frequency, default_term, min_term, max_term, periodic_rate_percent
  ) values
    ('10000000-0000-0000-0000-000000000001', 'Daily Micro', 'daily', 20, 5, 60, 0.25),
    ('10000000-0000-0000-0000-000000000002', 'Weekly Trade', 'weekly', 12, 4, 52, 1.00),
    ('10000000-0000-0000-0000-000000000003', 'Monthly Business', 'monthly', 6, 3, 36, 1.50)
  on conflict (id) do nothing;

  select id into officer from auth.users where email = 'officer@demo.kh';
  select id into manager from auth.users where email = 'manager@demo.kh';
  if officer is null or manager is null then
    raise notice 'Demo Auth users missing. Products seeded. Create the demo accounts and rerun for the full portfolio.';
    return;
  end if;

  insert into public.staff_profiles (id, full_name, email, role) values
    (officer, 'Vannak Demo Officer', 'officer@demo.kh', 'officer'),
    (manager, 'Sophea Demo Manager', 'manager@demo.kh', 'manager')
  on conflict (id) do nothing;

  if not exists (
    select 1 from public.staff_profiles where id = officer and role = 'officer' and is_active
  ) or not exists (
    select 1 from public.staff_profiles where id = manager and role = 'manager' and is_active
  ) then
    raise exception 'Seed requires active demo staff profiles with the expected roles';
  end if;

  perform set_config('request.jwt.claim.sub', officer::text, true);
  insert into public.customers (
    id, full_name, gender, date_of_birth, place_of_birth, current_address, phone, latitude, longitude
  ) values
    ('20000000-0000-0000-0000-000000000001', 'សុខា ចាន់', 'female', '1992-04-12', 'Kandal', 'Phnom Penh', '012345678', 11.5564, 104.9282),
    ('20000000-0000-0000-0000-000000000002', 'ដារ៉ា សេង', 'male', '1988-09-02', 'Kampong Cham', 'Kampong Cham', '0975550132', 11.9934, 105.4635),
    ('20000000-0000-0000-0000-000000000003', 'ស្រីនាង ហេង', 'female', '1996-01-30', 'Siem Reap', 'Siem Reap', '0967002401', 13.3633, 103.8564),
    ('20000000-0000-0000-0000-000000000004', 'សុភ័ក្ត្រ នួន', 'male', '1991-06-14', 'Kandal', 'Ta Khmau', '000000004', 11.4838, 104.9512),
    ('20000000-0000-0000-0000-000000000005', 'ចាន់ថា មាស', 'female', '1986-03-22', 'Battambang', 'Battambang', '000000005', 13.0957, 103.2022),
    ('20000000-0000-0000-0000-000000000006', 'រតនា កែវ', 'other', '1997-11-10', 'Takeo', 'Daun Keo', '000000006', 10.9908, 104.7849),
    ('20000000-0000-0000-0000-000000000007', 'ស្រីពៅ ឡុង', 'female', '1994-05-08', 'Kampot', 'Kampot', '000000007', 10.6105, 104.1815),
    ('20000000-0000-0000-0000-000000000008', 'វិសាល សួន', 'male', '1990-08-25', 'Prey Veng', 'Prey Veng', '000000008', 11.4868, 105.3255)
  on conflict (id) do nothing;

  for scenario in
    select *  
    from (values
      (1, 1, 1, 'DAILY',        1000000, 20, 'approved',     10),
      (2, 2, 2, 'WEEKLY',       4000000, 12, 'approved',     35),
      (3, 3, 3, 'MONTHLY',      2000000,  6, 'approved',     55),
      (4, 4, 1, 'PARTIAL',       900000, 10, 'approved',      7),
      (5, 5, 3, 'SETTLED',      1800000,  6, 'approved',    240),
      (6, 6, 1, 'DRAFT',         700000, 10, 'draft',      null),
      (7, 7, 2, 'SUBMITTED',    2200000,  8, 'submitted',  null),
      (8, 8, 3, 'UNDER-REVIEW', 3500000,  6, 'under_review', null),
      (9, 6, 2, 'REJECTED',     2000000,  8, 'rejected',   null),
      (10, 7, 3, 'APPROVED',    2800000,  6, 'approved',   null)
    ) as samples(number, customer_number, product_number, suffix, principal, term, final_status, days_since_disbursement)
    order by number
  loop
    application_id := format('30000000-0000-0000-0000-%s', lpad(scenario.number::text, 12, '0'))::uuid;
    if exists (select 1 from public.loan_applications where id = application_id) then
      continue;
    end if;

    perform set_config('request.jwt.claim.sub', officer::text, true);
    insert into public.loan_applications (
      id, reference, customer_id, product_id, requested_principal, currency, term
    ) values (
      application_id,
      'APP-DEMO-' || scenario.suffix,
      format('20000000-0000-0000-0000-%s', lpad(scenario.customer_number::text, 12, '0'))::uuid,
      format('10000000-0000-0000-0000-%s', lpad(scenario.product_number::text, 12, '0'))::uuid,
      scenario.principal, 'KHR', scenario.term
    )
    on conflict (id) do nothing
    returning id into inserted_id;

    if inserted_id is null or scenario.final_status = 'draft' then
      continue;
    end if;
    perform public.submit_loan_application(inserted_id);

    perform set_config('request.jwt.claim.sub', manager::text, true);
    case scenario.final_status
      when 'under_review' then
        update public.loan_applications
        set status = 'under_review', updated_at = now()
        where id = inserted_id;
      when 'rejected' then
        perform public.review_loan_application(inserted_id, false, 'Demo: supporting documents are incomplete.');
      when 'approved' then
        perform public.review_loan_application(inserted_id, true);
        if scenario.days_since_disbursement is not null then
          perform public.disburse_loan(inserted_id, business_today - scenario.days_since_disbursement);
        end if;
      else
        null; -- Leave the submitted scenario open for manager review.
    end case;
  end loop;

  -- Record a partial collection and a full payoff through the existing RPC.
  -- It writes the payments, allocations, installment balances, and audit events.
  perform set_config('request.jwt.claim.sub', officer::text, true);
  for payment in
    select loan.id, loan.disbursed_at, samples.request_id, samples.receipt, samples.amount, samples.days_ago
    from (values
      ('30000000-0000-0000-0000-000000000004'::uuid, '40000000-0000-0000-0000-000000000001'::uuid, 'RCP-DEMO-PARTIAL', 35000::numeric, 0),
      ('30000000-0000-0000-0000-000000000005'::uuid, '40000000-0000-0000-0000-000000000002'::uuid, 'RCP-DEMO-SETTLED', null::numeric, 30)
    ) as samples(application_id, request_id, receipt, amount, days_ago)
    join public.loans loan on loan.application_id = samples.application_id
    where loan.officer_id = officer and loan.currency = 'KHR'
      and not exists (select 1 from public.loan_payments where loan_id = loan.id)
  loop
    select sum(principal_due + interest_due - principal_paid - interest_paid)
    into payment_amount
    from public.loan_installments where loan_id = payment.id;

    if payment_amount > 0 then
      perform public.record_loan_payment(
        payment.id,
        least(coalesce(payment.amount, payment_amount), payment_amount),
        greatest(business_today - payment.days_ago, (payment.disbursed_at at time zone 'Asia/Phnom_Penh')::date),
        payment.request_id,
        payment.receipt
      );
    end if;
  end loop;
end $$;
