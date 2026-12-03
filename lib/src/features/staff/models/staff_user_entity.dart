import 'staff_role.dart';

class StaffUserEntity {
  const StaffUserEntity({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
  });

  final String id;
  final String name;
  final String email;
  final StaffRole role;
}
