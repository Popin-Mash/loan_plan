import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/controllers/locale_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/demo_staff_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/data/staff_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/features/staff/pages/activity_log_page.dart';
import 'package:loan_plan/src/features/home/pages/home_page.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/theme/app_theme.dart';
import 'package:loan_plan/src/translations/app_translations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(Get.reset);

  testWidgets('loan officers cannot open the manager activity log', (
    tester,
  ) async {
    final auth = Get.put(AuthService());
    auth.currentUser.value = const StaffUserEntity(
      id: 'demo-officer',
      name: 'Sample Officer',
      email: 'officer@example.test',
      role: StaffRole.officer,
    );
    await tester.pumpWidget(GetMaterialApp(home: const ActivityLogPage()));
    await tester.pumpAndSettle();
    expect(find.text('Manager access required'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('manager can open and filter activity from compact More tab', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 820);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final auth = Get.put(AuthService());
    auth.currentUser.value = const StaffUserEntity(
      id: 'demo-manager',
      name: 'Sample Manager',
      email: 'manager@example.test',
      role: StaffRole.manager,
    );
    Get.put<LoanRepository>(DemoLoanRepository());
    Get.put(LocaleController());
    Get.put<StaffRepository>(_SampleActivityRepository());
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.light,
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        home: const HomePage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    HomeController.ensure().selectedTab.value = 4;
    await tester.pumpAndSettle();
    expect(find.text('manager@example.test'), findsOneWidget);

    await tester.tap(find.text('Activity log'));
    await tester.pumpAndSettle();
    expect(find.byType(ActivityLogPage), findsOneWidget);
    expect(find.text('Payment recorded'), findsOneWidget);
    expect(find.text('Employee created'), findsOneWidget);

    await tester.ensureVisible(find.text('Employees'));
    await tester.tap(find.text('Employees'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 1 of 2 events'), findsOneWidget);
    expect(find.text('Payment recorded'), findsNothing);
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pumpAndSettle();
    expect(find.text('No matching activity'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 2 of 2 events'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _SampleActivityRepository extends DemoStaffRepository {
  @override
  Future<List<StaffAuditEvent>> auditEvents() async => [
    StaffAuditEvent(
      action: 'create_employee',
      entityType: 'staff_profile',
      actor: 'Sample Manager',
      actorEmail: 'manager@example.test',
      createdAt: DateTime(2026, 12, 3),
      details: const {'email': 'officer@example.test', 'is_active': true},
    ),
    StaffAuditEvent(
      action: 'record_payment',
      entityType: 'loan_payment',
      actor: 'Sample Officer',
      actorEmail: 'officer@example.test',
      createdAt: DateTime(2026, 12, 2),
      details: const {'amount': 10000},
    ),
  ];
}
