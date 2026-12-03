begin;
select '1..1';

insert into auth.users(id, email)
values ('e9100000-0000-0000-0000-000000000001', 'form-save@example.test');
insert into public.staff_profiles(id, full_name, role)
values ('e9100000-0000-0000-0000-000000000001', 'Form Save Officer', 'officer');
insert into public.loan_products(id, name, repayment_frequency, default_term, min_term, max_term, periodic_rate_percent)
values ('e9100000-0000-0000-0000-000000000002', 'Form save test', 'weekly', 5, 1, 10, 0.25);

set local role authenticated;
set local "request.jwt.claim.sub" = 'e9100000-0000-0000-0000-000000000001';
do $$
declare
  product constant uuid := 'e9100000-0000-0000-0000-000000000002';
  customer constant uuid := 'e9100000-0000-0000-0000-000000000003';
  bad_customer constant uuid := 'e9100000-0000-0000-0000-000000000004';
  details constant jsonb := '{
    "form":{"loan_purpose":"សម្ភារៈការងារ","current_commune":"ទឹកថ្លា"},
    "people":[{"party_role":"borrower","national_id":"001234567","income_khr":1250000,"expenses_khr":250000}],
    "collateral":[{"item_number":1,"registration_number":"00012"}]
  }';
  revised jsonb := jsonb_set(details, '{form,loan_purpose}', '"Revised purpose"');
  result jsonb;
  application uuid;
begin
  begin
    perform public.create_customer_application_with_form(
      bad_customer, true, product, 1000000, 5,
      jsonb_set(details, '{collateral,0,item_number}', '3'),
      'Rollback Customer', 'female', date '1990-01-01',
      'Phnom Penh', 'Phnom Penh', '012000002', 11.55, 104.93, p_submit => true
    );
    raise exception 'Invalid collateral was accepted';
  exception when check_violation then null;
  end;
  if exists (select 1 from public.customers where id = bad_customer)
    or exists (select 1 from public.loan_applications where customer_id = bad_customer) then
    raise exception 'One part of a rejected submission was left behind';
  end if;

  result := public.create_customer_application_with_form(
    customer, true, product, 1000000, 5, details,
    'Form Save Customer', 'female', date '1990-01-01',
    'Phnom Penh', 'Phnom Penh', '012000001', 11.55, 104.93, p_submit => true
  );
  application := (result->>'application_id')::uuid;
  if result->>'status' <> 'submitted' or not exists (
    select 1 from public.loan_application_customer_details
    where application_id = application and status = 'submitted'
      and borrower_national_id = '001234567' and borrower_remaining_income_khr = 1000000
      and loan_purpose = 'សម្ភារៈការងារ'
  ) then
    raise exception 'Submission did not save the parent and form together';
  end if;

  result := public.create_customer_application_with_form(customer, false, product, 1000000, 5, details);
  application := (result->>'application_id')::uuid;
  begin
    perform public.revise_loan_application_with_form(application, product, 1500000, 99, 0.25, true, revised);
    raise exception 'Invalid repayment terms were accepted';
  exception when raise_exception then
    if sqlerrm = 'Invalid repayment terms were accepted' then raise; end if;
  end;
  if exists (select 1 from public.loan_application_forms
    where application_id = application and loan_purpose = 'Revised purpose') then
    raise exception 'Invalid revision changed the supplemental form';
  end if;

  perform public.revise_loan_application_with_form(
    application, product, 1500000, 5, 0.25, true, revised
  );
  if not exists (select 1 from public.loan_application_customer_details
    where application_id = application and status = 'submitted'
      and requested_amount = 1500000 and loan_purpose = 'Revised purpose') then
    raise exception 'Revision did not save loan terms and details together';
  end if;
end;
$$;

select 'ok 1 - creation and revision save the form atomically and roll back invalid submissions';
rollback;
