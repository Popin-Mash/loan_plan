alter type public.application_status add value if not exists 'changes_requested';

alter table public.staff_audit_events
  drop constraint if exists staff_audit_events_action_check,
  add constraint staff_audit_events_action_check check (action in (
    'submit_application', 'approve_application', 'reject_application',
    'request_application_changes', 'disburse_loan', 'record_payment',
    'create_employee', 'update_employee', 'delete_employee', 'deactivate_employee'
  ));

create function public.request_loan_application_changes(
  p_application_id uuid, p_reason text
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  reviewer uuid := (select auth.uid());
  reason text := nullif(trim(p_reason), '');
begin
  if reviewer is null or private.current_staff_role() is distinct from 'manager' then
    raise exception 'Manager role required' using errcode = '42501';
  end if;
  if reason is null or length(reason) > 1000 then
    raise exception 'A reason of 1 to 1000 characters is required';
  end if;

  update public.loan_applications
  set status = 'changes_requested', rejection_reason = reason,
      reviewed_by = reviewer, reviewed_at = now(), updated_at = now()
  where id = p_application_id and status in ('submitted', 'under_review');
  if not found then
    raise exception 'Only submitted applications can be returned for changes';
  end if;

  insert into public.staff_audit_events(staff_id, action, entity_type, entity_id, details)
  values (reviewer, 'request_application_changes', 'loan_application',
    p_application_id, jsonb_build_object('reason', reason));
end;
$$;

create function public.revise_loan_application(
  p_application_id uuid, p_product_id uuid, p_principal numeric,
  p_term integer, p_periodic_rate_percent numeric, p_submit boolean
) returns public.loan_applications
language plpgsql security definer set search_path = ''
as $$
declare
  officer uuid := (select auth.uid());
  result public.loan_applications;
begin
  if officer is null or not private.current_staff_active() then
    raise exception 'Active staff profile required' using errcode = '42501';
  end if;
  if p_principal is null or p_principal <= 0 or p_principal >= 1e16
    or p_principal <> trunc(p_principal) or p_submit is null
    or p_periodic_rate_percent is null or p_periodic_rate_percent < 0
    or p_periodic_rate_percent > 999.999999
    or p_periodic_rate_percent <> round(p_periodic_rate_percent, 6) then
    raise exception 'Invalid principal or periodic interest rate';
  end if;

  update public.loan_applications
  set product_id = p_product_id, requested_principal = p_principal,
      term = p_term, periodic_rate_percent = p_periodic_rate_percent,
      status = case when p_submit then 'submitted'::public.application_status else status end,
      submitted_at = case when p_submit then now() else submitted_at end,
      reviewed_at = case when p_submit then null else reviewed_at end,
      reviewed_by = case when p_submit then null else reviewed_by end,
      rejection_reason = case when p_submit then null else rejection_reason end,
      updated_at = now()
  where id = p_application_id and officer_id = officer and currency = 'KHR'
    and status in ('draft', 'changes_requested')
  returning * into result;
  if not found then
    raise exception 'Application is not editable by this staff member' using errcode = '42501';
  end if;

  if p_submit then
    insert into public.staff_audit_events(staff_id, action, entity_type, entity_id)
    values (officer, 'submit_application', 'loan_application', p_application_id);
  end if;
  return result;
end;
$$;

revoke all on function public.request_loan_application_changes(uuid, text) from public, anon;
revoke all on function public.revise_loan_application(uuid, uuid, numeric, integer, numeric, boolean) from public, anon;
grant execute on function public.request_loan_application_changes(uuid, text) to authenticated;
grant execute on function public.revise_loan_application(uuid, uuid, numeric, integer, numeric, boolean) to authenticated;
