import '../models/entities.dart';
import '../features/staff/models/staff_audit_event.dart';
import '../features/staff/models/new_staff_member.dart';
import '../features/staff/models/staff_member_changes.dart';

export '../features/staff/models/new_staff_member.dart';
export '../features/staff/models/staff_member_changes.dart';
export '../features/staff/models/staff_audit_event.dart';

abstract class StaffRepository {
  Future<List<StaffMemberEntity>> list();
  Future<List<StaffAuditEvent>> auditEvents();
  Future<void> create(NewStaffMember member);
  Future<void> update(String id, StaffMemberChanges changes);

  /// Hard-deletes unused accounts. Accounts referenced by financial or audit
  /// records are deactivated by the server so their history remains valid.
  Future<void> delete(String id);
}
