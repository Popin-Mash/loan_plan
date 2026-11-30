-- Complete employee profiles used by the manager registration form.
-- Columns are nullable so existing staff accounts remain valid; new and edited
-- profiles are validated by the manager-only Edge Function.

alter table public.staff_profiles
  add column employee_code text,
  add column phone text,
  add column gender text,
  add column date_of_birth date,
  add column national_id text,
  add column current_address text,
  add column job_title text,
  add column start_date date,
  add column notes text;

alter table public.staff_profiles
  add constraint staff_profiles_employee_code_format check (
    employee_code is null or employee_code ~ '^[A-Z0-9][A-Z0-9_-]{1,19}$'
  ),
  add constraint staff_profiles_phone_format check (
    phone is null or (
      length(phone) <= 32
      and length(regexp_replace(phone, '[^0-9]', '', 'g')) >= 8
    )
  ),
  add constraint staff_profiles_gender_check check (
    gender is null or gender in ('female', 'male', 'other')
  ),
  add constraint staff_profiles_birth_date_check check (
    date_of_birth is null or date_of_birth <= current_date - interval '16 years'
  ),
  add constraint staff_profiles_start_date_check check (
    start_date is null or start_date <= current_date + interval '1 year'
  ),
  add constraint staff_profiles_national_id_length check (
    national_id is null or length(national_id) <= 50
  ),
  add constraint staff_profiles_address_length check (
    current_address is null or length(current_address) between 4 and 300
  ),
  add constraint staff_profiles_job_title_length check (
    job_title is null or length(job_title) between 2 and 100
  ),
  add constraint staff_profiles_notes_length check (
    notes is null or length(notes) <= 500
  );

create unique index staff_profiles_employee_code_unique
  on public.staff_profiles (employee_code)
  where employee_code is not null;

create unique index staff_profiles_national_id_unique
  on public.staff_profiles (national_id)
  where national_id is not null;

comment on column public.staff_profiles.employee_code is
  'Manager-assigned human-readable employee identifier.';
comment on column public.staff_profiles.notes is
  'Internal onboarding or assignment notes visible to managers.';
