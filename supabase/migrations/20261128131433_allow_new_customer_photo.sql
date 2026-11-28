-- A new customer's photo is uploaded before the customer/application RPC.
-- Allow that upload only in the authenticated staff member's own staging path.
create function private.can_stage_customer_face(object_name text)
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when split_part(object_name, '/', 1) ~
      '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    then (select private.current_staff_active())
      and cardinality(storage.foldername(object_name)) = 2
      and split_part(object_name, '/', 2) = (select auth.uid())::text
      and not exists (
        select 1 from public.customers
        where id = split_part(object_name, '/', 1)::uuid
      )
    else false
  end;
$$;

revoke execute on function private.can_stage_customer_face(text) from public, anon;
grant execute on function private.can_stage_customer_face(text) to authenticated;

create policy customer_faces_stage_insert on storage.objects
for insert to authenticated with check (
  bucket_id = 'customer-faces'
  and owner_id = (select auth.uid())::text
  and private.can_stage_customer_face(name)
);

create policy customer_faces_stage_read on storage.objects
for select to authenticated using (
  bucket_id = 'customer-faces'
  and owner_id = (select auth.uid())::text
  and private.can_stage_customer_face(name)
);

create policy customer_faces_stage_delete on storage.objects
for delete to authenticated using (
  bucket_id = 'customer-faces'
  and owner_id = (select auth.uid())::text
  and private.can_stage_customer_face(name)
);

create function private.validate_customer_face_path()
returns trigger language plpgsql security invoker set search_path = '' as $$
begin
  if new.face_photo_path is null then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if new.face_photo_path is not distinct from old.face_photo_path then
      return new;
    end if;
  end if;
  if not exists (
    select 1 from storage.objects
    where bucket_id = 'customer-faces'
      and name = new.face_photo_path
      and split_part(name, '/', 1) = new.id::text
      and owner_id = (select auth.uid())::text
  ) then
    raise exception 'Customer photo must be uploaded by the current staff account for this customer'
      using errcode = '42501';
  end if;
  return new;
end $$;

revoke execute on function private.validate_customer_face_path() from public, anon, authenticated;

create trigger customers_validate_face_path
before insert or update of face_photo_path on public.customers
for each row execute function private.validate_customer_face_path();
