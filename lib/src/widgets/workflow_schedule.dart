import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../models/entities.dart';
import '../services/pdf_service.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'saved_loan_installment.dart';
import 'workflow.dart';

class WorkflowSchedule extends StatelessWidget {
  const WorkflowSchedule({
    super.key,
    required this.items,
    required this.currency,
    this.reportDate,
    this.title,
    this.action,
  });

  final List<LoanInstallmentEntity> items;
  final LoanCurrency currency;
  final DateTime? reportDate;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final date = reportDate;
    final format = NumberFormat(
      currency == LoanCurrency.khr ? '#,##0' : '#,##0.00',
      'en_US',
    );
    return WorkflowPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null || action != null) ...[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                if (title != null)
                  Text(title!, style: Theme.of(context).textTheme.titleLarge),
                ?action,
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (items.isEmpty)
            Text('loan_schedule_empty'.tr)
          else if (MediaQuery.sizeOf(context).width >= 680)
            WorkflowTable(
              minimumWidth: 650,
              headers: [
                '#',
                workflowText('Due date', 'ថ្ងៃកំណត់'),
                workflowText('Principal', 'ប្រាក់ដើម'),
                workflowText('Interest', 'ការប្រាក់'),
                workflowText('Fees', 'កម្រៃ'),
                workflowText('Amount due', 'ត្រូវសង'),
                workflowText('Remaining', 'ដើមនៅសល់'),
                if (date != null) workflowText('Status', 'ស្ថានភាព'),
              ],
              rows: [
                for (final item in items)
                  [
                    '${item.number}',
                    workflowDate(item.dueDate),
                    format.format(item.principalDue),
                    format.format(item.interestDue),
                    '0',
                    format.format(item.totalDue),
                    format.format(item.remainingPrincipal),
                    if (date != null) savedInstallmentState(item.stateOn(date)),
                  ],
              ],
            )
          else
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: date != null
                    ? SavedLoanInstallment(
                        item: item,
                        currency: currency,
                        reportDate: date,
                      )
                    : WorkflowPanel(
                        color: AppColors.canvas,
                        padding: 14,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '#${item.number}  ${workflowDate(item.dueDate)}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              '${workflowText('Principal', 'ប្រាក់ដើម')} ${explicitMoney(item.principalDue, currency)}',
                            ),
                            Text(
                              '${workflowText('Interest', 'ការប្រាក់')} ${explicitMoney(item.interestDue, currency)}',
                            ),
                            Text(
                              '${workflowText('Amount due', 'ត្រូវសង')} ${explicitMoney(item.totalDue, currency)}',
                              style: const TextStyle(
                                color: AppColors.teal,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${workflowText('Remaining', 'ដើមនៅសល់')} ${explicitMoney(item.remainingPrincipal, currency)}',
                            ),
                          ],
                        ),
                      ),
              ),
        ],
      ),
    );
  }
}

void openWorkflowPdf(LoanEntity loan, CustomerEntity customer) {
  final locale = Get.locale ?? const Locale('km', 'KH');
  Get.to<void>(
    () => Scaffold(
      appBar: AppBar(title: Text('pdf_preview'.tr)),
      body: PdfPreview(
        build: (_) => PdfService.schedule(loan, customer, locale: locale),
        canChangeOrientation: false,
        canChangePageFormat: false,
        pdfFileName: '${loan.reference}-schedule.pdf',
      ),
    ),
  );
}
