-- Preserve the selected rate on new applications. A null rate on older
-- applications keeps their original product-default behavior.
alter table public.loan_applications
  add column periodic_rate_percent numeric,
  add constraint loan_applications_periodic_rate_valid check (
    periodic_rate_percent between 0 and 999.999999
    and periodic_rate_percent = round(periodic_rate_percent, 6)
  );

comment on column public.loan_applications.periodic_rate_percent is
  'Flat percentage per repayment period selected at application creation. Null denotes a legacy application inheriting its product rate.';

create or replace function private.validate_application()
returns trigger language plpgsql security invoker set search_path = '' as $$
declare product public.loan_products;
begin
  select * into product from public.loan_products where id = new.product_id and is_active;
  if product.id is null then raise exception 'Active loan product required'; end if;
  if new.term not between product.min_term and product.max_term then raise exception 'Term outside product limits'; end if;
  if new.currency = 'KHR' and new.requested_principal <> round(new.requested_principal, 0) then raise exception 'KHR must be a whole riel amount'; end if;
  if tg_op = 'INSERT' then
    new.periodic_rate_percent := coalesce(new.periodic_rate_percent, product.periodic_rate_percent);
  end if;
  return new;
end $$;

create or replace function public.disburse_loan(p_application_id uuid, p_disbursement_date date)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare app public.loan_applications; product public.loan_products; new_loan public.loans; n integer;
  regular_principal numeric; principal_part numeric; interest_part numeric; allocated numeric := 0; remaining numeric;
begin
  if private.current_staff_role() is distinct from 'manager' then raise exception 'Manager role required' using errcode = '42501'; end if;
  select * into app from public.loan_applications where id = p_application_id and branch_id = private.current_branch_id() for update;
  if app.id is null then raise exception 'Application not in manager scope' using errcode = '42501'; end if;
  if app.status <> 'approved' then raise exception 'Application must be approved'; end if;
  if p_disbursement_date > (now() at time zone 'Asia/Phnom_Penh')::date then raise exception 'Future disbursement is not allowed'; end if;
  if exists(select 1 from public.loans where application_id = app.id) then raise exception 'Application already disbursed' using errcode = '23505'; end if;
  select * into product from public.loan_products where id = app.product_id and is_active;
  if product.id is null or app.term not between product.min_term and product.max_term then raise exception 'Invalid product terms'; end if;
  if app.currency = 'KHR' and app.requested_principal <> round(app.requested_principal, 0) then raise exception 'KHR must be a whole riel amount'; end if;
  insert into public.loans(application_id, customer_id, officer_id, branch_id, product_id, product_name, repayment_frequency,
    currency, principal, term, periodic_rate_percent, interest_method, first_due_rule, weekend_policy, month_end_rule,
    allocation_order, disbursed_at, disbursed_by)
  values(app.id, app.customer_id, app.officer_id, app.branch_id, product.id, product.name, product.repayment_frequency,
    app.currency, app.requested_principal, app.term, coalesce(app.periodic_rate_percent, product.periodic_rate_percent),
    product.interest_method, product.first_due_rule, product.weekend_policy, product.month_end_rule, product.allocation_order,
    (p_disbursement_date::timestamp at time zone 'Asia/Phnom_Penh'), (select auth.uid())) returning * into new_loan;
  regular_principal := private.round_money(app.requested_principal / app.term, app.currency);
  interest_part := private.round_money(app.requested_principal * new_loan.periodic_rate_percent / 100, app.currency);
  remaining := app.requested_principal;
  for n in 1..app.term loop
    principal_part := case when n = app.term then private.round_money(app.requested_principal - allocated, app.currency) else least(regular_principal, private.round_money(app.requested_principal - allocated, app.currency)) end;
    allocated := private.round_money(allocated + principal_part, app.currency);
    remaining := private.round_money(remaining - principal_part, app.currency);
    insert into public.loan_installments(loan_id, installment_number, due_date, principal_due, interest_due, scheduled_remaining_principal)
      values(new_loan.id, n, private.schedule_due_date(p_disbursement_date, product.repayment_frequency, n), principal_part, interest_part, remaining);
  end loop;
  insert into public.staff_audit_events(staff_id, branch_id, action, entity_type, entity_id, details)
    values((select auth.uid()), new_loan.branch_id, 'disburse_loan', 'loan', new_loan.id,
      jsonb_build_object('principal', new_loan.principal, 'currency', new_loan.currency, 'periodic_rate_percent', new_loan.periodic_rate_percent));
  return jsonb_build_object('loan_id', new_loan.id, 'reference', new_loan.reference);
exception when unique_violation then raise exception 'Application already disbursed' using errcode = '23505';
end $$;
