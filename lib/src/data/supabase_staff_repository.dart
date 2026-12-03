import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/entities.dart';
import 'staff_repository.dart';

class SupabaseStaffRepository implements StaffRepository {
  SupabaseStaffRepository({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;

  @override
  Future<List<StaffMemberEntity>> list() async {
    final rows = await _readAllRows(
      (from, to) => _db
          .from('staff_profiles')
          .select()
          .order('is_active', ascending: false)
          .order('full_name')
          .order('id')
          .range(from, to)
          .count(CountOption.exact),
    );
    return Future.wait(
      rows.map<Future<StaffMemberEntity>>((row) async {
        final path = row['avatar_path'] as String?;
        final url = await _signedAvatarUrl(path);
        return _staffMember(row, avatarUrl: url);
      }),
    );
  }

  @override
  Future<List<StaffAuditEvent>> auditEvents() async {
    final rows = await _readAllRows(
      (from, to) => _db
          .from('staff_audit_events')
          .select(
            'id,action,entity_type,details,created_at,actor:staff_profiles(full_name,email)',
          )
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(from, to)
          .count(CountOption.exact),
    );
    return [
      for (final row in rows)
        StaffAuditEvent(
          action: row['action'] as String,
          entityType: row['entity_type'] as String,
          actor: (row['actor'] as Map?)?['full_name'] as String? ?? '',
          actorEmail: (row['actor'] as Map?)?['email'] as String? ?? '',
          createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
          details: (row['details'] as Map<String, dynamic>?) ?? const {},
        ),
    ];
  }

  Future<List<Map<String, dynamic>>> _readAllRows(
    Future<PostgrestResponse<PostgrestList>> Function(int from, int to) fetch,
  ) async {
    const pageSize = 200;
    final rows = <String, Map<String, dynamic>>{};
    var offset = 0;
    while (true) {
      final page = await fetch(offset, offset + pageSize - 1);
      for (final row in page.data) {
        rows[row['id'].toString()] = row;
      }
      offset += page.data.length;
      if (page.data.isEmpty || offset >= page.count) {
        return rows.values.toList();
      }
    }
  }

  Future<String?> _signedAvatarUrl(String? path) async {
    if (path == null || path.isEmpty) return null;
    try {
      return await _db.storage
          .from('staff-avatars')
          .createSignedUrl(path, const Duration(hours: 1).inSeconds);
    } on Exception {
      return null;
    }
  }

  @override
  Future<void> create(NewStaffMember member) async {
    final data = await _invoke({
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
    final id = data['employeeId'] as String?;
    if (id != null && member.avatarBytes != null) {
      try {
        await _replaceAvatar(id, member.avatarBytes!, member.avatarExtension);
      } catch (error, stackTrace) {
        // Keep account creation atomic from the manager's perspective.
        try {
          await _invoke({'action': 'delete', 'id': id});
        } catch (_) {}
        Error.throwWithStackTrace(error, stackTrace);
      }
    }
  }

  @override
  Future<void> update(String id, StaffMemberChanges changes) async {
    await _invoke({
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
    if (changes.avatarBytes != null) {
      await _replaceAvatar(id, changes.avatarBytes!, changes.avatarExtension);
    } else if (changes.removeAvatar) {
      await _setAvatarPath(id, null);
    }
  }

  @override
  Future<void> delete(String id) => _invoke({'action': 'delete', 'id': id});

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await _db.functions.invoke(
        'manage-employee',
        body: body,
      );
      final data = response.data;
      if (data is Map && data['error'] is String) {
        throw StateError(data['error'] as String);
      }
      return Map<String, dynamic>.from(data as Map);
    } on FunctionException catch (error) {
      debugPrint('Supabase staff repository error: $error');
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

  Future<void> _replaceAvatar(
    String staffId,
    List<int> bytes,
    String extension,
  ) async {
    final safeExtension =
        const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension.toLowerCase())
        ? extension.toLowerCase()
        : 'jpg';
    final path = '$staffId/${const Uuid().v4()}.$safeExtension';
    await _db.storage
        .from('staff-avatars')
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(
            contentType: safeExtension == 'png'
                ? 'image/png'
                : safeExtension == 'webp'
                ? 'image/webp'
                : 'image/jpeg',
          ),
        );
    final String? oldPath;
    try {
      oldPath = await _commitAvatarPath(staffId, path);
    } catch (_) {
      try {
        await _db.storage.from('staff-avatars').remove([path]);
      } on Exception {
        // Preserve the original RPC error.
      }
      rethrow;
    }
    await _removeOldAvatar(oldPath, keepPath: path);
  }

  Future<void> _setAvatarPath(String staffId, String? path) async {
    final oldPath = await _commitAvatarPath(staffId, path);
    await _removeOldAvatar(oldPath, keepPath: path);
  }

  Future<String?> _commitAvatarPath(String staffId, String? path) async {
    final result = await _db.rpc<dynamic>(
      'set_staff_avatar',
      params: {'p_staff_id': staffId, 'p_avatar_path': path},
    );
    return result is Map ? result['old_avatar_path'] as String? : null;
  }

  Future<void> _removeOldAvatar(String? oldPath, {String? keepPath}) async {
    if (oldPath == null || oldPath == keepPath) return;
    try {
      await _db.storage.from('staff-avatars').remove([oldPath]);
    } on Exception {
      // The database update already succeeded; ignore cleanup errors.
    }
  }

  StaffMemberEntity _staffMember(
    Map<String, dynamic> row, {
    String? avatarUrl,
  }) => StaffMemberEntity(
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
    avatarPath: row['avatar_path'] as String?,
    avatarUrl: avatarUrl,
  );
}
