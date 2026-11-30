import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/data/demo_staff_repository.dart';
import 'package:loan_plan/src/data/staff_repository.dart';
import 'package:loan_plan/src/models/entities.dart';

void main() {
  test(
    'manager can create, change role, deactivate, and delete staff',
    () async {
      final repository = DemoStaffRepository();
      await repository.create(
        const NewStaffMember(
          fullName: 'Srey Mom',
          email: 'sreymom@example.kh',
          password: 'temporary123',
          role: StaffRole.officer,
        ),
      );
      var employee = (await repository.list()).singleWhere(
        (item) => item.email == 'sreymom@example.kh',
      );
      expect(employee.role, StaffRole.officer);
      expect(employee.employeeCode, 'EMP-003');

      await repository.create(
        const NewStaffMember(
          fullName: 'Dara Sok',
          email: 'darasok@example.kh',
          password: 'temporary123',
          role: StaffRole.officer,
        ),
      );
      expect(
        (await repository.list())
            .singleWhere((item) => item.email == 'darasok@example.kh')
            .employeeCode,
        'EMP-004',
      );

      await repository.update(
        employee.id,
        const StaffMemberChanges(
          fullName: 'Srey Mom Manager',
          email: 'sreymom@example.kh',
          role: StaffRole.manager,
          isActive: false,
        ),
      );
      employee = (await repository.list()).singleWhere(
        (item) => item.id == employee.id,
      );
      expect(employee.role, StaffRole.manager);
      expect(employee.isActive, isFalse);
      expect(employee.employeeCode, 'EMP-003');

      await repository.delete(employee.id);
      expect(
        (await repository.list()).where((item) => item.id == employee.id),
        isEmpty,
      );
    },
  );
}
