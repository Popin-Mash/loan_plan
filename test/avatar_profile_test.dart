import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/demo_staff_repository.dart';
import 'package:loan_plan/src/data/staff_repository.dart';
import 'package:loan_plan/src/models/entities.dart';

void main() {
  test('employee avatar is saved, replaced, and removed', () async {
    final repository = DemoStaffRepository();
    final firstPhoto = Uint8List.fromList([1, 2, 3]);
    await repository.create(
      NewStaffMember(
        fullName: 'Srey Mom',
        email: 'sreymom@example.kh',
        password: 'temporary123',
        role: StaffRole.officer,
        avatarBytes: firstPhoto,
      ),
    );
    var member = (await repository.list()).singleWhere(
      (item) => item.email == 'sreymom@example.kh',
    );
    expect(member.avatarBytes, firstPhoto);

    await repository.update(
      member.id,
      const StaffMemberChanges(
        fullName: 'Srey Mom',
        email: 'sreymom@example.kh',
        role: StaffRole.officer,
        isActive: true,
        removeAvatar: true,
      ),
    );
    member = (await repository.list()).singleWhere(
      (item) => item.email == 'sreymom@example.kh',
    );
    expect(member.avatarBytes, isNull);
  });

  test(
    'customer avatar is updated independently of the loan history',
    () async {
      final repository = DemoLoanRepository();
      final customer = (await repository.customers()).first;
      final photo = Uint8List.fromList([4, 5, 6]);

      await repository.updateCustomerAvatar(customer, photoBytes: photo);
      var updated = (await repository.customers()).firstWhere(
        (item) => item.id == customer.id,
      );
      expect(updated.photoBytes, photo);

      await repository.updateCustomerAvatar(updated);
      updated = (await repository.customers()).firstWhere(
        (item) => item.id == customer.id,
      );
      expect(updated.photoBytes, isNull);
      expect(updated.photoPath, isNull);
    },
  );
}
