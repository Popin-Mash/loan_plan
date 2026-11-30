import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/pages/customers_page.dart';
import 'package:loan_plan/src/routes/app_routes.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/translations/app_translations.dart';

void main() {
  tearDown(Get.reset);

  testWidgets(
    'a repeat loan uses the same customer and adds its own schedule',
    (tester) async {
      final auth = Get.put(AuthService());
      auth.currentUser.value = const StaffUserEntity(
        id: 'demo-manager',
        name: 'Manager',
        email: 'manager@demo.kh',
        role: StaffRole.manager,
      );
      final repository = DemoLoanRepository();
      Get.put<LoanRepository>(repository);
      final controller = Get.put(HomeController());
      late CustomerEntity customer;
      late LoanEntity original;
      await tester.runAsync(() async {
        customer = (await repository.customers()).last;
        original = (await repository.loansForCustomer(customer.id)).single;
        final payoff = original.installments.fold<double>(
          0,
          (sum, item) => sum + item.balance,
        );
        await repository.recordPayment(
          loanId: original.id,
          amount: payoff,
          paymentDate: DateTime.now(),
          requestId: 'history-test-payoff',
          reference: 'RCP-HISTORY-001',
        );
        await controller.load();
      });

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en', 'US'),
          translations: AppTranslations(),
          getPages: AppRoutes.pages,
          home: const Scaffold(body: CustomersPage()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(customer.fullName));
      await tester.pumpAndSettle();
      expect(find.text('Loan history (1)'), findsOneWidget);
      expect(find.text(original.reference), findsOneWidget);
      expect(find.text('Paid in full'), findsOneWidget);

      await tester.tap(find.text('New loan for this customer'));
      await tester.pumpAndSettle();
      expect(find.text('New application'), findsOneWidget);
      expect(find.text(customer.fullName), findsOneWidget);
      final rate = find.byKey(const Key('application-interest'));
      await tester.enterText(rate, '1.75');
      await tester.pumpAndSettle();
      expect(find.text('KHR · Cambodian riel (៛)'), findsOneWidget);
      await tester.tap(find.text('Submit'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      final request = (await repository.applications()).first;
      expect(request.customerId, customer.id);
      expect(request.status, ApplicationStatus.submitted);
      expect((await repository.customers()).length, 3);
      expect(find.text('Loan history (1)'), findsOneWidget);

      late LoanEntity repeat;
      await tester.runAsync(() async {
        await repository.reviewApplication(request.id, approve: true);
        repeat = await repository.disburse(request.id, DateTime.now());
      });
      await tester.tap(find.byTooltip('Refresh loan history'));
      await tester.pumpAndSettle();
      expect(find.text('Loan history (2)'), findsOneWidget);
      expect(repeat.reference, isNot(original.reference));
      expect(find.text('In repayment'), findsOneWidget);
      expect(find.text('Paid in full'), findsOneWidget);
      expect(find.text('LN-2026-001'), findsNothing);
      expect(original.isSettled, isTrue);
      expect(
        repeat.installments
            .map((item) => item.id)
            .toSet()
            .intersection(original.installments.map((item) => item.id).toSet()),
        isEmpty,
      );

      final newReference = find.text(repeat.reference);
      expect(
        tester.getTopLeft(newReference).dy,
        lessThan(tester.getTopLeft(find.text(original.reference)).dy),
      );
      await tester.tap(newReference);
      await tester.pumpAndSettle();
      expect(find.text('Interest 17,500 ៛'), findsWidgets);
      await tester.tap(newReference);
      await tester.pumpAndSettle();
      await tester.tap(find.text(original.reference));
      await tester.pumpAndSettle();
      expect(find.text('Interest 30,000 ៛'), findsWidgets);
      expect(find.text('Schedule & PDF').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Schedule & PDF').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Official repayment schedule'), findsOneWidget);
      expect(find.byTooltip('Preview PDF'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(320, 740);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Loan history (2)'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Loan history (2)'), findsOneWidget);
    },
  );
}
