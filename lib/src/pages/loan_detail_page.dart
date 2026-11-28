import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:printing/printing.dart';

import '../controllers/home_controller.dart';
import '../models/entities.dart';
import '../services/pdf_service.dart';
import '../widgets/common.dart';
import '../widgets/saved_loan_installment.dart';

class LoanDetailPage extends StatelessWidget {
  const LoanDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final loan = Get.arguments as LoanEntity;
    final home = Get.find<HomeController>();
    final customer = home.customer(loan.customerId);
    final today = DateTime.now();
    Future<Uint8List> buildPdf() => PdfService.schedule(
      loan,
      customer,
      locale: Get.locale ?? const Locale('km', 'KH'),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(loan.reference),
        actions: [
          IconButton(
            tooltip: 'pdf_preview'.tr,
            onPressed: () => Get.to(
              () => Scaffold(
                appBar: AppBar(title: Text('pdf_preview'.tr)),
                body: PdfPreview(
                  build: (_) => buildPdf(),
                  canChangeOrientation: false,
                  canChangePageFormat: false,
                ),
              ),
            ),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            tooltip: 'pdf_share'.tr,
            onPressed: () async => Printing.sharePdf(
              bytes: await buildPdf(),
              filename: '${loan.reference}-schedule.pdf',
            ),
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Theme.of(
              context,
            ).colorScheme.primaryContainer.withValues(alpha: .45),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    customer.fullName,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text('${customer.phone} · ${loan.productName}'),
                  const SizedBox(height: 10),
                  Text(
                    'loan_disbursed_on'.trParams({
                      'date': savedLoanDate(loan.disbursedAt),
                    }),
                  ),
                  Text(
                    'loan_principal'.trParams({
                      'amount': money(loan.principal, loan.currency),
                    }),
                  ),
                  Text(
                    '${'outstanding_principal'.tr} · ${money(loan.outstandingPrincipal, loan.currency)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    '${loan.frequency.label} · ${loan.periodicRatePercent}% flat per period · ${loan.term} installments',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'Rules: first due one period after disbursement · weekends move to Monday · month-end preserved · oldest installment, interest then principal · USD 2 decimals / KHR whole riel.',
          ),
          const SizedBox(height: 14),
          Text(
            'loan_saved_schedule'.tr,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final item in loan.installments)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SavedLoanInstallment(
                item: item,
                currency: loan.currency,
                reportDate: today,
              ),
            ),
        ],
      ),
    );
  }
}
