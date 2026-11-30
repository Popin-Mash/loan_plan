begin;
create extension if not exists pgtap with schema extensions;
select plan(34);

select has_table('public'::name, 'staff_profiles'::name);
select has_table('public'::name, 'customers'::name);
select has_table('public'::name, 'loan_products'::name);
select has_table('public'::name, 'loan_applications'::name);
select has_table('public'::name, 'loans'::name);
select has_table('public'::name, 'loan_installments'::name);
select has_table('public'::name, 'loan_payments'::name);
select has_table('public'::name, 'loan_payment_allocations'::name);
select has_column('public', 'staff_profiles', 'email', 'staff_profiles has email');
select has_column('public', 'staff_profiles', 'updated_at', 'staff_profiles has updated_at');
select has_column('public', 'staff_profiles', 'employee_code', 'staff profile has employee code');
select has_column('public', 'staff_profiles', 'phone', 'staff profile has phone');
select has_column('public', 'staff_profiles', 'gender', 'staff profile has gender');
select has_column('public', 'staff_profiles', 'date_of_birth', 'staff profile has birth date');
select has_column('public', 'staff_profiles', 'national_id', 'staff profile has national ID');
select has_column('public', 'staff_profiles', 'current_address', 'staff profile has address');
select has_column('public', 'staff_profiles', 'job_title', 'staff profile has job title');
select has_column('public', 'staff_profiles', 'start_date', 'staff profile has start date');
select has_column('public', 'staff_profiles', 'notes', 'staff profile has notes');
select has_column('public', 'staff_profiles', 'avatar_path', 'staff profile has avatar path');
select ok(
  exists(select 1 from pg_constraint where conname = 'loan_applications_khr_only'),
  'new loan applications are constrained to KHR'
);

select has_function('public', 'disburse_loan', array['uuid', 'date']);
select has_function('public', 'record_loan_payment', array['uuid', 'numeric', 'date', 'uuid', 'text']);
select has_function('public', 'portfolio_dashboard', array['date', 'date', 'repayment_frequency', 'loan_currency']);
select has_function('public', 'set_staff_avatar', array['uuid', 'text']);

select is(private.schedule_due_date('2026-11-27', 'daily', 1), '2026-11-30'::date, 'Saturday daily due moves to Monday');
select is(private.schedule_due_date('2026-11-27', 'weekly', 1), '2026-12-04'::date, 'weekly due advances seven days');
select is(private.schedule_due_date('2026-01-31', 'monthly', 1), '2026-03-02'::date, 'month-end is preserved then weekend-adjusted');
select is(private.schedule_due_date('2026-01-31', 'monthly', 2), '2026-03-31'::date, 'second month-end remains March 31');
select is(private.round_money(10.125, 'USD'), 10.13::numeric, 'USD rounds to cents');
select is(private.round_money(10.6, 'KHR'), 11::numeric, 'KHR rounds to whole riel');

select ok((select relrowsecurity from pg_class where oid = 'public.customers'::regclass), 'customers RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.loan_payments'::regclass), 'payments RLS enabled');
select ok((select count(*) = 4 from pg_constraint where contype = 'f' and conrelid in ('public.loan_payments'::regclass, 'public.loan_payment_allocations'::regclass)), 'payment and allocation foreign keys exist');

select * from finish();
rollback;
