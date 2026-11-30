-- Private profile avatars for employees and customer photo maintenance.

alter table public.staff_profiles
  add column avatar_path text;

alter table public.staff_profiles
  add constraint staff_profiles_avatar_path_format check (
    avatar_path is null
    or avatar_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|jpeg|png|webp)$'
  );

insert into storage.buckets(
  id, name, public, file_size_limit, allowed_mime_types
)
values (
  'staff-avatars', 'staff-avatars', false, 5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy staff_avatars_read on storage.objects
for select to authenticated using (
  bucket_id = 'staff-avatars'
  and (select private.current_staff_active())
  and (
    (storage.foldername(name))[1] = (select auth.uid())::text
    or (select private.current_staff_role()) = 'manager'
  )
);

create policy staff_avatars_insert on storage.objects
for insert to authenticated with check (
  bucket_id = 'staff-avatars'
  and owner_id = (select auth.uid())::text
  and (select private.current_staff_role()) = 'manager'
  and exists (
    select 1 from public.staff_profiles
    where id::text = (storage.foldername(name))[1]
  )
);

create policy staff_avatars_update on storage.objects
for update to authenticated using (
  bucket_id = 'staff-avatars'
  and owner_id = (select auth.uid())::text
  and (select private.current_staff_role()) = 'manager'
) with check (
  bucket_id = 'staff-avatars'
  and owner_id = (select auth.uid())::text
  and (select private.current_staff_role()) = 'manager'
);

create policy staff_avatars_delete on storage.objects
for delete to authenticated using (
  bucket_id = 'staff-avatars'
  and owner_id = (select auth.uid())::text
  and (select private.current_staff_role()) = 'manager'
);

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
  where id = p_staff_id;
  if not found then
    raise exception 'Employee was not found';
  end if;

  if p_avatar_path is not null and not exists (
    select 1 from storage.objects
    where bucket_id = 'staff-avatars'
      and name = p_avatar_path
      and owner_id = (select auth.uid())::text
      and (storage.foldername(name))[1] = p_staff_id::text
  ) then
    raise exception 'Employee photo must be uploaded by the current manager'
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

revoke all on function public.set_staff_avatar(uuid, text)
from public, anon;
grant execute on function public.set_staff_avatar(uuid, text)
to authenticated;

-- Existing customer objects can be replaced or removed by their assigned
-- officer. Read access continues to follow customer row visibility.
create policy customer_faces_delete on storage.objects
for delete to authenticated using (
  bucket_id = 'customer-faces'
  and exists (
    select 1 from public.customers
    where customers.id::text = (storage.foldername(name))[1]
      and customers.officer_id = (select auth.uid())
  )
);

comment on column public.staff_profiles.avatar_path is
  'Private storage object path for the employee profile avatar.';
