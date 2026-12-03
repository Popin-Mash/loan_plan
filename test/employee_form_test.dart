import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/features/staff/pages/employee_form_page.dart';
import 'package:loan_plan/src/theme/app_theme.dart';

void main() {
  testWidgets('new employee form returns the complete profile', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    EmployeeFormResult? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  saved = await Navigator.of(context).push<EmployeeFormResult>(
                    MaterialPageRoute(builder: (_) => const EmployeeFormPage()),
                  );
                },
                child: const Text('Open form'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
    expect(find.text('Register new employee'), findsOneWidget);
    expect(find.text('Assigned automatically on save'), findsOneWidget);

    Future<void> enter(Key key, String value) async {
      final finder = find.byKey(key);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.enterText(finder, value);
    }

    await enter(const ValueKey('employee-name'), 'Srey Mom');
    await enter(const ValueKey('employee-phone'), '012 345 678');
    await enter(const ValueKey('employee-address'), 'Phnom Penh, Cambodia');
    await enter(const ValueKey('employee-job-title'), 'Loan Officer');
    await enter(const ValueKey('employee-email'), 'sreymom@example.kh');
    await enter(const ValueKey('employee-password'), 'Temporary#123');
    await enter(const ValueKey('employee-confirm-password'), 'Temporary#123');

    final save = find.byKey(const ValueKey('save-employee'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.fullName, 'Srey Mom');
    expect(saved!.phone, '012 345 678');
    expect(saved!.jobTitle, 'Loan Officer');
    expect(saved!.email, 'sreymom@example.kh');
    expect(saved!.role, StaffRole.officer);
    expect(saved!.isActive, isTrue);
  });
}
