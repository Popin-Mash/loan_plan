import 'application_status.dart';
import '../../loans/models/loan_currency.dart';

class LoanApplicationEntity {
  LoanApplicationEntity({
    required this.id,
    required this.reference,
    required this.customerId,
    required this.productId,
    required this.requestedPrincipal,
    required this.currency,
    required this.term,
    required this.status,
    required this.officerId,
    required this.createdAt,
    this.periodicRatePercent,
    this.submittedAt,
    this.reviewedBy,
    this.reviewedAt,
    this.rejectionReason,
  });

  final String id;
  final String reference;
  final String customerId;
  String productId;
  double requestedPrincipal;
  final LoanCurrency currency;
  int term;
  double? periodicRatePercent;
  ApplicationStatus status;
  final String officerId;
  final DateTime createdAt;
  DateTime? submittedAt;
  String? reviewedBy;
  DateTime? reviewedAt;
  String? rejectionReason;
}
