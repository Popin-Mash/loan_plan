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
        employeeCode: 'EMP-001',
        phone: '012 345 678',
        gender: 'female',
        dateOfBirth: DateTime(1990, 6, 15),
        nationalId: 'ID-900615',
        address: 'Phnom Penh, Cambodia',
        jobTitle: 'Branch Manager',
        startDate: DateTime(2022, 1, 10),
      ),
      StaffMemberEntity(
        id: 'demo-officer',
        fullName: 'Vannak Demo Officer',
        email: 'officer@demo.kh',
        role: StaffRole.officer,
        isActive: true,
        createdAt: now,
        updatedAt: now,
        employeeCode: 'EMP-002',
        phone: '097 555 0132',
        gender: 'male',
        dateOfBirth: DateTime(1996, 3, 8),
        address: 'Kandal, Cambodia',
        jobTitle: 'Loan Officer',
        startDate: DateTime(2024, 5, 1),
      ),
    ]);
  }

  static const _uuid = Uuid();
  final _members = <StaffMemberEntity>[];
  final _events = <StaffAuditEvent>[];
  int _nextEmployeeNumber = 3;

  @override
  Future<List<StaffMemberEntity>> list() async => List.unmodifiable(_members);

  @override
  Future<List<StaffAuditEvent>> auditEvents() async =>
      List.unmodifiable(_events);

  void _record(String action, StaffMemberEntity member) {
    final actor = _members.first;
    _events.insert(
      0,
      StaffAuditEvent(
        action: action,
        entityType: 'staff_profile',
        actor: actor.fullName,
        actorEmail: actor.email,
        createdAt: DateTime.now(),
        details: {
          'role': member.role.name,
          'email': member.email,
          'is_active': member.isActive,
        },
      ),
    );
  }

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
    final employeeNumber = _nextEmployeeNumber++;
    _members.add(
      StaffMemberEntity(
        id: _uuid.v4(),
        fullName: member.fullName.trim(),
        email: member.email.trim().toLowerCase(),
        role: member.role,
        isActive: member.isActive,
        createdAt: now,
        updatedAt: now,
        employeeCode: 'EMP-${employeeNumber.toString().padLeft(3, '0')}',
        phone: member.phone.trim(),
        gender: member.gender,
        dateOfBirth: member.dateOfBirth,
        nationalId: member.nationalId.trim(),
        address: member.address.trim(),
        jobTitle: member.jobTitle.trim(),
        startDate: member.startDate,
        notes: member.notes.trim(),
        avatarBytes: member.avatarBytes,
      ),
    );
    _record('create_employee', _members.last);
  }

  @override
  Future<void> update(String id, StaffMemberChanges changes) async {
    final index = _members.indexWhere((item) => item.id == id);
    if (index < 0) throw StateError('Employee not found.');
    if (_members.any(
      (item) =>
          item.id != id &&
          item.email.toLowerCase() == changes.email.trim().toLowerCase(),
    )) {
      throw StateError('An employee with this email already exists.');
    }
    final old = _members[index];
    _members[index] = StaffMemberEntity(
      id: old.id,
      fullName: changes.fullName.trim(),
      email: changes.email.trim().toLowerCase(),
      role: changes.role,
      isActive: changes.isActive,
      createdAt: old.createdAt,
      updatedAt: DateTime.now(),
      employeeCode: old.employeeCode,
      phone: changes.phone.trim(),
      gender: changes.gender,
      dateOfBirth: changes.dateOfBirth,
      nationalId: changes.nationalId.trim(),
      address: changes.address.trim(),
      jobTitle: changes.jobTitle.trim(),
      startDate: changes.startDate,
      notes: changes.notes.trim(),
      avatarBytes: changes.removeAvatar
          ? null
          : changes.avatarBytes ?? old.avatarBytes,
    );
    _record('update_employee', _members[index]);
  }

  @override
  Future<void> delete(String id) async {
    if (id == 'demo-manager') {
      throw StateError('Managers cannot delete their own account.');
    }
    final index = _members.indexWhere((item) => item.id == id);
    if (index >= 0) {
      _record('delete_employee', _members.removeAt(index));
    }
  }
}
