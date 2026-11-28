begin;
select '1..1';

insert into auth.users(id, email) values
  ('11111111-1111-1111-1111-111111111111', 'rate-officer@example.test'),
  ('22222222-2222-2222-2222-222222222222', 'rate-manager@example.test');
insert into public.staff_profiles(id, full_name, role) values
  ('11111111-1111-1111-1111-111111111111', 'Rate Officer', 'officer'),
  ('22222222-2222-2222-2222-222222222222', 'Rate Manager', 'manager');
insert into public.loan_products(id, name, repayment_frequency, default_term, min_term, max_term, periodic_rate_percent)
values ('33333333-3333-3333-3333-333333333333', 'Rate test', 'daily', 5, 1, 10, 0.25);

set local role authenticated;
set local "request.jwt.claim.sub" = '11111111-1111-1111-1111-111111111111';
insert into public.customers(id, full_name, gender, date_of_birth, place_of_birth, current_address, phone, latitude, longitude)
values ('44444444-4444-4444-4444-444444444444', 'Rate Customer', 'other', '1990-01-01', 'Phnom Penh', 'Phnom Penh', '010000999', 11.55, 104.93);

insert into public.loan_applications(reference, customer_id, product_id, requested_principal, currency, term, status, submitted_at, periodic_rate_percent)
select 'RATE-TEST-' || suffix, '44444444-4444-4444-4444-444444444444',
  '33333333-3333-3333-3333-333333333333', 1000, 'KHR', 5, 'submitted', now(), rate
from (values ('CUSTOM', 1.25::numeric), ('HALF-CENT', 0.1005), ('ZERO', 0), ('DEFAULT', null), ('LEGACY', null)) as rates(suffix, rate);

do $$
declare invalid_rate numeric;
begin
  if (select periodic_rate_percent from public.loan_applications where reference = 'RATE-TEST-DEFAULT') is distinct from 0.25 then
    raise exception 'Product default was not saved';
  end if;
  foreach invalid_rate in array array[-1, 1000, 0.1234567, 'NaN'::numeric] loop
    begin
      insert into public.loan_applications(customer_id, product_id, requested_principal, currency, term, periodic_rate_percent)
      values ('44444444-4444-4444-4444-444444444444', '33333333-3333-3333-3333-333333333333', 1000, 'KHR', 5, invalid_rate);
      raise exception 'Invalid rate was accepted';
    exception when check_violation then null;
    end;
  end loop;
  begin
    update public.loan_applications set periodic_rate_percent = 3 where reference = 'RATE-TEST-CUSTOM';
    raise exception 'Officer could change a saved rate';
  exception when insufficient_privilege then null;
  end;
end $$;

reset role;
-- Simulate a row created before the migration and a later product rate change.
update public.loan_applications set periodic_rate_percent = null where reference = 'RATE-TEST-LEGACY';
update public.loan_products set periodic_rate_percent = 2 where id = '33333333-3333-3333-3333-333333333333';

set local role authenticated;
set local "request.jwt.claim.sub" = '22222222-2222-2222-2222-222222222222';
do $$
declare fixture record; disbursed_id uuid;
begin
  for fixture in
    select a.id, expected.rate
    from (values ('CUSTOM', 1.25::numeric), ('HALF-CENT', 0.1005), ('ZERO', 0), ('DEFAULT', 0.25), ('LEGACY', 2)) as expected(suffix, rate)
    join public.loan_applications a on a.reference = 'RATE-TEST-' || expected.suffix
  loop
    perform public.review_loan_application(fixture.id, true);
    disbursed_id := (public.disburse_loan(fixture.id, '2026-01-01')->>'loan_id')::uuid;
    if (select periodic_rate_percent from public.loans where id = disbursed_id) is distinct from fixture.rate then
      raise exception 'Disbursement used the wrong rate';
    end if;
    if (select count(*) from public.loan_installments i where i.loan_id = disbursed_id and i.interest_due = round(fixture.rate * 10, 0)) <> 5 then
      raise exception 'Installments did not use the disbursed rate';
    end if;
  end loop;
  if (select count(*) from public.loans where customer_id = '44444444-4444-4444-4444-444444444444') <> 5 then
    raise exception 'Expected five disbursed loans';
  end if;
end $$;

select 'ok 1 - custom, zero, default, and legacy rates flow through approval and disbursement';
rollback;
