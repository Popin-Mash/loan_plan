import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/features/applications/pages/application_form_page.dart';
import 'package:loan_plan/src/features/applications/pages/applications_page.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/routes/app_routes.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/services/pdf_permissions.dart';
import 'package:loan_plan/src/translations/app_translations.dart';
import 'package:loan_plan/src/widgets/document_preview.dart';

void main() {
  tearDown(Get.reset);

  const officerUser = StaffUserEntity(
    id: 'demo-officer',
    name: 'Demo Officer',
    email: 'officer@example.com',
    role: StaffRole.officer,
  );
  const managerUser = StaffUserEntity(
    id: 'demo-manager',
    name: 'Demo Manager',
    email: 'manager@example.com',
    role: StaffRole.manager,
  );

  test('canGenerateApplicationPdf blocks officers until manager approval', () {
    expect(canGenerateApplicationPdf(user: officerUser, status: null), isFalse);
    for (final status in [
      ApplicationStatus.draft,
      ApplicationStatus.submitted,
      ApplicationStatus.underReview,
      ApplicationStatus.changesRequested,
      ApplicationStatus.rejected,
    ]) {
      expect(
        canGenerateApplicationPdf(user: officerUser, status: status),
        isFalse,
        reason: 'Officer must not generate PDF for status $status',
      );
    }
    expect(
      canGenerateApplicationPdf(
        user: officerUser,
        status: ApplicationStatus.approved,
      ),
      isTrue,
    );

    expect(canGenerateApplicationPdf(user: managerUser, status: null), isTrue);
    for (final status in ApplicationStatus.values) {
      expect(
        canGenerateApplicationPdf(user: managerUser, status: status),
        isTrue,
      );
    }
  });

  testWidgets(
    'officer cannot generate draft or schedule PDF on unapproved application form',
    (tester) async {
      final auth = Get.put(AuthService());
      auth.currentUser.value = officerUser;
      final repo = DemoLoanRepository();
      Get.put<LoanRepository>(repo);
      final home = Get.put(HomeController());
      late CustomerEntity customer;
      late LoanApplicationEntity draft;
      await tester.runAsync(() async {
        await home.load();
        customer = home.customers.first;
        draft = await repo.createApplication(
          NewApplication(
            customer: customer,
            productId: home.products.first.id,
            principal: 1500000,
            currency: LoanCurrency.khr,
            term: 10,
            periodicRatePercent: 0.5,
            submitNow: false,
            createCustomer: false,
          ),
        );
        await home.load();
      });

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en', 'US'),
          translations: AppTranslations(),
          home: ApplicationFormPage(
            existingCustomer: customer,
            draft: draft,
            guided: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Draft PDF and Schedule PDF are hidden for officer on unapproved draft.
      expect(find.text('Create draft PDF (do not save)'), findsNothing);
      expect(find.text('Schedule PDF'), findsNothing);
      // In-app schedule preview and approval notice are visible.
      expect(find.text('Preview repayment schedule'), findsOneWidget);
      expect(
        find.text('PDF export is available only after manager approval.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'officer on non-guided new customer form sees Save draft instead of draft PDF',
    (tester) async {
      final auth = Get.put(AuthService());
      auth.currentUser.value = officerUser;
      Get.put<LoanRepository>(DemoLoanRepository());
      final home = Get.put(HomeController());
      await tester.runAsync(home.load);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en', 'US'),
          translations: AppTranslations(),
          home: const ApplicationFormPage(startWithNewCustomer: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Create draft PDF (do not save)'), findsNothing);
      expect(find.text('Save draft'), findsOneWidget);
    },
  );

  testWidgets(
    'officer can view the saved form before approval and export it after approval',
    (tester) async {
      final auth = Get.put(AuthService());
      auth.currentUser.value = officerUser;
      final repo = DemoLoanRepository();
      Get.put<LoanRepository>(repo);
      final home = Get.put(HomeController());
      late CustomerEntity customer;
      late LoanApplicationEntity submittedApp;
      await tester.runAsync(() async {
        await home.load();
        customer = home.customers.first;
        submittedApp = await repo.createApplication(
          NewApplication(
            customer: customer,
            productId: home.products.first.id,
            principal: 1200000,
            currency: LoanCurrency.khr,
            term: 10,
            periodicRatePercent: 0.5,
            submitNow: true,
            createCustomer: false,
          ),
        );
        await home.load();
      });

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en', 'US'),
          translations: AppTranslations(),
          getPages: AppRoutes.pages,
          home: const Scaffold(body: ApplicationsPage()),
        ),
      );
      await tester.pumpAndSettle();

      // Expand the submitted (not yet approved) application card.
      final submittedTile = find.textContaining(submittedApp.reference);
      await tester.ensureVisible(submittedTile);
      await tester.tap(submittedTile);
      await tester.pumpAndSettle();

      expect(
        find.text('PDF export is available only after manager approval.'),
        findsOneWidget,
      );

      final pdfButton = find.text('View loan application form');
      final preview = find.byType(DocumentPreview);

      await tester.ensureVisible(pdfButton);
      await tester.tap(pdfButton.hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.widget<DocumentPreview>(preview).allowExport, isFalse);

      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Manager approves the application.
      await tester.runAsync(() async {
        auth.currentUser.value = managerUser;
        await repo.reviewApplication(submittedApp.id, approve: true);
        auth.currentUser.value = officerUser;
        await home.load();
      });
      await tester.pumpAndSettle();

      expect(pdfButton, findsOneWidget);
      await tester.ensureVisible(pdfButton);
      await tester.tap(pdfButton.hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(tester.widget<DocumentPreview>(preview).allowExport, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
