import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/services/pdf_service.dart';
import 'package:loan_plan/src/services/schedule_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'exports multipage Khmer and English schedules with Khmer names',
    () async {
      final demo = DemoLoanRepository();
      final customer = (await demo.customers()).last;
      final disbursedAt = DateTime(2026, 1, 5);
      const term = 60;
      const frequency = RepaymentFrequency.weekly;
      const currency = LoanCurrency.khr;
      const principal = 4000000.0;
      final loan = LoanEntity(
        id: 'pdf-fixture',
        reference: 'LN-PDF-001',
        applicationId: 'pdf-fixture',
        customerId: customer.id,
        productName: 'Demo loan',
        frequency: frequency,
        currency: currency,
        principal: principal,
        term: term,
        periodicRatePercent: 1,
        disbursedAt: disbursedAt,
        disbursedBy: 'demo-officer',
        installments: ScheduleEngine.generate(
          principal: principal,
          term: term,
          periodicRatePercent: 1,
          frequency: frequency,
          currency: currency,
          disbursedAt: disbursedAt,
        ),
      );

      final documents = await Future.wait([
        PdfService.schedule(loan, customer),
        PdfService.schedule(loan, customer, locale: const Locale('en', 'US')),
      ]);
      final khmer = latin1.decode(documents[0]);
      final english = latin1.decode(documents[1]);
      final pages = RegExp(r'/Type\s*/Page\b');
      final images = RegExp(r'/Subtype\s*/Image\b');
      for (final document in [khmer, english]) {
        expect(document, startsWith('%PDF-'));
        expect(pages.allMatches(document).length, greaterThan(1));
        expect(images.hasMatch(document), isTrue);
      }
      expect(
        images.allMatches(khmer).length,
        greaterThan(images.allMatches(english).length),
      );
    },
  );
}
