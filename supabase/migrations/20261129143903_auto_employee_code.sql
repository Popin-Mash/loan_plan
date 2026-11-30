-- The employee-code format permits a 16-digit suffix after EMP-.
create sequence private.employee_code_seq maxvalue 9999999999999999;
revoke all on sequence private.employee_code_seq from public, anon, authenticated;
grant usage on sequence private.employee_code_seq to service_role;

alter table public.staff_profiles alter column employee_code set default (
  'EMP-' || to_char(nextval('private.employee_code_seq'), 'FM9999999999999000')
);

-- Start after previously assigned numeric codes. Keep all existing IDs intact.
select setval(
  'private.employee_code_seq',
  greatest(coalesce(max(substring(employee_code from 5)::bigint), 0), 1),
  coalesce(max(substring(employee_code from 5)::bigint), 0) > 0
)
from public.staff_profiles
where employee_code ~ '^EMP-[0-9]+$';

comment on column public.staff_profiles.employee_code is
  'Human-readable employee ID, automatically assigned to new staff profiles.';
