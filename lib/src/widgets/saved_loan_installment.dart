import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../models/entities.dart';
import 'common.dart';

String savedLoanDate(DateTime date) => Get.locale?.languageCode == 'km'
    ? DateFormat('dd/MM/yyyy').format(date)
    : DateFormat.yMMMd('en_US').format(date);

String savedInstallmentState(InstallmentState state) => (switch (state) {
  InstallmentState.upcoming => 'installment_upcoming',
  InstallmentState.dueToday => 'due_today',
  InstallmentState.overdue => 'overdue',
  InstallmentState.partial => 'installment_partial',
  InstallmentState.paidOnTime => 'installment_paid_on_time',
  InstallmentState.paidLate => 'installment_paid_late',
}).tr;

class SavedLoanInstallment extends StatelessWidget {
  const SavedLoanInstallment({
    super.key,
    required this.item,
    required this.currency,
    required this.reportDate,
  });

  final LoanInstallmentEntity item;
  final LoanCurrency currency;
  final DateTime reportDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (state, tint) = switch (item.stateOn(reportDate)) {
      InstallmentState.upcoming => ('installment_upcoming', colors.secondary),
      InstallmentState.dueToday => ('due_today', colors.tertiary),
      InstallmentState.overdue => ('overdue', colors.error),
      InstallmentState.partial => ('installment_partial', colors.tertiary),
      InstallmentState.paidOnTime => (
        'installment_paid_on_time',
        colors.primary,
      ),
      InstallmentState.paidLate => ('installment_paid_late', colors.error),
    };
    String amount(String key, double value) =>
        key.trParams({'amount': money(value, currency)});
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'loan_installment_number'.trParams({
                      'number': '${item.number}',
                    }),
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(savedLoanDate(item.dueDate)),
                  Text(amount('preview_due', item.totalDue)),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(amount('preview_principal', item.principalDue)),
                  Text(amount('preview_interest', item.interestDue)),
                  Text(amount('loan_installment_paid', item.paid)),
                  Text(
                    amount('loan_remaining_principal', item.remainingPrincipal),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              StatusChip(state.tr, color: tint),
            ],
          ),
        ),
      ),
    );
  }
}
