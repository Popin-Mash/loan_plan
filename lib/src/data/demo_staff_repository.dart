import 'package:uuid/uuid.dart';

import '../models/entities.dart';
import 'staff_repository.dart';

class DemoStaffRepository implements StaffRepository {
  DemoStaffRepository() {
    final now = DateTime.now();
    _members.addAll([
      StaffMemberEntity(
        id: 'demo-manager',
        fullName: 'Sophea Demo Manager',
        email: 'manager@demo.kh',
        role: StaffRole.manager,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
      StaffMemberEntity(
        id: 'demo-officer',
        fullName: 'Vannak Demo Officer',
        email: 'officer@demo.kh',
        role: StaffRole.officer,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    ]);
  }

  static const _uuid = Uuid();
  final _members = <StaffMemberEntity>[];

  @override
  Future<List<StaffMemberEntity>> list() async => List.unmodifiable(_members);

  @override
  Future<void> create(NewStaffMember member) async {
    if (member.fullName.trim().length < 2 ||
        !member.email.contains('@') ||
        member.password.length < 8) {
      throw StateError(
        'Valid name, email, and an 8-character password are required.',
      );
    }
    if (_members.any(
      (item) => item.email.toLowerCase() == member.email.trim().toLowerCase(),
    )) {
      throw StateError('An employee with this email already exists.');
    }
    final now = DateTime.now();
    _members.add(
      StaffMemberEntity(
        id: _uuid.v4(),
        fullName: member.fullName.trim(),
        email: member.email.trim().toLowerCase(),
        role: member.role,
        isActive: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  @override
  Future<void> update(String id, StaffMemberChanges changes) async {
    final index = _members.indexWhere((item) => item.id == id);
    if (index < 0) throw StateError('Employee not found.');
    final old = _members[index];
    _members[index] = StaffMemberEntity(
      id: old.id,
      fullName: changes.fullName.trim(),
      email: changes.email.trim().toLowerCase(),
      role: changes.role,
      isActive: changes.isActive,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<void> delete(String id) async {
    if (id == 'demo-manager') {
      throw StateError('Managers cannot delete their own account.');
    }
    _members.removeWhere((item) => item.id == id);
  }
}
