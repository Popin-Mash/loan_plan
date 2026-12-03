import 'dart:typed_data';

import 'staff_role.dart';

class EmployeeFormResult {
  const EmployeeFormResult({
    required this.fullName,
    required this.email,
    required this.password,
    required this.role,
    required this.isActive,
    required this.phone,
    required this.gender,
    required this.dateOfBirth,
    required this.nationalId,
    required this.address,
    required this.jobTitle,
    required this.startDate,
    required this.notes,
    this.avatarBytes,
    this.avatarExtension = 'jpg',
    this.removeAvatar = false,
  });

  final String fullName;
  final String email;
  final String password;
  final StaffRole role;
  final bool isActive;
  final String phone;
  final String gender;
  final DateTime dateOfBirth;
  final String nationalId;
  final String address;
  final String jobTitle;
  final DateTime startDate;
  final String notes;
  final Uint8List? avatarBytes;
  final String avatarExtension;
  final bool removeAvatar;
}
