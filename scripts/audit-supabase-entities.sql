-- Run in Supabase SQL Editor to check the Loan Plan schema before cleanup.
-- This query only reports metadata. The removed Flutter row classes had
-- active Supabase counterparts, so no database objects are dropped.
-- Read counts and estimated rows are supporting evidence, not proof of use.
-- Function matches are source-text checks. Review Edge Functions and other
-- clients separately because PostgreSQL cannot list their references.

with inventory (object_name, repository_use) as (
  values
    ('customers', 'Customer registration, history, photos and loan ownership'),
    ('staff_profiles', 'Sign-in, roles and employee management'),
    ('loan_products', 'Loan terms, schedules and application validation'),
    ('loan_applications', 'Application drafts, submission and review'),
    ('loans', 'Disbursement, loan history and collections'),
    ('loan_installments', 'Saved repayment schedules and payment balances'),
    ('loan_payments', 'Receipts, payment history and collections totals'),
    ('loan_payment_allocations', 'Database payment allocation and reporting'),
    ('staff_audit_events', 'Application, payment and employee audit history'),
    ('loan_application_forms', 'Supplemental application form details'),
    ('loan_application_form_people', 'Borrower and co-borrower details'),
    ('loan_application_form_collateral', 'Collateral recorded on the application'),
    ('loan_application_customer_details', 'Customer information view for the Khmer application form')
),
relations as (
  select i.*, to_regclass(format('public.%I', i.object_name)) as relation_id
  from inventory i
)
select
  'public.' || r.object_name as database_object,
  case when r.relation_id is null then 'missing from this database' else 'keep' end as recommendation,
  r.repository_use,
  s.n_live_tup as estimated_rows,
  s.seq_scan + coalesce(s.idx_scan, 0) as recorded_scans,
  array(
    select distinct c.conrelid::regclass::text
    from pg_catalog.pg_constraint c
    where c.contype = 'f' and c.confrelid = r.relation_id
    order by 1
  ) as referenced_by_tables,
  array(
    select distinct v.ev_class::regclass::text
    from pg_catalog.pg_depend d
    join pg_catalog.pg_rewrite v on v.oid = d.objid
    where d.classid = 'pg_catalog.pg_rewrite'::regclass
      and d.refclassid = 'pg_catalog.pg_class'::regclass
      and d.refobjid = r.relation_id
      and v.ev_class <> r.relation_id
    order by 1
  ) as referenced_by_views,
  array(
    select format('%I.%I(%s)', n.nspname, p.proname, pg_get_function_identity_arguments(p.oid))
    from pg_catalog.pg_proc p
    join pg_catalog.pg_namespace n on n.oid = p.pronamespace
    where r.relation_id is not null
      and n.nspname in ('public', 'private')
      and p.prokind in ('f', 'p')
      and p.prosrc ~* ('\m' || r.object_name || '\M')
    order by 1
  ) as functions_mentioning_object
from relations r
left join pg_catalog.pg_stat_user_tables s on s.relid = r.relation_id
order by r.object_name;
