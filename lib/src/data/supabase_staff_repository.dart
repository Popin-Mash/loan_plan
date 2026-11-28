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
      final details = error.details;
      if (details is Map && details['error'] is String) {
        throw StateError(details['error'] as String);
      }
      if (const {404, 502, 503, 504}.contains(error.status)) {
        throw StateError(
          'Employee service is unavailable. Check that the manage-employee '
          'Edge Function is running.',
        );
      }
      if (error.status == 401) {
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
  );
}
