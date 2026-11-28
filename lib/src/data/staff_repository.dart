import '../models/entities.dart';

class NewStaffMember {
  const NewStaffMember({
    required this.fullName,
    required this.email,
    required this.password,
    required this.role,
  });

  final String fullName;
  final String email;
  final String password;
  final StaffRole role;
}

class StaffMemberChanges {
  const StaffMemberChanges({
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    this.password = '',
  });

  final String fullName;
  final String email;
  final StaffRole role;
  final bool isActive;
  final String password;
}

abstract class StaffRepository {
  Future<List<StaffMemberEntity>> list();
  Future<void> create(NewStaffMember member);
  Future<void> update(String id, StaffMemberChanges changes);

  /// Hard-deletes unused accounts. Accounts referenced by financial or audit
  /// records are deactivated by the server so their history remains valid.
  Future<void> delete(String id);
}
