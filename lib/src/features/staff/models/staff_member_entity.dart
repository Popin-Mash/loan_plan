import 'dart:typed_data';

import 'staff_role.dart';

class StaffMemberEntity {
  const StaffMemberEntity({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    this.employeeCode = '',
    this.phone = '',
    this.gender = '',
    this.dateOfBirth,
    this.nationalId = '',
    this.address = '',
    this.jobTitle = '',
    this.startDate,
    this.notes = '',
    this.avatarPath,
    this.avatarUrl,
    this.avatarBytes,
  });

  final String id;
  final String fullName;
  final String email;
  final StaffRole role;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String employeeCode;
  final String phone;
  final String gender;
  final DateTime? dateOfBirth;
  final String nationalId;
  final String address;
  final String jobTitle;
  final DateTime? startDate;
  final String notes;
  final String? avatarPath;
  final String? avatarUrl;
  final Uint8List? avatarBytes;
}
