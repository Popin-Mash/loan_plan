begin;
select '1..1';

insert into auth.users(id, email) values
  ('e9000000-0000-0000-0000-000000000001', 'form-owner@example.test'),
  ('e9000000-0000-0000-0000-000000000002', 'form-other@example.test'),
  ('e9000000-0000-0000-0000-000000000003', 'form-manager@example.test');

insert into public.staff_profiles(id, full_name, role) values
  ('e9000000-0000-0000-0000-000000000001', 'Form Owner', 'officer'),
  ('e9000000-0000-0000-0000-000000000002', 'Other Officer', 'officer'),
  ('e9000000-0000-0000-0000-000000000003', 'Form Manager', 'manager');

insert into public.loan_products(id, name, repayment_frequency, default_term, min_term, max_term, periodic_rate_percent)
values ('e9000000-0000-0000-0000-000000000004', 'Form test', 'weekly', 5, 1, 10, 0.25);

set local role authenticated;
do $$
declare
  owner constant uuid := 'e9000000-0000-0000-0000-000000000001';
  other_staff constant uuid := 'e9000000-0000-0000-0000-000000000002';
  manager constant uuid := 'e9000000-0000-0000-0000-000000000003';
  product constant uuid := 'e9000000-0000-0000-0000-000000000004';
  customer constant uuid := 'e9000000-0000-0000-0000-000000000005';
  application uuid;
  second_application uuid;
  staff_id uuid;
begin
  perform set_config('request.jwt.claim.sub', owner::text, true);
  application := (public.create_customer_application(
    customer, true, product, 1000000, 5,
    'អ្នកខ្ចីសាកល្បង', 'female', date '1990-01-01',
    'ភ្នំពេញ', 'ភ្នំពេញ', '012000001', 11.55, 104.93
  )->>'application_id')::uuid;
  second_application := (public.create_customer_application(
    customer, false, product, 2000000, 5
  )->>'application_id')::uuid;
  if not exists (
    select 1 from public.loan_application_customer_details
    where application_id = second_application and customer_id = customer
      and borrower_name = 'អ្នកខ្ចីសាកល្បង' and borrower_phone = '012000001'
      and requested_amount = 2000000 and paper_code = application_reference
  ) then
    raise exception 'Missing customer information for an application without a form row';
  end if;

  insert into public.loan_application_forms(application_id, current_commune, loan_purpose)
    values (application, 'ទឹកថ្លា', 'ទិញសម្ភារៈ');
  insert into public.loan_application_form_people(application_id, party_role, full_name, national_id, income_khr, expenses_khr)
    values (application, 'borrower', 'អ្នកខ្ចីសាកល្បង', '001234567', 1200000, 450000),
           (application, 'co_borrower', 'អ្នករួមខ្ចី', null, null, null);
  insert into public.loan_application_form_collateral(application_id, item_number, asset_type, registration_number)
    values (application, 1, 'ប័ណ្ណកម្មសិទ្ធិដី', '0001');
  insert into public.loan_application_form_collateral(application_id, item_number)
    values (application, 2);
  delete from public.loan_application_form_collateral
    where application_id = application and item_number = 2;

  if not exists (
    select 1 from public.loan_application_form_people
    where application_id = application and party_role = 'borrower'
      and national_id = '001234567' and remaining_income_khr = 750000
  ) then
    raise exception 'Owner could not read the saved identity and calculated income';
  end if;
  update public.loan_application_forms
    set requested_amount_in_words = 'មួយលានរៀល' where application_id = application;
  if not found then raise exception 'Owner could not edit the draft'; end if;
  if not exists (
    select 1 from public.loan_application_customer_details
    where application_id = application and borrower_national_id = '001234567'
      and co_borrower_name = 'អ្នករួមខ្ចី' and current_commune = 'ទឹកថ្លា'
      and borrower_remaining_income_khr = 750000
      and requested_amount_in_words = 'មួយលានរៀល'
  ) then
    raise exception 'Customer detail view did not show the saved form fields';
  end if;

  begin
    update public.loan_application_forms set application_id = second_application
      where application_id = application;
    raise exception 'Owner could move the form to a different draft';
  exception when check_violation then null;
  end;
  begin
    insert into public.loan_application_form_collateral(application_id, item_number)
      values (application, 3);
    raise exception 'A third collateral entry was accepted';
  exception when check_violation then null;
  end;

  foreach staff_id in array array[other_staff, manager] loop
    perform set_config('request.jwt.claim.sub', staff_id::text, true);
    if exists (select 1 from public.loan_application_forms where application_id = application)
      or exists (select 1 from public.loan_application_form_people where application_id = application)
      or exists (select 1 from public.loan_application_form_collateral where application_id = application)
      or exists (select 1 from public.loan_application_customer_details where application_id = application) then
      raise exception 'Unassigned staff could read the paper form';
    end if;
    begin
      insert into public.loan_application_forms(application_id) values (second_application);
      raise exception 'Unassigned staff could write a paper form';
    exception when insufficient_privilege then null;
    end;
  end loop;

  perform set_config('request.jwt.claim.sub', owner::text, true);
  perform public.submit_loan_application(application);
  if not exists (select 1 from public.loan_application_forms where application_id = application) then
    raise exception 'Owner could not read their submitted form';
  end if;
  update public.loan_application_forms set loan_purpose = 'Changed' where application_id = application;
  if found then raise exception 'Owner changed a submitted form'; end if;
  delete from public.loan_application_form_collateral where application_id = application;
  if found then raise exception 'Owner removed collateral after submission'; end if;
  begin
    insert into public.loan_application_form_people(application_id, party_role)
      values (application, 'guarantor_or_witness');
    raise exception 'Owner added a party after submission';
  exception when insufficient_privilege then null;
  end;

  if to_regprocedure('public.request_loan_application_changes(uuid,text)') is not null then
    perform set_config('request.jwt.claim.sub', manager::text, true);
    perform public.request_loan_application_changes(application, 'Confirm loan purpose');
    perform set_config('request.jwt.claim.sub', owner::text, true);
    update public.loan_application_forms set loan_purpose = 'ទិញសម្ភារៈធ្វើការ'
      where application_id = application;
    if not found then raise exception 'Owner could not edit a returned application'; end if;
  end if;
end;
$$;

reset role;
do $$
begin
  if not exists (select 1 from public.loan_application_customer_details
    where borrower_national_id = '001234567') then
    raise exception 'Database owner could not inspect the form';
  end if;
end;
$$;

update public.staff_profiles set is_active = false
where id = 'e9000000-0000-0000-0000-000000000001';

set local role authenticated;
set local "request.jwt.claim.sub" = 'e9000000-0000-0000-0000-000000000001';
do $$
begin
  if exists (select 1 from public.loan_application_forms)
    or exists (select 1 from public.loan_application_form_people)
    or exists (select 1 from public.loan_application_form_collateral)
    or exists (select 1 from public.loan_application_customer_details) then
    raise exception 'Inactive staff could still read their application form';
  end if;
end;
$$;

reset role;
set local role anon;
do $$
begin
  if has_table_privilege(current_user, 'public.loan_application_forms', 'select')
    or has_table_privilege(current_user, 'public.loan_application_form_people', 'select')
    or has_table_privilege(current_user, 'public.loan_application_form_collateral', 'select')
    or has_table_privilege(current_user, 'public.loan_application_customer_details', 'select') then
    raise exception 'Anonymous users were granted access to paper form tables';
  end if;
end;
$$;

select 'ok 1 - paper form data is linked, constrained and visible only to active assigned staff';
rollback;
