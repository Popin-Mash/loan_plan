import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../models/entities.dart';
import 'common.dart';

Future<void> showApplicationSchedulePreview(
  BuildContext context, {
  required List<LoanInstallmentEntity> items,
  required RepaymentFrequency frequency,
  required double rate,
  required LoanCurrency currency,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  constraints: const BoxConstraints(maxWidth: 680),
  builder: (context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final date = Get.locale?.languageCode == 'km'
        ? DateFormat('dd/MM/yyyy')
        : DateFormat.yMMMd('en_US');
    final interest = items.fold<double>(
      0,
      (sum, item) => sum + item.interestDue,
    );
    final repayment = items.fold<double>(0, (sum, item) => sum + item.totalDue);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .84,
      maxChildSize: .96,
      builder: (context, scroll) => ListView.separated(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        itemCount: items.length + 1,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        container: true,
                        header: true,
                        child: Text(
                          'schedule_preview'.tr,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'close_schedule_preview'.tr,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                Text(
                  '${frequency.name.tr} · ${'interest_rate_value'.trParams({'rate': PeriodicInterestRate.format(rate)})}',
                ),
                const SizedBox(height: 14),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 24,
                      runSpacing: 12,
                      children: [
                        _ScheduleTotal(
                          label: 'preview_interest_total'.tr,
                          amount: money(interest, currency),
                        ),
                        _ScheduleTotal(
                          label: 'preview_payment_total'.tr,
                          amount: money(repayment, currency),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
            );
          }
          final item = items[index - 1];
          return Card.outlined(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '#${item.number}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(date.format(item.dueDate)),
                              Text(
                                'preview_due'.trParams({
                                  'amount': money(item.totalDue, currency),
                                }),
                                style: theme.textTheme.titleSmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(
                                'preview_principal'.trParams({
                                  'amount': money(item.principalDue, currency),
                                }),
                              ),
                              Text(
                                'preview_interest'.trParams({
                                  'amount': money(item.interestDue, currency),
                                }),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  },
);

class _ScheduleTotal extends StatelessWidget {
  const _ScheduleTotal({required this.label, required this.amount});

  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onPrimaryContainer;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(color: color),
          ),
          Text(
            amount,
            style: theme.textTheme.titleLarge?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
