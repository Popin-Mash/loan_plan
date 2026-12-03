import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controllers/home_controller.dart';
import '../../../models/entities.dart';
import '../../../services/schedule_engine.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/workflow.dart';
import '../../../widgets/workflow_schedule.dart';

class LoanProductsPage extends StatelessWidget {
  const LoanProductsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final products = HomeController.ensure().products;
    return Obx(
      () => WorkflowPage(
        section: 1,
        title: workflowText('Loan products', 'ផលិតផលឥណទាន'),
        caption: 'Loan products',
        subtitle: 'Loan products • Preview repayment frequency',
        children: [
          WorkflowColumns(
            breakpoint: 680,
            children: [
              for (final product in products) _ProductPanel(product: product),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            workflowText(
              'Illustrative schedules for the configured products.',
              'កាលវិភាគគំរូសម្រាប់ផលិតផលឥណទាន។',
            ),
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: WorkflowButton(
              workflowText('← Back', '← ថយក្រោយ'),
              onPressed: Get.back,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductPanel extends StatelessWidget {
  const _ProductPanel({required this.product});
  final LoanProductEntity product;

  @override
  Widget build(BuildContext context) {
    const currency = LoanCurrency.khr;
    final principal = switch (product.frequency) {
      RepaymentFrequency.daily => 300000.0,
      RepaymentFrequency.weekly => 1000000.0,
      RepaymentFrequency.monthly => 2400000.0,
    };
    final schedule = ScheduleEngine.generate(
      principal: principal,
      term: product.defaultTerm,
      periodicRatePercent: product.periodicRatePercent,
      frequency: product.frequency,
      currency: currency,
      disbursedAt: DateTime.now(),
    );
    final amount = explicitMoney(principal, currency);
    final interest = schedule.fold<double>(
      0,
      (sum, item) => sum + item.interestDue,
    );
    final details =
        '${schedule.length} ${product.frequency.name} installments\n'
        'Flat ${PeriodicInterestRate.format(product.periodicRatePercent)}% per installment\n'
        'Interest ${explicitMoney(interest, currency)} • Fees KHR 0\n'
        'Installment ${explicitMoney(schedule.first.totalDue, currency)}\n'
        'Total ${explicitMoney(principal + interest, currency)}';
    final title = product.frequency.name.tr;
    return WorkflowPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(
            amount,
            style: Theme.of(
              context,
            ).textTheme.headlineLarge?.copyWith(color: AppColors.teal),
          ),
          const SizedBox(height: 12),
          Text(details),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Get.to<void>(() {
              final frequencyTitle = product.frequency.name.tr;
              return WorkflowPage(
                section: 1,
                title: '${'schedule_preview'.tr} • $frequencyTitle',
                caption:
                    '${product.frequency.name.capitalizeFirst} product preview',
                children: [
                  Builder(
                    builder: (routeContext) => WorkflowPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$frequencyTitle • $amount',
                            style: Theme.of(
                              routeContext,
                            ).textTheme.headlineLarge,
                          ),
                          const SizedBox(height: 12),
                          Text(details),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  WorkflowSchedule(items: schedule, currency: currency),
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: WorkflowButton(
                      workflowText('← Back to products', '← ត្រឡប់ទៅផលិតផល'),
                      onPressed: Get.back,
                    ),
                  ),
                ],
              );
            }),
            child: Text(workflowText('View schedule →', 'មើលកាលវិភាគ →')),
          ),
        ],
      ),
    );
  }
}
