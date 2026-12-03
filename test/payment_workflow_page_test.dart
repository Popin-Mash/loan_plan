import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/features/collections/pages/payment_workflow_page.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/translations/app_translations.dart';

void main() {
  testWidgets('retry shows the receipt while collections reload', (
    tester,
  ) async {
    Get.testMode = true;
    addTearDown(Get.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final auth = Get.put(AuthService());
    auth.currentUser.value = const StaffUserEntity(
      id: 'demo-officer',
      name: 'Officer',
      email: 'officer@example.com',
      role: StaffRole.officer,
    );
    final repository = _DelayedRefreshRepository();
    Get.put<LoanRepository>(repository);
    final home = Get.put(HomeController());
    final loan = (await repository.loans()).first;
    final customers = await repository.customers();
    final customer = customers.firstWhere(
      (customer) => customer.id == loan.customerId,
    );
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        home: PaymentWorkflowPage(
          loan: loan,
          customer: customer,
          installment: loan.installments.firstWhere((item) => !item.isPaid),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final amount = find.byType(TextField).first;
    final review = find.text('Review payment →');
    await tester.enterText(amount, '១,០');
    await tester.ensureVisible(review);
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a valid amount'), findsOneWidget);

    await tester.enterText(amount, '១០');
    await tester.ensureVisible(review);
    await tester.tap(review);
    await tester.pumpAndSettle();
    final confirm = find.text('Confirm payment');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.text('Payment could not be confirmed'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(repository.requestIds, hasLength(2));
    expect(repository.requestIds.first, repository.requestIds.last);
    final posted = (await repository.payments()).where(
      (payment) => payment.requestId == repository.requestIds.first,
    );
    expect(posted.single.amount, 10);
    expect(home.loading.value, isTrue);
    expect(find.text('Payment recorded'), findsOneWidget);
    expect(find.text('Copy receipt'), findsOneWidget);
    expect(find.textContaining('Estimated installment balance'), findsNothing);
    expect(tester.takeException(), isNull);

    repository.refresh.complete(customers);
    await tester.pumpAndSettle();
    expect(home.loading.value, isFalse);
  });
}

class _DelayedRefreshRepository extends DemoLoanRepository {
  final requestIds = <String>[];
  final refresh = Completer<List<CustomerEntity>>();

  @override
  Future<List<CustomerEntity>> customers() =>
      requestIds.length == 2 ? refresh.future : super.customers();

  @override
  Future<LoanPaymentEntity> recordPayment({
    required String loanId,
    required double amount,
    required DateTime paymentDate,
    required String requestId,
    required String reference,
  }) async {
    requestIds.add(requestId);
    final receipt = await super.recordPayment(
      loanId: loanId,
      amount: amount,
      paymentDate: paymentDate,
      requestId: requestId,
      reference: reference,
    );
    if (requestIds.length == 1) throw Exception('Lost response');
    return receipt;
  }
}
