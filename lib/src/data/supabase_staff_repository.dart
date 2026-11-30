import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/entities.dart';
import 'staff_repository.dart';

class SupabaseStaffRepository implements StaffRepository {
  SupabaseStaffRepository({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Future<List<StaffMemberEntity>> list() async {
    final rows = await _db
        .from('staff_profiles')
        .select()
        .order('is_active', ascending: false)
        .order('full_name');
    return rows.map<StaffMemberEntity>(_staffMember).toList();
  }

  @override
  Future<void> create(NewStaffMember member) => _invoke({
    'action': 'create',
    'fullName': member.fullName.trim(),
    'email': member.email.trim().toLowerCase(),
    'password': member.password,
    'role': member.role.name,
    'phone': member.phone.trim(),
    'gender': member.gender,
    'dateOfBirth': member.dateOfBirth?.toIso8601String().split('T').first,
    'nationalId': member.nationalId.trim(),
    'address': member.address.trim(),
    'jobTitle': member.jobTitle.trim(),
    'startDate': member.startDate?.toIso8601String().split('T').first,
    'notes': member.notes.trim(),
    'isActive': member.isActive,
  });

  @override
  Future<void> update(String id, StaffMemberChanges changes) => _invoke({
    'action': 'update',
    'id': id,
    'fullName': changes.fullName.trim(),
    'email': changes.email.trim().toLowerCase(),
    'role': changes.role.name,
    'isActive': changes.isActive,
    'password': changes.password,
    'phone': changes.phone.trim(),
    'gender': changes.gender,
    'dateOfBirth': changes.dateOfBirth?.toIso8601String().split('T').first,
    'nationalId': changes.nationalId.trim(),
    'address': changes.address.trim(),
    'jobTitle': changes.jobTitle.trim(),
    'startDate': changes.startDate?.toIso8601String().split('T').first,
    'notes': changes.notes.trim(),
  });

  @override
  Future<void> delete(String id) => _invoke({'action': 'delete', 'id': id});

  Future<void> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await _db.functions.invoke(
        'manage-employee',
        body: body,
      );
      final data = response.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
    } on FunctionException catch (error) {
      debugPrint('Supabase staff repository error: ${error}');
      final details = error.details;
      if (details is Map && details['error'] is String) {
        debugPrint('Supabase staff repository error: ${details['error']}');
        throw StateError(details['error'] as String);
      }
      if (const {404, 502, 503, 504}.contains(error.status)) {
        debugPrint('Supabase staff repository error: ${error.status}');
        throw StateError(
          'Employee service is unavailable. Check that the manage-employee '
          'Edge Function is running.',
        );
      }
      if (error.status == 401) {
        debugPrint('Supabase staff repository error: ${error.status}');
        throw StateError('Sign in again before managing employees.');
      }
      rethrow;
    }
  }

  StaffMemberEntity _staffMember(Map<String, dynamic> row) => StaffMemberEntity(
    id: row['id'] as String,
    fullName: row['full_name'] as String,
    email: row['email'] as String? ?? '',
    role: row['role'] == 'manager' ? StaffRole.manager : StaffRole.officer,
    isActive: row['is_active'] as bool,
    createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    updatedAt: DateTime.parse(
      row['updated_at'] as String? ?? row['created_at'] as String,
    ).toLocal(),
    employeeCode: row['employee_code'] as String? ?? '',
    phone: row['phone'] as String? ?? '',
    gender: row['gender'] as String? ?? '',
    dateOfBirth: row['date_of_birth'] == null
        ? null
        : DateTime.parse(row['date_of_birth'] as String),
    nationalId: row['national_id'] as String? ?? '',
    address: row['current_address'] as String? ?? '',
    jobTitle: row['job_title'] as String? ?? '',
    startDate: row['start_date'] == null
        ? null
        : DateTime.parse(row['start_date'] as String),
    notes: row['notes'] as String? ?? '',
  );
}
