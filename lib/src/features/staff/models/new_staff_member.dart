import 'dart:typed_data';

import 'staff_role.dart';

class NewStaffMember {
  const NewStaffMember({
    required this.fullName,
    required this.email,
    required this.password,
    required this.role,
    this.phone = '',
    this.gender = '',
    this.dateOfBirth,
    this.nationalId = '',
    this.address = '',
    this.jobTitle = '',
    this.startDate,
    this.notes = '',
    this.isActive = true,
    this.avatarBytes,
    this.avatarExtension = 'jpg',
  });

  final String fullName;
  final String email;
  final String password;
  final StaffRole role;
  final String phone;
  final String gender;
  final DateTime? dateOfBirth;
  final String nationalId;
  final String address;
  final String jobTitle;
  final DateTime? startDate;
  final String notes;
  final bool isActive;
  final Uint8List? avatarBytes;
  final String avatarExtension;
}
