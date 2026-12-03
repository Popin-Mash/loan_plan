import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/data/demo_staff_repository.dart';
import 'package:loan_plan/src/data/staff_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/features/staff/pages/employees_page.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/theme/app_theme.dart';

void main() {
  tearDown(Get.reset);

  testWidgets(
    'employees page renders table list, sorts, filters, and shows row details',
    (tester) async {
      final auth = Get.put(AuthService());
      auth.currentUser.value = const StaffUserEntity(
        id: 'demo-manager',
        name: 'Sophea Demo Manager',
        email: 'manager@demo.kh',
        role: StaffRole.manager,
      );
      final repository = DemoStaffRepository();
      Get.put<StaffRepository>(repository);

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        GetMaterialApp(theme: AppTheme.light, home: const EmployeesPage()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Employee ↑'), findsOneWidget);
      expect(find.text('Role'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Code'), findsOneWidget);
      expect(find.text('Phone'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Vannak Demo Officer'), findsOneWidget);
      expect(find.text('Sophea Demo Manager (you)'), findsOneWidget);
      expect(find.text('2 employees'), findsOneWidget);

      // Sort descending flips order.
      final managerBefore = tester
          .getTopLeft(find.text('Sophea Demo Manager (you)'))
          .dy;
      final officerBefore = tester
          .getTopLeft(find.text('Vannak Demo Officer'))
          .dy;
      expect(managerBefore, lessThan(officerBefore));

      await tester.tap(find.text('Employee ↑'));
      await tester.pumpAndSettle();
      expect(find.text('Employee ↓'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Vannak Demo Officer')).dy,
        lessThan(
          tester.getTopLeft(find.text('Sophea Demo Manager (you)')).dy,
        ),
      );

      // Summary filter for Managers narrows the table.
      await tester.tap(find.text('Managers'));
      await tester.pumpAndSettle();
      expect(find.text('Sophea Demo Manager (you)'), findsOneWidget);
      expect(find.text('Vannak Demo Officer'), findsNothing);
      expect(find.text('Showing 1 of 2 employees'), findsOneWidget);

      // Tapping Managers again clears back to All.
      await tester.tap(find.text('Managers'));
      await tester.pumpAndSettle();
      expect(find.text('Vannak Demo Officer'), findsOneWidget);

      // Tapping an employee row opens details sheet with edit/delete actions.
      await tester.tap(find.text('Vannak Demo Officer'));
      await tester.pumpAndSettle();
      expect(find.text('Staff ID'), findsOneWidget);
      expect(find.text('demo-officer'), findsOneWidget);
      expect(find.text('Edit employee'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      Navigator.of(tester.element(find.text('Edit employee'))).pop();
      await tester.pumpAndSettle();

      // Search with no match shows clear filters button.
      await tester.enterText(find.byType(TextField), 'no-such-person');
      await tester.pumpAndSettle();
      expect(find.text('No employees match your filters.'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('Vannak Demo Officer'), findsOneWidget);

      // Desktop layout fits all columns without horizontal scroll hint.
      tester.view.physicalSize = const Size(1280, 900);
      await tester.pumpAndSettle();
      expect(
        find.text('Tap a row for details • Swipe for more columns'),
        findsNothing,
      );
    },
  );
}
