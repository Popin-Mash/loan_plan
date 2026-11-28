# Repayment rules

These are the demo and production defaults. The authoritative implementation is
`private.schedule_due_date`, `private.round_money`, and `public.disburse_loan` in
the Supabase migration. `ScheduleEngine` mirrors them only for offline preview.

- Interest method: flat interest on original approved principal.
- Rate period: each application starts with the product's default rate. Staff
  can enter a different rate, including 0%. The saved percentage applies once
  per installment period (daily, weekly, or monthly) to the original principal.
- First due date: one complete frequency period after the disbursement business
  date.
- Weekend policy: Saturday and Sunday due dates move forward to Monday. This can
  produce multiple daily installments due on the same Monday.
- Month-end: a loan disbursed on the final calendar day remains anchored to each
  target month's final day, before weekend adjustment. Other dates clamp to the
  target month's last valid day.
- Principal: equal principal installments; the last installment absorbs the
  rounding residual.
- Currency: new applications, disbursements, and payments use KHR only and
  round to whole riel. Legacy USD rows remain readable for audit history.
- Allocation: oldest due installment first, interest first and then principal.
- Late days: calendar days from due date to the report date while open, or to
  the full-settlement date when paid. Early/on-time settlement returns zero.
- Business timezone: Cambodia dates use `Asia/Phnom_Penh`.

New applications keep the rate saved at creation. Legacy applications without a
saved rate continue to use the product rate at disbursement. Every loan snapshots
its product name, frequency, rate, interest method, due-date policies, and
allocation order, and its official installments are stored at disbursement.
