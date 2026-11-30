import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../models/entities.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/workflow.dart';
import '../widgets/workflow_schedule.dart';

class LoanDetailPage extends StatelessWidget {
  const LoanDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final original = Get.arguments as LoanEntity;
    final home = Get.find<HomeController>();
    return Obx(() {
      final loan =
          home.loans.firstWhereOrNull((item) => item.id == original.id) ??
          original;
      final customer = home.customers.firstWhereOrNull(
        (item) => item.id == loan.customerId,
      );
      final application = home.applications.firstWhereOrNull(
        (item) => item.id == loan.applicationId,
      );
      final payments =
          home.payments.where((item) => item.loanId == loan.id).toList()
            ..sort((a, b) => b.paymentDate.compareTo(a.paymentDate));
      final next = loan.installments.firstWhereOrNull((item) => !item.isPaid);
      final paid = loan.installments.fold<double>(
        0,
        (sum, item) => sum + item.paid,
      );
      final desktop = workflowDesktop(context);
      final theme = Theme.of(context).textTheme;
      String amount(double value) => explicitMoney(value, loan.currency);
      return WorkflowPage(
        section: 1,
        title: workflowText('Loan detail', 'ព័ត៌មានឥណទាន'),
        caption: loan.isSettled ? 'Closed loan' : 'Active loan',
        subtitle:
            '${loan.isSettled ? 'Closed loan' : 'Active loan'}  •  ${workflowDate(loan.disbursedAt)}',
        children: [
          WorkflowPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Text(
                      '${customer?.fullName ?? loan.productName}  /  ${loan.reference}',
                      style: theme.headlineSmall,
                    ),
                    StatusChip(
                      loan.isSettled ? '● Closed' : '● Active',
                      color: AppColors.success,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '✓ ${amount(loan.principal)} disbursed • ${workflowDate(loan.disbursedAt)}',
                  style: const TextStyle(color: AppColors.success),
                ),
                const SizedBox(height: 12),
                WorkflowColumns(
                  breakpoint: 715,
                  children: [
                    _metric(
                      context,
                      'outstanding_principal'.tr,
                      amount(loan.outstandingPrincipal),
                    ),
                    _metric(
                      context,
                      workflowText('Next amount due', 'ត្រូវសងបន្ទាប់'),
                      next == null ? '—' : amount(next.balance),
                    ),
                    _metric(
                      context,
                      workflowText('Next due date', 'ថ្ងៃកំណត់បន្ទាប់'),
                      next == null ? '—' : workflowDate(next.dueDate),
                    ),
                    _metric(context, 'collected_amount'.tr, amount(paid)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          WorkflowSchedule(
            items: loan.installments,
            currency: loan.currency,
            reportDate: DateTime.now(),
            title: 'loan_saved_schedule'.tr,
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (customer != null)
                  IconButton(
                    tooltip: 'pdf_preview'.tr,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    onPressed: () => openWorkflowPdf(loan, customer),
                  ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: Get.back,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          WorkflowColumns(
            breakpoint: desktop ? 680 : double.infinity,
            children: [
              WorkflowPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      workflowText('Payment history', 'ប្រវត្តិទូទាត់'),
                      style: theme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    if (payments.isEmpty)
                      Text(
                        next == null
                            ? 'No recorded payments.'
                            : 'No recorded payments. First payment due ${workflowDate(next.dueDate)}.',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    for (final payment in payments)
                      Text(
                        '${workflowDate(payment.paymentDate)} • ${payment.reference} • ${amount(payment.amount)}',
                      ),
                  ],
                ),
              ),
              WorkflowPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workflowText('Activity log', 'កំណត់ហេតុសកម្មភាព'),
                      style: theme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${workflowDate(loan.disbursedAt)}  Funds released • ${amount(loan.principal)}',
                    ),
                    if (application?.reviewedAt case final reviewed?)
                      Text('${workflowDate(reviewed)}  Application approved'),
                    if (application?.submittedAt case final submitted?)
                      Text('${workflowDate(submitted)}  Application submitted'),
                    const SizedBox(height: 12),
                    WorkflowButton(
                      workflowText('Back to loans', 'ត្រឡប់ទៅឥណទាន'),
                      onPressed: Get.back,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
    });
  }

  Widget _metric(BuildContext context, String label, String value) =>
      WorkflowPanel(
        color: AppColors.canvas,
        padding: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(value, style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
      );
}
