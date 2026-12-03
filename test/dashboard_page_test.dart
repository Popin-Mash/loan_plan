import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/controllers/locale_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/features/home/pages/home_page.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/translations/app_translations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    Get.put(AuthService());
    Get.put<LoanRepository>(DemoLoanRepository());
    Get.put(LocaleController());
  });

  tearDown(Get.reset);

  Future<HomeController> openDashboard(
    WidgetTester tester, {
    required Size size,
    double textScale = 1,
    Locale locale = const Locale('en', 'US'),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final controller = Get.put(HomeController());
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: locale,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF075E54)),
          inputDecorationTheme: const InputDecorationTheme(filled: true),
        ),
        home: const HomePage(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('desktop aligns metrics and keeps filters on resize', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = await openDashboard(tester, size: const Size(1280, 900));

    const desktopNavigation = ValueKey('desktop-navigation');
    expect(find.byKey(desktopNavigation), findsOneWidget);
    expect(tester.getSize(find.byKey(desktopNavigation)).width, 160);
    expect(
      tester.getTopLeft(find.text('Total disbursed')).dy,
      closeTo(tester.getTopLeft(find.text('Outstanding principal')).dy, 1),
    );
    expect(
      tester.getTopLeft(find.text('Collected on report date')).dy,
      greaterThan(tester.getTopLeft(find.text('Total disbursed')).dy),
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    semantics.dispose();

    final applicationsLabel = find.descendant(
      of: find.byKey(desktopNavigation),
      matching: find.text('Applications'),
    );
    for (var tab = 0; tab < 10; tab++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (Focus.of(tester.element(applicationsLabel)).hasPrimaryFocus) break;
    }
    expect(Focus.of(tester.element(applicationsLabel)).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(controller.selectedTab.value, 1);
    final dashboardLabel = find.descendant(
      of: find.byKey(desktopNavigation),
      matching: find.text('Dashboard'),
    );
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(Focus.of(tester.element(dashboardLabel)).hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(controller.selectedTab.value, 0);

    expect(find.text('KHR · Cambodian riel'), findsOneWidget);
    expect(controller.currencyFilter.value, LoanCurrency.khr);

    tester.view.physicalSize = const Size(390, 850);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(desktopNavigation), findsNothing);
    expect(controller.currencyFilter.value, LoanCurrency.khr);
    expect(
      tester.getTopLeft(find.text('Total disbursed')).dy,
      closeTo(tester.getTopLeft(find.text('Outstanding principal')).dy, 1),
    );
    expect(
      tester.getTopLeft(find.text('Total disbursed')).dx,
      lessThan(tester.getTopLeft(find.text('Outstanding principal')).dx),
    );
    expect(controller.currencyFilter.value, LoanCurrency.khr);
    await tester.scrollUntilVisible(
      find.text('Find customer'),
      180,
      scrollable: find.descendant(
        of: find.byKey(const PageStorageKey('dashboard-scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    final findCustomer = find.text('Find customer');
    await Scrollable.ensureVisible(tester.element(findCustomer), alignment: .6);
    await tester.pumpAndSettle();
    await tester.tap(findCustomer.hitTestable());
    await tester.pumpAndSettle();
    expect(controller.selectedTab.value, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('mobile dashboard shows a follow-up action after the trend', (
    tester,
  ) async {
    final controller = await openDashboard(tester, size: const Size(390, 850));
    final dashboard = find.byKey(const PageStorageKey('dashboard-scroll'));
    final followUp = find.textContaining('Follow up');

    await tester.scrollUntilVisible(
      followUp,
      240,
      scrollable: find.descendant(
        of: dashboard,
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();

    expect(followUp, findsOneWidget);
    expect(
      tester.getTopLeft(followUp).dy,
      greaterThan(tester.getTopLeft(find.text('Scheduled and collected')).dy),
    );
    await tester.tap(find.textContaining('View collections'));
    expect(controller.selectedTab.value, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('320px layout keeps navigation and date filter at 200% text', (
    tester,
  ) async {
    final controller = await openDashboard(
      tester,
      size: const Size(320, 740),
      textScale: 2,
      locale: const Locale('km', 'KH'),
    );

    expect(find.byTooltip('Open navigation menu'), findsOneWidget);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer).hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Drawer).hitTestable(), findsNothing);

    final reportingPeriod = find.text('report_period'.tr);
    await tester.scrollUntilVisible(
      reportingPeriod,
      160,
      scrollable: find.descendant(
        of: find.byKey(const PageStorageKey('dashboard-scroll')),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(reportingPeriod);
    await tester.pumpAndSettle();
    final picker = find.byType(DateRangePickerDialog);
    final fields = find.descendant(
      of: picker,
      matching: find.byType(TextField),
    );
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.first, '11/01/2026');
    await tester.enterText(fields.last, '11/15/2026');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(picker, findsNothing);
    expect(controller.startDate.value, DateTime(2026, 11, 1));
    expect(controller.endDate.value, DateTime(2026, 11, 15));
    expect(tester.takeException(), isNull);
  });
}
