-- Save the supplemental rows under the caller's existing RLS policies.
create function private.save_loan_application_form(p_application_id uuid, p_form jsonb)
returns void
language plpgsql security invoker set search_path = ''
as $$
declare
  form_row public.loan_application_forms;
  person_row public.loan_application_form_people;
  collateral_row public.loan_application_form_collateral;
begin
  if not private.can_access_loan_form(p_application_id, true) then
    raise exception 'Application form is not editable by this staff member' using errcode = '42501';
  end if;
  if jsonb_typeof(p_form->'form') is distinct from 'object'
    or jsonb_typeof(p_form->'people') is distinct from 'array'
    or jsonb_typeof(p_form->'collateral') is distinct from 'array' then
    raise exception 'Invalid loan application form' using errcode = '22023';
  end if;

  form_row := jsonb_populate_record(null::public.loan_application_forms, p_form->'form');
  insert into public.loan_application_forms (
    application_id, form_date, paper_code,
    current_address_text, current_group, current_village, current_commune,
    current_district, current_province, requested_amount_in_words, requested_duration_text,
    loan_purpose, agreement_amount_khr, agreement_amount_in_words, agreement_rate_percent,
    agreement_duration_text, administration_fee_khr, service_payment_schedule,
    collateral_payment_schedule, general_terms, special_terms, agreement_date, prepared_date
  ) values (
    p_application_id, coalesce(form_row.form_date, (now() at time zone 'Asia/Phnom_Penh')::date),
    form_row.paper_code, form_row.current_address_text, form_row.current_group,
    form_row.current_village, form_row.current_commune, form_row.current_district,
    form_row.current_province, form_row.requested_amount_in_words, form_row.requested_duration_text,
    form_row.loan_purpose, form_row.agreement_amount_khr, form_row.agreement_amount_in_words,
    form_row.agreement_rate_percent, form_row.agreement_duration_text, form_row.administration_fee_khr,
    form_row.service_payment_schedule, form_row.collateral_payment_schedule,
    form_row.general_terms, form_row.special_terms, form_row.agreement_date, form_row.prepared_date
  )
  on conflict (application_id) do update set (
    form_date, paper_code, current_address_text, current_group, current_village,
    current_commune, current_district, current_province, requested_amount_in_words,
    requested_duration_text, loan_purpose, agreement_amount_khr, agreement_amount_in_words,
    agreement_rate_percent, agreement_duration_text, administration_fee_khr,
    service_payment_schedule, collateral_payment_schedule, general_terms, special_terms,
    agreement_date, prepared_date
  ) = (
    excluded.form_date, excluded.paper_code, excluded.current_address_text, excluded.current_group,
    excluded.current_village, excluded.current_commune, excluded.current_district,
    excluded.current_province, excluded.requested_amount_in_words, excluded.requested_duration_text,
    excluded.loan_purpose, excluded.agreement_amount_khr, excluded.agreement_amount_in_words,
    excluded.agreement_rate_percent, excluded.agreement_duration_text, excluded.administration_fee_khr,
    excluded.service_payment_schedule, excluded.collateral_payment_schedule, excluded.general_terms,
    excluded.special_terms, excluded.agreement_date, excluded.prepared_date
  );

  for person_row in
    select * from jsonb_populate_recordset(null::public.loan_application_form_people, p_form->'people')
  loop
    insert into public.loan_application_form_people as person (
      application_id, party_role, full_name, gender, date_of_birth, national_id, phone,
      relationship_to_borrower, birth_place_text, birth_group, birth_village,
      birth_commune, birth_district, birth_province, occupation, income_khr, expenses_khr
    ) values (
      p_application_id, person_row.party_role, person_row.full_name, person_row.gender,
      person_row.date_of_birth, person_row.national_id, person_row.phone,
      person_row.relationship_to_borrower, person_row.birth_place_text, person_row.birth_group,
      person_row.birth_village, person_row.birth_commune, person_row.birth_district,
      person_row.birth_province, person_row.occupation, person_row.income_khr, person_row.expenses_khr
    )
    on conflict (application_id, party_role) do update set (
      full_name, gender, date_of_birth, national_id, phone, relationship_to_borrower,
      birth_place_text, birth_group, birth_village, birth_commune, birth_district,
      birth_province, occupation, income_khr, expenses_khr
    ) = (
      excluded.full_name, excluded.gender, excluded.date_of_birth, excluded.national_id,
      coalesce(excluded.phone, person.phone), excluded.relationship_to_borrower,
      coalesce(excluded.birth_place_text, person.birth_place_text), excluded.birth_group,
      excluded.birth_village, excluded.birth_commune, excluded.birth_district,
      excluded.birth_province, excluded.occupation, excluded.income_khr, excluded.expenses_khr
    );
  end loop;

  for collateral_row in
    select * from jsonb_populate_recordset(null::public.loan_application_form_collateral, p_form->'collateral')
  loop
    if collateral_row.asset_type is null and collateral_row.registration_number is null
       and collateral_row.registered_on is null then
      delete from public.loan_application_form_collateral
      where application_id = p_application_id and item_number = collateral_row.item_number;
    else
      insert into public.loan_application_form_collateral (
        application_id, item_number, asset_type, registration_number, registered_on
      ) values (
        p_application_id, collateral_row.item_number, collateral_row.asset_type,
        collateral_row.registration_number, collateral_row.registered_on
      )
      on conflict (application_id, item_number) do update set (
        asset_type, registration_number, registered_on
      ) = (excluded.asset_type, excluded.registration_number, excluded.registered_on);
    end if;
  end loop;
end;
$$;

create function public.create_customer_application_with_form(
  p_customer_id uuid, p_create_customer boolean, p_product_id uuid,
  p_principal numeric, p_term integer, p_form jsonb,
  p_full_name text default null, p_gender text default null,
  p_date_of_birth date default null, p_place_of_birth text default null,
  p_address text default null, p_phone text default null,
  p_latitude numeric default null, p_longitude numeric default null,
  p_periodic_rate_percent numeric default null, p_submit boolean default false,
  p_face_photo_path text default null
) returns jsonb
language plpgsql security invoker set search_path = ''
as $$
declare
  created jsonb;
  application_id uuid;
begin
  created := public.create_customer_application(
    p_customer_id, p_create_customer, p_product_id, p_principal, p_term,
    p_full_name, p_gender, p_date_of_birth, p_place_of_birth, p_address, p_phone,
    p_latitude, p_longitude, p_periodic_rate_percent, false, p_face_photo_path
  );
  application_id := (created->>'application_id')::uuid;
  perform private.save_loan_application_form(application_id, p_form);
  if p_submit then
    perform public.submit_loan_application(application_id);
    created := created || jsonb_build_object('status', 'submitted');
  end if;
  return created;
end;
$$;

create function public.revise_loan_application_with_form(
  p_application_id uuid, p_product_id uuid, p_principal numeric,
  p_term integer, p_periodic_rate_percent numeric, p_submit boolean, p_form jsonb
) returns public.loan_applications
language plpgsql security invoker set search_path = ''
as $$
begin
  perform private.save_loan_application_form(p_application_id, p_form);
  return public.revise_loan_application(
    p_application_id, p_product_id, p_principal, p_term, p_periodic_rate_percent, p_submit
  );
end;
$$;

revoke all on function private.save_loan_application_form(uuid, jsonb) from public, anon;
grant execute on function private.save_loan_application_form(uuid, jsonb) to authenticated;

revoke all on function public.create_customer_application_with_form(
  uuid, boolean, uuid, numeric, integer, jsonb, text, text, date, text, text,
  text, numeric, numeric, numeric, boolean, text
) from public, anon;
grant execute on function public.create_customer_application_with_form(
  uuid, boolean, uuid, numeric, integer, jsonb, text, text, date, text, text,
  text, numeric, numeric, numeric, boolean, text
) to authenticated;

revoke all on function public.revise_loan_application_with_form(
  uuid, uuid, numeric, integer, numeric, boolean, jsonb
) from public, anon;
grant execute on function public.revise_loan_application_with_form(
  uuid, uuid, numeric, integer, numeric, boolean, jsonb
) to authenticated;
