import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/features/applications/models/registration_pdf_details.dart';
import 'package:loan_plan/src/features/applications/pages/application_form_page.dart';
import 'package:loan_plan/src/features/applications/pages/registration_pdf_details_page.dart';
import 'package:loan_plan/src/routes/app_routes.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/translations/app_translations.dart';
import 'package:loan_plan/src/widgets/document_preview.dart';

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
        getPages: AppRoutes.pages,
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
    await tester.enterText(
      find.byKey(const Key('application-administration-fee')),
      '20000',
    );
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

  testWidgets(
    'submitting a borrower registration saves one application and opens its PDF',
    (tester) async {
      await openForm(
        tester,
        size: const Size(900, 800),
        page: const ApplicationFormPage(
          startWithNewCustomer: true,
          guided: true,
        ),
      );
      Get.find<AuthService>().currentUser.value = const StaffUserEntity(
        id: 'demo-manager',
        name: 'Demo Manager',
        email: 'manager@example.com',
        role: StaffRole.manager,
      );
      await tester.pumpAndSettle();
      final home = Get.find<HomeController>();
      final customerCount = home.customers.length;
      final applicationCount = home.applications.length;
      Finder field(String label) =>
          find.widgetWithText(TextFormField, '$label *');

      await tester.enterText(field('Full name'), 'New Borrower');
      await tester.enterText(field('Place of birth'), 'Phnom Penh');
      await tester.enterText(field('Phone number'), '012345678');
      expect(field('Current address'), findsNothing);
      expect(find.text('Current address *'), findsOneWidget);

      final continueButton = find.text('Continue →');
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton.hitTestable());
      await tester.pumpAndSettle();
      expect(
        find.text('Enter at least one current address field.'),
        findsOneWidget,
      );

      // Expand the collapsible optional Co-borrower section.
      final coSection = find.text('2. Co-borrower');
      await tester.ensureVisible(coSection);
      await tester.tap(coSection.hitTestable());
      await tester.pumpAndSettle();

      final coName = find.byKey(const ValueKey(RegistrationField.coName));
      await tester.ensureVisible(coName);
      await tester.enterText(coName, 'Co Borrower');
      final commune = find.byKey(
        const ValueKey((
          RegistrationAddress.current,
          RegistrationAddressPart.commune,
        )),
      );
      await tester.ensureVisible(commune);
      await tester.enterText(commune, 'Tuek Thla');
      final district = find.byKey(
        const ValueKey((
          RegistrationAddress.current,
          RegistrationAddressPart.district,
        )),
      );
      await tester.ensureVisible(district);
      await tester.enterText(district, 'Sen Sok');
      final province = find.byKey(
        const ValueKey((
          RegistrationAddress.current,
          RegistrationAddressPart.province,
        )),
      );
      await tester.ensureVisible(province);
      await tester.enterText(province, 'Phnom Penh');
      await tester.pumpAndSettle();
      expect(
        find.text('Enter at least one current address field.'),
        findsNothing,
      );
      tester.view.physicalSize = const Size(390, 820);
      await tester.pumpAndSettle();
      final coNameInput = find.descendant(
        of: coName,
        matching: find.byType(EditableText),
      );
      expect(
        tester.widget<EditableText>(coNameInput).controller.text,
        'Co Borrower',
      );
      expect(find.text('Create draft PDF (do not save)'), findsNothing);
      await tester.ensureVisible(continueButton);
      await tester.tap(continueButton.hitTestable());
      await tester.pumpAndSettle();

      final location = find
          .ancestor(
            of: find.text('Set location'),
            matching: find.byType(InkWell),
          )
          .first;
      await Scrollable.ensureVisible(tester.element(location), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(location);
      await tester.pumpAndSettle();
      await tester.tap(find.text('USE PIN'));
      await tester.pumpAndSettle();

      const picker = MethodChannel('plugins.flutter.io/image_picker');
      final messenger = tester.binding.defaultBinaryMessenger;
      var pickedPhoto = false;
      messenger.setMockMethodCallHandler(picker, (_) async {
        pickedPhoto = true;
        return File('assets/branding/cash_loan_logo.png').absolute.path;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(picker, null));

      final photo = find.text('Take face photo');
      await Scrollable.ensureVisible(tester.element(photo), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(photo.hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(pickedPhoto, isTrue);
      final retake = find.text('Retake face photo');
      for (
        var attempt = 0;
        attempt < 20 && retake.evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.text('The camera could not be opened.'), findsNothing);
      expect(retake, findsOneWidget);

      final terms = find.text('Continue to loan terms →');
      await tester.tap(terms.hitTestable());
      await tester.pumpAndSettle();
      final amount = find.widgetWithText(
        TextFormField,
        'Requested principal *',
      );
      await tester.ensureVisible(amount);
      await tester.enterText(amount, '2000000');
      await tester.tap(find.text('Review application →').hitTestable());
      await tester.pumpAndSettle();
      final consent = find.byType(CheckboxListTile);
      await Scrollable.ensureVisible(tester.element(consent), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(consent.hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit →').hitTestable());
      await tester.pumpAndSettle();

      final repository = home.repository;
      final customers = await repository.customers();
      final applications = await repository.applications();
      expect(customers, hasLength(customerCount + 1));
      expect(applications, hasLength(applicationCount + 1));
      final borrower = customers.singleWhere(
        (item) => item.fullName == 'New Borrower',
      );
      expect(borrower.address, 'Tuek Thla, Sen Sok, Phnom Penh');
      final saved = applications.singleWhere(
        (item) => item.customerId == borrower.id,
      );
      expect(saved.status, ApplicationStatus.submitted);
      expect(saved.requestedPrincipal, 2000000);
      final details = await repository.applicationFormDetails(saved.id);
      expect(details?.fields[RegistrationField.coName], 'Co Borrower');
      expect(
        details?.addresses[RegistrationAddress.current]?[RegistrationAddressPart
            .commune],
        'Tuek Thla',
      );

      await tester.tap(find.text('View loan application form').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final preview = tester.widget<DocumentPreview>(
        find.byType(DocumentPreview),
      );
      expect(preview.fileName, '${saved.reference}-loan-application.pdf');
      expect(preview.enablePageZoom, isTrue);
      expect(preview.allowExport, isTrue);
      expect(find.byType(RegistrationPdfDetailsPage), findsNothing);
      expect(await repository.customers(), hasLength(customerCount + 1));
      expect(await repository.applications(), hasLength(applicationCount + 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('application details validate, save and reload with a draft', (
    tester,
  ) async {
    await openForm(
      tester,
      size: const Size(1100, 850),
      page: Scaffold(
        body: TextButton(
          onPressed: () async {
            final home = Get.find<HomeController>();
            final customer = home.customers.first;
            final apps = await home.repository.applications();
            final draft = apps.firstWhereOrNull(
              (app) => app.status == ApplicationStatus.draft,
            );
            Get.to<void>(
              () => ApplicationFormPage(
                existingCustomer: customer,
                draft: draft,
                guided: draft != null,
              ),
            );
          },
          child: const Text('Open application details test'),
        ),
      ),
    );
    final open = find.text('Open application details test');
    final edit = find.text('Edit application details');
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.ensureVisible(edit);
    await tester.tap(edit.hitTestable());
    await tester.pumpAndSettle();

    final coBirthDate = find.byKey(
      const ValueKey(RegistrationField.coBirthDate),
    );
    await tester.ensureVisible(coBirthDate);
    await tester.enterText(coBirthDate, '31/02/2000');
    await tester.tap(find.text('Use details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Check the format'), findsOneWidget);
    await tester.enterText(coBirthDate, '១៦/០៧/១៩៩៤');
    final purpose = find.byKey(const ValueKey(RegistrationField.purpose));
    await tester.ensureVisible(purpose);
    await tester.enterText(purpose, 'សម្ភារៈការងារ');
    final income = find.byKey(const ValueKey(RegistrationField.borrowerIncome));
    await tester.ensureVisible(income);
    await tester.enterText(income, '១,២៥០,០០០ ៛');
    await tester.tap(find.text('Use details'));
    await tester.pumpAndSettle();
    final fee = find.byKey(const Key('application-administration-fee'));
    await tester.ensureVisible(fee);
    await tester.enterText(fee, '-5000');
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a non-negative whole riel amount.'),
      findsOneWidget,
    );
    await tester.enterText(fee, '២៥,០០០ ៛');
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 4));
    final repository = Get.find<LoanRepository>();
    final draft = (await repository.applications()).singleWhere(
      (app) => app.status == ApplicationStatus.draft,
    );
    final saved = await repository.applicationFormDetails(draft.id);
    expect(saved?.fields[RegistrationField.purpose], 'សម្ភារៈការងារ');
    expect(saved?.fields[RegistrationField.coBirthDate], '16/07/1994');
    expect(saved?.fields[RegistrationField.borrowerIncome], '1250000');
    expect(saved?.fields[RegistrationField.adminFee], '25000');

    await tester.pumpAndSettle();
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(fee).controller?.text, '25000');
    await tester.ensureVisible(edit);
    await tester.tap(edit.hitTestable());
    await tester.pumpAndSettle();
    final details = tester.widget<RegistrationPdfDetailsPage>(
      find.byType(RegistrationPdfDetailsPage),
    );
    expect(details.initial.fields[RegistrationField.purpose], 'សម្ភារៈការងារ');
  });

  testWidgets(
    'submitting a revised draft preserves the application reference',
    (tester) async {
      await openForm(
        tester,
        size: const Size(1100, 850),
        page: Scaffold(
          body: TextButton(
            onPressed: () async {
              final home = Get.find<HomeController>();
              final customer = home.customers.first;
              final draft = await home.repository.createApplication(
                NewApplication(
                  customer: customer,
                  productId: home.products.first.id,
                  principal: 2000000,
                  currency: LoanCurrency.khr,
                  term: 12,
                  periodicRatePercent: .5,
                  submitNow: false,
                  createCustomer: false,
                ),
              );
              Get.to<void>(
                () => ApplicationFormPage(
                  existingCustomer: customer,
                  draft: draft,
                  guided: true,
                ),
              );
            },
            child: const Text('Open saved draft'),
          ),
        ),
      );
      Get.find<AuthService>().currentUser.value = const StaffUserEntity(
        id: 'demo-manager',
        name: 'Demo Manager',
        email: 'manager@example.com',
        role: StaffRole.manager,
      );
      await tester.tap(find.text('Open saved draft'));
      await tester.pumpAndSettle();
      final repository = Get.find<LoanRepository>();
      final draft = (await repository.applications()).first;
      final customerCount = (await repository.customers()).length;

      final interest = find.byKey(const Key('application-interest'));
      await tester.ensureVisible(interest);
      await tester.enterText(interest, '0.75');
      await tester.tap(find.text('Review application →').hitTestable());
      await tester.pumpAndSettle();
      final consent = find.byType(CheckboxListTile);
      await Scrollable.ensureVisible(tester.element(consent), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(consent.hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submit →').hitTestable());
      await tester.pumpAndSettle();

      final stored = (await repository.applications()).firstWhere(
        (app) => app.id == draft.id,
      );
      expect(stored.status, ApplicationStatus.submitted);
      expect(stored.periodicRatePercent, .75);
      expect(await repository.customers(), hasLength(customerCount));

      await tester.tap(find.text('View loan application form').hitTestable());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final preview = tester.widget<DocumentPreview>(
        find.byType(DocumentPreview),
      );
      expect(preview.fileName, '${draft.reference}-loan-application.pdf');
    },
  );

  testWidgets(
    'guided new borrower uses structured current address for location step without duplicate field',
    (tester) async {
      await openForm(
        tester,
        size: const Size(900, 800),
        page: const ApplicationFormPage(
          startWithNewCustomer: true,
          guided: true,
        ),
      );
      Finder field(String label) =>
          find.widgetWithText(TextFormField, '$label *');

      expect(field('Current address'), findsNothing);
      await tester.enterText(field('Full name'), 'Sokha Dara');
      await tester.enterText(field('Place of birth'), 'Kandal');
      await tester.enterText(field('Phone number'), '012998877');
      final village = find.byKey(
        const ValueKey((
          RegistrationAddress.current,
          RegistrationAddressPart.village,
        )),
      );
      await tester.ensureVisible(village);
      await tester.enterText(village, 'Phum 1');
      final province = find.byKey(
        const ValueKey((
          RegistrationAddress.current,
          RegistrationAddressPart.province,
        )),
      );
      await tester.ensureVisible(province);
      await tester.enterText(province, 'Phnom Penh');

      final next = find.text('Continue →');
      await tester.ensureVisible(next);
      await tester.tap(next.hitTestable());
      await tester.pumpAndSettle();

      expect(find.text('Location and photo'), findsOneWidget);
      expect(find.text('Phum 1, Phnom Penh'), findsOneWidget);
      // Step indicator allows jumping back to completed step 1 (Borrower).
      final borrowerStep = find.text('Borrower');
      expect(borrowerStep, findsOneWidget);
      await tester.tap(borrowerStep);
      await tester.pumpAndSettle();
      expect(find.text('Borrower details'), findsOneWidget);
    },
  );
}
