import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/controllers/locale_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/demo_staff_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/data/staff_repository.dart';
import 'package:loan_plan/src/data/supabase_loan_repository.dart';
import 'package:loan_plan/src/features/applications/models/loan_application_form_data.dart';
import 'package:loan_plan/src/features/applications/models/registration_pdf_details.dart';
import 'package:loan_plan/src/features/collections/pages/payment_workflow_page.dart';
import 'package:loan_plan/src/features/customers/pages/map_picker_page.dart';
import 'package:loan_plan/src/features/home/pages/home_page.dart';
import 'package:loan_plan/src/features/loans/pages/loan_detail_page.dart';
import 'package:loan_plan/src/features/staff/pages/activity_log_page.dart';
import 'package:loan_plan/src/features/staff/pages/employee_form_page.dart';
import 'package:loan_plan/src/features/staff/pages/employees_page.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/services/pdf_service.dart';
import 'package:loan_plan/src/services/schedule_engine.dart';
import 'package:loan_plan/src/theme/app_theme.dart';
import 'package:loan_plan/src/translations/app_translations.dart';
import 'package:loan_plan/src/widgets/common.dart';
import 'package:loan_plan/src/widgets/document_preview.dart';
import 'package:loan_plan/src/widgets/pdf_schedule_pages.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  tearDown(Get.reset);

  test(
    'ScheduleEngine.allocate preserves earlier fullyPaidAt and rejects overpayments atomically',
    () {
      final installments = ScheduleEngine.generate(
        principal: 200000,
        term: 2,
        periodicRatePercent: 1,
        frequency: RepaymentFrequency.daily,
        currency: LoanCurrency.khr,
        disbursedAt: DateTime(2026, 11, 23),
      );
      final day1 = DateTime(2026, 11, 24);
      final day2 = DateTime(2026, 11, 25);

      ScheduleEngine.allocate(
        installments: installments,
        amount: installments.first.totalDue,
        currency: LoanCurrency.khr,
        paidAt: day1,
      );
      expect(installments.first.isPaid, isTrue);
      expect(installments.first.fullyPaidAt, day1);

      // Overpayment must throw without mutating installment 2.
      expect(
        () => ScheduleEngine.allocate(
          installments: installments,
          amount: installments.last.totalDue + 5000,
          currency: LoanCurrency.khr,
          paidAt: day2,
        ),
        throwsStateError,
      );
      expect(installments.last.paid, 0);
      expect(installments.last.fullyPaidAt, isNull);

      // Valid second payment must keep installment 1's original fullyPaidAt.
      ScheduleEngine.allocate(
        installments: installments,
        amount: installments.last.totalDue,
        currency: LoanCurrency.khr,
        paidAt: day2,
      );
      expect(installments.first.fullyPaidAt, day1);
      expect(installments.last.fullyPaidAt, day2);
    },
  );

  testWidgets('StatusChip avoids double spaces on already-spaced text', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Column(
            children: [
              StatusChip('Changes Requested'),
              StatusChip('● Approved'),
              StatusChip('underReview'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Changes Requested'), findsOneWidget);
    expect(find.text('● Approved'), findsOneWidget);
    expect(find.text('under Review'), findsOneWidget);
  });

  testWidgets('desktop frequency menu resets back to All frequencies', (
    tester,
  ) async {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    Get.put(AuthService());
    Get.put<LoanRepository>(DemoLoanRepository());
    Get.put(LocaleController());
    final controller = Get.put(HomeController());

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        home: const HomePage(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('All frequencies'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily').last);
    await tester.pumpAndSettle();
    expect(controller.frequencyFilter.value, RepaymentFrequency.daily);

    await tester.tap(find.text('Daily'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All frequencies').last);
    await tester.pumpAndSettle();
    expect(controller.frequencyFilter.value, isNull);
  });

  testWidgets('MapPickerPage validates coordinates and returns edited pin', (
    tester,
  ) async {
    Get.testMode = true;
    LatLng? picked;
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        locale: const Locale('en', 'US'),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  picked = await Get.to<LatLng>(
                    () => const MapPickerPage(),
                    arguments: const LatLng(11.5564, 104.9282),
                  );
                },
                child: const Text('Open map'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open map'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.first, '120');
    await tester.tap(find.text('USE PIN'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter valid coordinates'), findsOneWidget);
    expect(picked, isNull);

    await tester.enterText(fields.first, '11.6000');
    await tester.enterText(fields.last, '104.9000');
    await tester.tap(find.text('USE PIN'));
    await tester.pumpAndSettle();
    expect(picked, const LatLng(11.6, 104.9));
  });

  test(
    'PdfService.customerRegistration survives corrupt sketch bytes',
    () async {
      final customer = CustomerEntity(
        id: 'cust-1',
        fullName: 'Sokha Chan',
        gender: 'female',
        dateOfBirth: DateTime(1994, 5, 10),
        placeOfBirth: 'Kandal',
        address: 'Phnom Penh',
        phone: '012345678',
        latitude: 11.55,
        longitude: 104.92,
        officerId: 'off-1',
      );
      final bytes = await PdfService.customerRegistration(
        customer,
        details: RegistrationPdfDetails(
          fields: const {RegistrationField.coGender: 'female'},
          sketch: Uint8List.fromList([0xFF, 0xD8, 0x00, 0x01]),
        ),
        generatedAt: DateTime(2026, 12, 3),
      );
      expect(bytes, isNotEmpty);
    },
  );

  testWidgets(
    'HomePage initializes HomeController safely without prior Get.put',
    (tester) async {
      Get.testMode = true;
      SharedPreferences.setMockInitialValues({});
      Get.put(AuthService());
      Get.put<LoanRepository>(DemoLoanRepository());
      Get.put(LocaleController());

      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          translations: AppTranslations(),
          locale: const Locale('en', 'US'),
          home: const HomePage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(Get.isRegistered<HomeController>(), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'LocaleController restores saved English locale into Get.locale',
    (tester) async {
      Get.testMode = true;
      SharedPreferences.setMockInitialValues({'locale': 'en'});

      await tester.pumpWidget(
        Builder(
          builder: (_) {
            final controller = Get.put(LocaleController());
            return Obx(
              () => GetMaterialApp(
                theme: AppTheme.light,
                translations: AppTranslations(),
                locale: controller.current.value,
                home: Builder(
                  builder: (_) => Scaffold(body: Text('dashboard'.tr)),
                ),
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      final controller = Get.find<LocaleController>();
      expect(controller.current.value, const Locale('en', 'US'));
      expect(Get.locale, const Locale('en', 'US'));
      expect(find.text('Dashboard'), findsOneWidget);

      await controller.toggle();
      await tester.pumpAndSettle();
      expect(controller.current.value, const Locale('km', 'KH'));
      expect(Get.locale, const Locale('km', 'KH'));
      expect(find.text('ផ្ទាំងសង្ខេប'), findsOneWidget);
    },
  );

  test(
    'PdfService.customerRegistration handles empty placeOfBirth and whitespace clauses without NaN',
    () async {
      final customer = CustomerEntity(
        id: 'cust-empty',
        fullName: 'Sokha Chan',
        gender: 'female',
        dateOfBirth: DateTime(1994, 5, 10),
        placeOfBirth: '',
        address: '   ',
        phone: '012345678',
        latitude: 11.55,
        longitude: 104.92,
        officerId: 'off-1',
      );
      final bytes = await PdfService.customerRegistration(
        customer,
        details: const RegistrationPdfDetails(
          fields: {
            RegistrationField.generalTerms: '   ',
            RegistrationField.specialTerms: '\n  ',
          },
        ),
        generatedAt: DateTime(2026, 12, 3),
      );
      expect(bytes, isNotEmpty);
      expect(latin1.decode(bytes, allowInvalid: true), isNot(contains('NaN')));
    },
  );

  test(
    'LoanApplicationFormData rejects out-of-range and 2-digit years with LoanFormFieldError',
    () {
      final customer = CustomerEntity(
        id: 'cust-date',
        fullName: 'Sokha Chan',
        gender: 'female',
        dateOfBirth: DateTime(1994, 5, 10),
        placeOfBirth: 'Kandal',
        address: 'Phnom Penh',
        phone: '012345678',
        latitude: 11.55,
        longitude: 104.92,
        officerId: 'off-1',
      );
      for (final badDate in ['01/01/202666', '999999-01-01', '01/01/26']) {
        expect(
          () => LoanApplicationFormData.encode(
            RegistrationPdfDetails(fields: {RegistrationField.date: badDate}),
            customer,
          ),
          throwsA(isA<LoanFormFieldError>()),
        );
      }
    },
  );

  test(
    'ScheduleEngine matches PostgreSQL midpoint rounding on USD principal divisions',
    () {
      final small = ScheduleEngine.generate(
        principal: 2.01,
        term: 2,
        periodicRatePercent: 0,
        frequency: RepaymentFrequency.monthly,
        currency: LoanCurrency.usd,
        disbursedAt: DateTime(2026, 1, 1),
      );
      expect(small.map((i) => i.principalDue), [1.01, 1.00]);

      final medium = ScheduleEngine.generate(
        principal: 71.71,
        term: 2,
        periodicRatePercent: 0,
        frequency: RepaymentFrequency.monthly,
        currency: LoanCurrency.usd,
        disbursedAt: DateTime(2026, 1, 1),
      );
      expect(medium.map((i) => i.principalDue), [35.86, 35.85]);

      final twoHundred = ScheduleEngine.generate(
        principal: 29,
        term: 200,
        periodicRatePercent: 0,
        frequency: RepaymentFrequency.daily,
        currency: LoanCurrency.usd,
        disbursedAt: DateTime(2026, 1, 1),
      );
      expect(twoHundred.first.principalDue, 0.15);
    },
  );

  testWidgets(
    'LoanDetailPage retains loan after a child route with null arguments triggers rebuild',
    (tester) async {
      Get.testMode = true;
      SharedPreferences.setMockInitialValues({});
      Get.put(AuthService());
      final repo = DemoLoanRepository();
      Get.put<LoanRepository>(repo);
      Get.put(LocaleController());
      final home = Get.put(HomeController());
      await tester.runAsync(home.load);
      final loan = home.loans.first;

      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          translations: AppTranslations(),
          locale: const Locale('en', 'US'),
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () =>
                    Get.to<void>(() => const LoanDetailPage(), arguments: loan),
                child: const Text('Open loan'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open loan'));
      await tester.pumpAndSettle();
      expect(find.textContaining(loan.reference), findsOneWidget);

      // Push a MaterialPageRoute with null arguments (like DocumentPreview).
      Navigator.of(tester.element(find.byType(LoanDetailPage))).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Child route')),
        ),
      );
      await tester.pumpAndSettle();
      // Trigger a rebuild on the underlying route while Get.arguments is null.
      home.loans.refresh();
      await tester.pumpAndSettle();

      Navigator.of(tester.element(find.text('Child route'))).pop();
      await tester.pumpAndSettle();

      expect(find.textContaining(loan.reference), findsOneWidget);
    },
  );

  testWidgets('PaymentWorkflowPage blocks WorkflowScaffold back while saving', (
    tester,
  ) async {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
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
    final pending = Completer<LoanPaymentEntity>();
    final repo = _PendingPaymentRepository(pending.future);
    Get.put<LoanRepository>(repo);
    Get.put(LocaleController());
    final home = Get.put(HomeController());
    await tester.runAsync(home.load);
    final loan = home.loans.first;
    final customer = home.customers.firstWhere((c) => c.id == loan.customerId);
    final installment = loan.installments.firstWhere((i) => !i.isPaid);

    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        home: Scaffold(
          body: FilledButton(
            onPressed: () => Get.to<void>(
              () => PaymentWorkflowPage(
                loan: loan,
                customer: customer,
                installment: installment,
              ),
            ),
            child: const Text('Start payment'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start payment'));
    await tester.pumpAndSettle();

    final review = find.text('Review payment →');
    await tester.ensureVisible(review);
    await tester.pumpAndSettle();
    await tester.tap(review);
    await tester.pumpAndSettle();

    final confirm = find.text('Confirm payment');
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pump();

    expect(find.text('Recording payment…'), findsOneWidget);

    // Tapping AppBar BackButton must honor PopScope(canPop: false).
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    expect(find.text('Recording payment…'), findsOneWidget);
    expect(find.text('Start payment'), findsNothing);

    pending.complete(
      LoanPaymentEntity(
        id: 'pay-1',
        requestId: 'req-1',
        loanId: loan.id,
        reference: 'RCP-1',
        amount: installment.balance,
        paymentDate: DateTime.now(),
        recordedBy: 'demo-officer',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Payment recorded'), findsOneWidget);
  });

  testWidgets('StaffPortrait renders initials fallback even with avatarUrl', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 3);
    final member = StaffMemberEntity(
      id: 'staff-1',
      fullName: 'Dara Sok',
      email: 'dara@example.kh',
      role: StaffRole.officer,
      isActive: true,
      createdAt: now,
      updatedAt: now,
      avatarUrl: 'http://127.0.0.1:1/missing.jpg',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: StaffPortrait(member, size: 48)),
      ),
    );
    expect(find.text('D'), findsOneWidget);
  });

  testWidgets(
    'PdfSchedulePages handles shrinking pages list while zoomed without RangeError',
    (tester) async {
      final pixel = Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x06,
        0x00,
        0x00,
        0x00,
        0x1F,
        0x15,
        0xC4,
        0x89,
        0x00,
        0x00,
        0x00,
        0x0A,
        0x49,
        0x44,
        0x41,
        0x54,
        0x78,
        0x9C,
        0x63,
        0x00,
        0x01,
        0x00,
        0x00,
        0x05,
        0x00,
        0x01,
        0x0D,
        0x0A,
        0x2D,
        0xB4,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ]);
      final twoPages = [
        PdfPreviewPageData(image: MemoryImage(pixel), width: 100, height: 100),
        PdfPreviewPageData(image: MemoryImage(pixel), width: 100, height: 100),
      ];
      final onePage = [
        PdfPreviewPageData(image: MemoryImage(pixel), width: 100, height: 100),
      ];

      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en', 'US'),
          home: Scaffold(body: PdfSchedulePages(pages: twoPages)),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Page 2'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zoom').last);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close zoom'), findsOneWidget);
      expect(find.text('Page 2'), findsWidgets);

      await tester.pumpWidget(
        GetMaterialApp(
          locale: const Locale('en', 'US'),
          home: Scaffold(body: PdfSchedulePages(pages: onePage)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('Close zoom'), findsNothing);
    },
  );

  testWidgets('DocumentPreview retry does not return a Future from setState', (
    tester,
  ) async {
    Get.testMode = true;
    var attempts = 0;
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        home: DocumentPreview(
          title: 'Test PDF',
          fileName: 'test.pdf',
          format: PdfPageFormat.a4,
          load: () async {
            attempts++;
            if (attempts == 1) throw Exception('boom');
            return Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not create the PDF.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(attempts, 2);
  });

  testWidgets(
    'EmployeeFormPage shows existing avatarBytes and enforces server max lengths',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime(2026, 12, 3);
      final member = StaffMemberEntity(
        id: 'staff-edit',
        fullName: 'Srey Mom',
        email: 'sreymom@example.kh',
        role: StaffRole.officer,
        isActive: true,
        createdAt: now,
        updatedAt: now,
        phone: '012 345 678',
        gender: 'female',
        dateOfBirth: DateTime(1995, 5, 5),
        address: 'Phnom Penh',
        jobTitle: 'Loan Officer',
        startDate: DateTime(2024, 1, 1),
        avatarBytes: Uint8List.fromList([
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
          0x00,
          0x00,
          0x00,
          0x0D,
          0x49,
          0x48,
          0x44,
          0x52,
          0x00,
          0x00,
          0x00,
          0x01,
          0x00,
          0x00,
          0x00,
          0x01,
          0x08,
          0x06,
          0x00,
          0x00,
          0x00,
          0x1F,
          0x15,
          0xC4,
          0x89,
          0x00,
          0x00,
          0x00,
          0x0A,
          0x49,
          0x44,
          0x41,
          0x54,
          0x78,
          0x9C,
          0x63,
          0x00,
          0x01,
          0x00,
          0x00,
          0x05,
          0x00,
          0x01,
          0x0D,
          0x0A,
          0x2D,
          0xB4,
          0x00,
          0x00,
          0x00,
          0x00,
          0x49,
          0x45,
          0x4E,
          0x44,
          0xAE,
          0x42,
          0x60,
          0x82,
        ]),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: EmployeeFormPage(member: member),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Change photo'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);

      final phone = find.byKey(const ValueKey('employee-phone'));
      await tester.ensureVisible(phone);
      await tester.enterText(phone, '0123456789012345678901234567890123');
      final save = find.byKey(const ValueKey('save-employee'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(
        find.text('Phone number must be 32 characters or fewer'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ActivityLogPage and EmployeesPage reactively load when manager auth arrives late',
    (tester) async {
      Get.testMode = true;
      final auth = Get.put(AuthService());
      final staffRepo = DemoStaffRepository();
      await staffRepo.create(
        const NewStaffMember(
          fullName: 'Late Auth Employee',
          email: 'late@example.kh',
          password: 'temporary123',
          role: StaffRole.officer,
        ),
      );
      Get.put<StaffRepository>(staffRepo);

      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en', 'US'),
          home: const ActivityLogPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Manager access required'), findsOneWidget);

      auth.currentUser.value = const StaffUserEntity(
        id: 'demo-manager',
        name: 'Manager',
        email: 'manager@demo.kh',
        role: StaffRole.manager,
      );
      await tester.pumpAndSettle();
      expect(find.text('Employee created'), findsOneWidget);

      auth.currentUser.value = null;
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.light,
          locale: const Locale('en', 'US'),
          home: const EmployeesPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Manager access is required.'), findsOneWidget);

      auth.currentUser.value = const StaffUserEntity(
        id: 'demo-manager',
        name: 'Manager',
        email: 'manager@demo.kh',
        role: StaffRole.manager,
      );
      await tester.pumpAndSettle();
      expect(find.text('Late Auth Employee'), findsOneWidget);
    },
  );

  test(
    'SupabaseLoanRepository.updateCustomerAvatar throws on 0-row RLS rejection',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test-key',
      );
      addTearDown(() async {
        await client.dispose();
        await server.close(force: true);
      });
      await client.auth.recoverSession(
        jsonEncode({
          'access_token':
              'header.eyJzdWIiOiJvZmYtMSIsImV4cCI6NDAwMDAwMDAwMH0.sig',
          'token_type': 'bearer',
          'expires_in': 3600,
          'refresh_token': 'refresh',
          'user': {
            'id': 'off-1',
            'aud': 'authenticated',
            'role': 'authenticated',
            'email': 'off@example.kh',
            'app_metadata': {},
            'user_metadata': {},
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
      server.listen((request) async {
        await request.drain<void>();
        // Simulate PostgREST PGRST116 when .single() receives 0 updated rows.
        request.response
          ..statusCode = HttpStatus.notAcceptable
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'code': 'PGRST116',
              'message': 'The result contains 0 rows',
            }),
          );
        await request.response.close();
      });

      final customer = CustomerEntity(
        id: 'cust-1',
        fullName: 'Sokha',
        gender: 'female',
        dateOfBirth: DateTime(1994, 5, 10),
        placeOfBirth: 'Kandal',
        address: 'Phnom Penh',
        phone: '012345678',
        latitude: 11.55,
        longitude: 104.92,
        officerId: 'off-1',
        photoPath: 'cust-1/off-1/old.jpg',
      );

      await expectLater(
        () => SupabaseLoanRepository(
          client: client,
        ).updateCustomerAvatar(customer),
        throwsA(isA<PostgrestException>()),
      );
    },
  );
}

class _PendingPaymentRepository extends DemoLoanRepository {
  _PendingPaymentRepository(this._pending);

  final Future<LoanPaymentEntity> _pending;

  @override
  Future<LoanPaymentEntity> recordPayment({
    required String loanId,
    required double amount,
    required DateTime paymentDate,
    required String requestId,
    required String reference,
  }) => _pending;
}
