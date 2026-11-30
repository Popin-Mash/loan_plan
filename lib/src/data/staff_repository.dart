import 'dart:typed_data';

import '../models/entities.dart';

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

abstract class StaffRepository {
  Future<List<StaffMemberEntity>> list();
  Future<void> create(NewStaffMember member);
  Future<void> update(String id, StaffMemberChanges changes);

  /// Hard-deletes unused accounts. Accounts referenced by financial or audit
  /// records are deactivated by the server so their history remains valid.
  Future<void> delete(String id);
}
