-- Add missing foreign-key and hot-query indexes, keep customers.updated_at fresh,
-- allow any active manager to replace/delete staff avatars, and tighten direct
-- loan_applications insert RLS checks.

create index if not exists loans_customer_disbursed_idx
  on public.loans (customer_id, disbursed_at desc, id desc);

create index if not exists loan_applications_customer_idx
  on public.loan_applications (customer_id);

create index if not exists loan_applications_product_idx
  on public.loan_applications (product_id);

create index if not exists loan_applications_reviewed_by_idx
  on public.loan_applications (reviewed_by)
  where reviewed_by is not null;

create index if not exists loans_product_idx
  on public.loans (product_id);

create index if not exists loans_disbursed_by_idx
  on public.loans (disbursed_by);

create index if not exists loan_payments_recorded_by_idx
  on public.loan_payments (recorded_by);

create index if not exists loan_payments_date_idx
  on public.loan_payments (payment_date desc, id desc);

create index if not exists loan_installments_due_loan_idx
  on public.loan_installments (due_date, loan_id);

-- Keep customers.updated_at accurate on updates (e.g. avatar changes).
create or replace function private.touch_customer_updated_at()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.created_at := old.created_at;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists customers_touch_updated_at on public.customers;
create trigger customers_touch_updated_at
  before update on public.customers
  for each row execute function private.touch_customer_updated_at();

-- Multi-manager staff avatar management: allow any active manager to replace or
-- delete objects inside the staff-avatars bucket instead of only the original uploader.
drop policy if exists staff_avatars_update on storage.objects;
create policy staff_avatars_update on storage.objects
for update to authenticated using (
  bucket_id = 'staff-avatars'
  and (select private.current_staff_role()) = 'manager'
) with check (
  bucket_id = 'staff-avatars'
  and (select private.current_staff_role()) = 'manager'
  and exists (
    select 1 from public.staff_profiles
    where id::text = (storage.foldername(name))[1]
  )
);

drop policy if exists staff_avatars_delete on storage.objects;
create policy staff_avatars_delete on storage.objects
for delete to authenticated using (
  bucket_id = 'staff-avatars'
  and (select private.current_staff_role()) = 'manager'
);

-- Align set_staff_avatar with multi-manager avatar management and lock the row
-- to prevent concurrent avatar updates from returning the same old_avatar_path.
create or replace function public.set_staff_avatar(
  p_staff_id uuid,
  p_avatar_path text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  old_path text;
begin
  if private.current_staff_role() is distinct from 'manager' then
    raise exception 'Manager role required' using errcode = '42501';
  end if;

  select avatar_path into old_path
  from public.staff_profiles
  where id = p_staff_id
  for update;
  if not found then
    raise exception 'Employee was not found';
  end if;

  if p_avatar_path is not null and not exists (
    select 1 from storage.objects
    where bucket_id = 'staff-avatars'
      and name = p_avatar_path
      and (storage.foldername(name))[1] = p_staff_id::text
  ) then
    raise exception 'Employee photo was not found in storage'
      using errcode = '42501';
  end if;

  update public.staff_profiles
  set avatar_path = p_avatar_path
  where id = p_staff_id;

  return jsonb_build_object(
    'staff_id', p_staff_id,
    'avatar_path', p_avatar_path,
    'old_avatar_path', old_path
  );
end;
$$;

-- Prevent direct loan_applications inserts from smuggling review metadata while
-- preserving active-staff and customer-visibility ownership checks.
drop policy if exists applications_insert_own on public.loan_applications;
create policy applications_insert_own on public.loan_applications
for insert to authenticated with check (
  (select private.current_staff_active())
  and officer_id = (select auth.uid())
  and status in ('draft', 'submitted')
  and reviewed_by is null
  and reviewed_at is null
  and rejection_reason is null
  and exists (
    select 1 from public.customers
    where customers.id = loan_applications.customer_id
  )
);
