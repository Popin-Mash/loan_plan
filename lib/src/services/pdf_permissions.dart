import '../models/entities.dart';
import '../widgets/workflow.dart';

/// Returns whether [user] can export an application PDF or access its schedule
/// PDF. The in-app preview of a saved application has its own access check.
bool canGenerateApplicationPdf({
  required StaffUserEntity? user,
  required ApplicationStatus? status,
}) {
  if (user?.role == StaffRole.manager) return true;
  return status == ApplicationStatus.approved;
}

/// Localized explanation shown when an officer attempts or views an unapproved
/// application where PDF export is locked.
String pdfApprovalRequiredMessage() => workflowText(
  'PDF export is available only after manager approval.',
  'អាចនាំចេញ PDF បានបន្ទាប់ពីអ្នកគ្រប់គ្រងអនុម័តពាក្យស្នើសុំ។',
);
