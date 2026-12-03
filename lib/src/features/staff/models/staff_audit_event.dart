class StaffAuditEvent {
  const StaffAuditEvent({
    required this.action,
    required this.entityType,
    required this.actor,
    required this.actorEmail,
    required this.createdAt,
    this.details = const {},
  });

  final String action;
  final String entityType;
  final String actor;
  final String actorEmail;
  final DateTime createdAt;
  final Map<String, dynamic> details;
}
