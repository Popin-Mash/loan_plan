import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/pages/application_form_page.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/translations/app_translations.dart';

void main() {
  tearDown(Get.reset);

  Future<void> openForm(
    WidgetTester tester, {
    required Size size,
    Locale locale = const Locale('en', 'US'),
    double scale = 1,
    Widget page = const ApplicationFormPage(),
  }) async {
    Get.put(AuthService());
    Get.put<LoanRepository>(DemoLoanRepository());
    final home = Get.put(HomeController());
    await tester.runAsync(home.load);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      GetMaterialApp(
        locale: locale,
        translations: AppTranslations(),
        home: page,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the schedule preview uses the rate entered on the form', (
    tester,
  ) async {
    await openForm(tester, size: const Size(390, 860));
    final field = find.byKey(const Key('application-interest'));
    final preview = find.text('Preview repayment schedule');
    expect(tester.widget<TextFormField>(field).controller!.text, '0.25');

    await tester.enterText(field, '-1');
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(find.text('Schedule preview'), findsNothing);
    expect(
      find.text(
        'Enter a rate from 0 to 999.999999 with up to 6 decimal places.',
      ),
      findsOneWidget,
    );

    await tester.enterText(field, '១.២៥');
    expect(find.text('KHR · Cambodian riel (៛)'), findsOneWidget);
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(find.text('Daily · Interest 1.25% per installment'), findsOneWidget);
    expect(find.textContaining('Interest 12,500 ៛'), findsWidgets);
    expect(find.text('Total interest'), findsOneWidget);
    expect(find.text('250,000 ៛'), findsOneWidget);
  });

  testWidgets('desktop panels reflow and preserve edits when resized', (
    tester,
  ) async {
    await openForm(tester, size: const Size(1280, 900));
    final customer = find.text('Customer details');
    final loan = find.text('Loan terms');
    final field = find.byKey(const Key('application-interest'));
    expect(
      tester.getTopLeft(customer).dy,
      closeTo(tester.getTopLeft(loan).dy, 1),
    );
    expect(
      tester.getTopLeft(customer).dx,
      lessThan(tester.getTopLeft(loan).dx),
    );
    await tester.enterText(field, '1.25');
    await tester.pumpAndSettle();

    tester.view.physicalSize = const Size(390, 740);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(customer).dy,
      lessThan(tester.getTopLeft(loan).dy),
    );
    expect(tester.widget<TextFormField>(field).controller!.text, '1.25');
    expect(find.text('Save draft').hitTestable(), findsOneWidget);
  });

  testWidgets('product and customer selections survive refreshed records', (
    tester,
  ) async {
    await openForm(tester, size: const Size(1280, 900));
    final home = Get.find<HomeController>();
    final product = home.products.first;
    final customer = home.customers.first;
    final rate = find.byKey(const Key('application-interest'));
    await tester.enterText(rate, '1.25');

    home.products.assignAll([
      LoanProductEntity(
        id: product.id,
        name: 'Updated daily product',
        frequency: product.frequency,
        defaultTerm: product.defaultTerm,
        periodicRatePercent: 0.5,
      ),
      ...home.products.skip(1),
    ]);
    home.customers.assignAll([
      CustomerEntity(
        id: customer.id,
        fullName: 'Updated customer name',
        gender: customer.gender,
        dateOfBirth: customer.dateOfBirth,
        placeOfBirth: customer.placeOfBirth,
        address: customer.address,
        phone: customer.phone,
        latitude: customer.latitude,
        longitude: customer.longitude,
        officerId: customer.officerId,
      ),
      ...home.customers.skip(1),
    ]);
    tester.view.physicalSize = const Size(1200, 850);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Updated daily product'), findsWidgets);
    expect(find.text('Updated customer name'), findsWidgets);
    expect(tester.widget<TextFormField>(rate).controller!.text, '1.25');

    await tester.tap(
      find.textContaining('Updated daily product').hitTestable(),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Weekly Trade').hitTestable(), findsOneWidget);

    home.products.removeWhere((entry) => entry.id == product.id);
    await tester.pumpAndSettle();
    expect(find.textContaining('Weekly Trade').hitTestable(), findsNothing);
    final preview = find.text('Preview repayment schedule');
    await tester.ensureVisible(preview);
    await tester.tap(preview);
    await tester.pumpAndSettle();

    expect(find.textContaining('Updated daily product'), findsNothing);
    expect(find.text('Select a loan product'), findsOneWidget);
    expect(find.text('Schedule preview'), findsNothing);
  });

  testWidgets('320px Khmer form and preview reflow at 200% text', (
    tester,
  ) async {
    await openForm(
      tester,
      size: const Size(320, 740),
      locale: const Locale('km', 'KH'),
      scale: 2,
    );
    final semantics = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();

    final newCustomer = find.text('អតិថិជនថ្មី');
    await tester.ensureVisible(newCustomer);
    await tester.pumpAndSettle();
    await tester.tap(newCustomer);
    await tester.pumpAndSettle();
    expect(find.text('ឈ្មោះពេញ'), findsOneWidget);
    expect(find.text('ថតរូបមុខ'), findsOneWidget);
    expect(find.text('កំណត់ទីតាំង'), findsOneWidget);
    final existingCustomer = find.text('អតិថិជនមានស្រាប់');
    await tester.ensureVisible(existingCustomer);
    await tester.pumpAndSettle();
    await tester.tap(existingCustomer);
    await tester.pumpAndSettle();

    final preview = find.text('មើលតារាងសងប្រាក់ជាមុន');
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await tester.tap(preview);
    await tester.pumpAndSettle();
    expect(find.text('តារាងសងប្រាក់ជាមុន'), findsOneWidget);
    expect(find.text('ប្រាក់ត្រូវសងសរុប'), findsOneWidget);
  });

  testWidgets('the fixed footer saves a draft with the edited rate', (
    tester,
  ) async {
    await openForm(
      tester,
      size: const Size(390, 740),
      page: Scaffold(
        body: TextButton(
          onPressed: () => Get.to<void>(() => const ApplicationFormPage()),
          child: const Text('Open application form'),
        ),
      ),
    );
    await tester.tap(find.text('Open application form'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('application-interest'));
    await tester.ensureVisible(field);
    await tester.enterText(field, '0.75');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();
    final drafts = (await Get.find<LoanRepository>().applications()).where(
      (item) => item.status == ApplicationStatus.draft,
    );
    expect(drafts.single.periodicRatePercent, .75);
    expect(find.text('Open application form'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });
}
