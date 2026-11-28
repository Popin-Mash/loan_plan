begin;
select '1..1';

insert into auth.users(id, email) values
  ('e5000000-0000-0000-0000-000000000001', 'photo-officer@example.test'),
  ('e5000000-0000-0000-0000-000000000002', 'photo-manager@example.test');
insert into public.staff_profiles(id, full_name, role) values
  ('e5000000-0000-0000-0000-000000000001', 'Photo Officer', 'officer'),
  ('e5000000-0000-0000-0000-000000000002', 'Photo Manager', 'manager');
insert into public.loan_products(id, name, repayment_frequency, default_term, min_term, max_term, periodic_rate_percent)
values ('e5000000-0000-0000-0000-000000000003', 'Photo Test', 'daily', 5, 1, 10, 0.25);

set local role authenticated;
do $$
declare
  officer constant uuid := 'e5000000-0000-0000-0000-000000000001';
  manager constant uuid := 'e5000000-0000-0000-0000-000000000002';
  product constant uuid := 'e5000000-0000-0000-0000-000000000003';
  customer constant uuid := 'e5000000-0000-0000-0000-000000000004';
  photo_path constant text := customer::text || '/' || officer::text || '/test.jpg';
  application_id uuid;
begin
  perform set_config('request.jwt.claim.sub', officer::text, true);
  -- Simulate the metadata write made by Storage, inside a rolled-back fixture.
  insert into storage.objects(bucket_id, name, owner_id)
  values ('customer-faces', photo_path, officer::text);

  perform set_config('request.jwt.claim.sub', manager::text, true);
  if exists (select 1 from storage.objects where bucket_id = 'customer-faces' and name = photo_path) then
    raise exception 'Another staff member could read the staged photo';
  end if;
  begin
    perform public.create_customer_application(
      customer, true, product, 100000, 5, 'Photo Test', 'other',
      '1990-01-01', 'Phnom Penh', 'Phnom Penh', '000000000', 11, 104,
      p_face_photo_path => photo_path
    );
    raise exception 'Another staff member could attach the staged photo';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub', officer::text, true);
  application_id := (public.create_customer_application(
    customer, true, product, 100000, 5, 'Photo Test', 'other',
    '1990-01-01', 'Phnom Penh', 'Phnom Penh', '000000000', 11, 104,
    p_submit => true, p_face_photo_path => photo_path
  )->>'application_id')::uuid;

  if not exists (select 1 from public.customers where id = customer and face_photo_path = photo_path)
    or not exists (select 1 from public.loan_applications where id = application_id and status = 'submitted') then
    raise exception 'Expected the photo and submitted application to be linked to the customer';
  end if;

  perform set_config('request.jwt.claim.sub', manager::text, true);
  if not exists (select 1 from storage.objects where bucket_id = 'customer-faces' and name = photo_path) then
    raise exception 'Manager could not read the photo after the customer was registered';
  end if;
end $$;

select 'ok 1 - new customer photos are staged privately and linked when the application is saved';
rollback;
