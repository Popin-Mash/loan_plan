-- Supplement the core workflow with fields from the Khmer paper form.
-- loan_applications remains the source of the request, status and approval.
create table public.loan_application_forms (
  application_id uuid primary key references public.loan_applications(id) on delete cascade,
  form_date date not null default ((now() at time zone 'Asia/Phnom_Penh')::date),
  paper_code text,
  current_address_text text,
  current_group text,
  current_village text,
  current_commune text,
  current_district text,
  current_province text,
  requested_amount_in_words text,
  requested_duration_text text,
  loan_purpose text,
  agreement_amount_khr bigint check (agreement_amount_khr > 0),
  agreement_amount_in_words text,
  agreement_rate_percent numeric(9,6) check (agreement_rate_percent between 0 and 999.999999),
  agreement_duration_text text,
  administration_fee_khr bigint check (administration_fee_khr >= 0),
  service_payment_schedule text,
  collateral_payment_schedule text,
  general_terms text,
  special_terms text,
  agreement_date date,
  prepared_date date,
  location_sketch_path text,
  signed_form_path text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.loan_application_form_people (
  application_id uuid not null references public.loan_application_forms(application_id) on delete cascade,
  party_role text not null check (party_role in ('borrower', 'co_borrower', 'guarantor_or_witness')),
  full_name text,
  gender text check (gender in ('female', 'male', 'other')),
  date_of_birth date,
  national_id text,
  phone text,
  relationship_to_borrower text,
  birth_place_text text,
  birth_group text,
  birth_village text,
  birth_commune text,
  birth_district text,
  birth_province text,
  occupation text,
  income_khr bigint check (income_khr between 0 and 9999999999999999),
  expenses_khr bigint check (expenses_khr between 0 and 9999999999999999),
  remaining_income_khr bigint generated always as (income_khr - expenses_khr) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (application_id, party_role)
);

create table public.loan_application_form_collateral (
  application_id uuid not null references public.loan_application_forms(application_id) on delete cascade,
  item_number smallint not null check (item_number between 1 and 2),
  asset_type text,
  registration_number text,
  registered_on date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (application_id, item_number)
);

comment on table public.loan_application_form_people is
  'Identity and income as recorded on the application. The borrower role is a snapshot of the linked customer.';
comment on column public.loan_application_forms.location_sketch_path is
  'Object key in private Storage, when configured. Do not store a public or signed URL.';
comment on column public.loan_application_forms.signed_form_path is
  'Object key for the signed form in private Storage, when configured. Signature and thumbprint images are not individual database fields.';

-- The primary keys start with application_id, which indexes the foreign keys.
-- The invoker function uses the existing loan_applications RLS and further
-- restricts sensitive paper-form data to the assigned, active staff member.
create function private.can_access_loan_form(p_application_id uuid, p_edit boolean)
returns boolean
language sql stable security invoker set search_path = ''
as $$
  select exists (
    select 1
    from public.loan_applications a
    where a.id = p_application_id
      and a.officer_id = (select auth.uid())
      and (select private.current_staff_active())
      -- Older projects do not have the changes_requested enum label yet.
      and (not p_edit or a.status::text in ('draft', 'changes_requested'))
  );
$$;

revoke all on function private.can_access_loan_form(uuid, boolean) from public, anon;
grant execute on function private.can_access_loan_form(uuid, boolean) to authenticated;

create function private.touch_loan_form_row()
returns trigger
language plpgsql security invoker set search_path = ''
as $$
begin
  if new.application_id is distinct from old.application_id then
    raise exception 'A form row cannot be moved to another application'
      using errcode = '23514';
  end if;
  new.created_at := old.created_at;
  new.updated_at := now();
  return new;
end;
$$;

revoke all on function private.touch_loan_form_row() from public, anon, authenticated;

do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'loan_application_forms',
    'loan_application_form_people',
    'loan_application_form_collateral'
  ] loop
    execute format('alter table public.%I enable row level security', table_name);
    execute format('revoke all on table public.%I from public, anon, authenticated', table_name);
    execute format('grant select, insert, update, delete on table public.%I to authenticated', table_name);
    execute format(
      'create policy owner_read on public.%I for select to authenticated
       using (private.can_access_loan_form(application_id, false))',
      table_name
    );
    execute format(
      'create policy owner_insert_draft on public.%I for insert to authenticated
       with check (private.can_access_loan_form(application_id, true))',
      table_name
    );
    execute format(
      'create policy owner_update_draft on public.%I for update to authenticated
       using (private.can_access_loan_form(application_id, true))
       with check (private.can_access_loan_form(application_id, true))',
      table_name
    );
    execute format(
      'create policy owner_delete_draft on public.%I for delete to authenticated
       using (private.can_access_loan_form(application_id, true))',
      table_name
    );
    execute format(
      'create trigger touch_loan_form_row before update on public.%I
       for each row execute function private.touch_loan_form_row()',
      table_name
    );
  end loop;
end;
$$;

-- One row per application, in the order of the paper form's borrower block.
-- Older applications without supplementary rows still show their customer data.
create view public.loan_application_customer_details
with (security_invoker = true)
as
select
  a.id as application_id,
  a.customer_id,
  a.reference as application_reference,
  a.status,
  coalesce(f.form_date, (a.created_at at time zone 'Asia/Phnom_Penh')::date) as form_date,
  coalesce(f.paper_code, a.reference) as paper_code,
  coalesce(b.full_name, c.full_name) as borrower_name,
  coalesce(b.gender, c.gender) as borrower_gender,
  coalesce(b.date_of_birth, c.date_of_birth) as borrower_date_of_birth,
  b.national_id as borrower_national_id,
  coalesce(b.phone, c.phone) as borrower_phone,
  coalesce(b.birth_place_text, c.place_of_birth) as borrower_birth_place,
  b.birth_group as borrower_birth_group,
  b.birth_village as borrower_birth_village,
  b.birth_commune as borrower_birth_commune,
  b.birth_district as borrower_birth_district,
  b.birth_province as borrower_birth_province,
  co.full_name as co_borrower_name,
  co.gender as co_borrower_gender,
  co.date_of_birth as co_borrower_date_of_birth,
  co.national_id as co_borrower_national_id,
  co.relationship_to_borrower as co_borrower_relationship,
  co.birth_place_text as co_borrower_birth_place,
  co.birth_group as co_borrower_birth_group,
  co.birth_village as co_borrower_birth_village,
  co.birth_commune as co_borrower_birth_commune,
  co.birth_district as co_borrower_birth_district,
  co.birth_province as co_borrower_birth_province,
  coalesce(f.current_address_text, c.current_address) as current_address,
  f.current_group,
  f.current_village,
  f.current_commune,
  f.current_district,
  f.current_province,
  b.occupation as borrower_occupation,
  b.income_khr as borrower_income_khr,
  b.expenses_khr as borrower_expenses_khr,
  b.remaining_income_khr as borrower_remaining_income_khr,
  co.occupation as co_borrower_occupation,
  co.income_khr as co_borrower_income_khr,
  co.expenses_khr as co_borrower_expenses_khr,
  co.remaining_income_khr as co_borrower_remaining_income_khr,
  a.requested_principal as requested_amount,
  a.currency,
  f.requested_amount_in_words,
  a.term as requested_installment_count,
  f.requested_duration_text,
  f.loan_purpose
from public.loan_applications a
join public.customers c on c.id = a.customer_id
left join public.loan_application_forms f on f.application_id = a.id
left join public.loan_application_form_people b
  on b.application_id = f.application_id and b.party_role = 'borrower'
left join public.loan_application_form_people co
  on co.application_id = f.application_id and co.party_role = 'co_borrower'
where not (select pg_catalog.row_security_active('public.loan_applications'::regclass))
   or ((select private.current_staff_active()) and a.officer_id = (select auth.uid()));

revoke all on public.loan_application_customer_details
  from public, anon, authenticated, service_role;
grant select on public.loan_application_customer_details to authenticated;

comment on view public.loan_application_customer_details is
  'Borrower block of the Khmer paper form, one row per application. Enter supplemental fields in the linked form and people tables.';
