import 'dart:typed_data';

import 'staff_role.dart';

class StaffMemberChanges {
  const StaffMemberChanges({
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    this.password = '',
    this.phone = '',
    this.gender = '',
    this.dateOfBirth,
    this.nationalId = '',
    this.address = '',
    this.jobTitle = '',
    this.startDate,
    this.notes = '',
    this.avatarBytes,
    this.avatarExtension = 'jpg',
    this.removeAvatar = false,
  });

  final String fullName;
  final String email;
  final StaffRole role;
  final bool isActive;
  final String password;
  final String phone;
  final String gender;
  final DateTime? dateOfBirth;
  final String nationalId;
  final String address;
  final String jobTitle;
  final DateTime? startDate;
  final String notes;
  final Uint8List? avatarBytes;
  final String avatarExtension;
  final bool removeAvatar;
}
