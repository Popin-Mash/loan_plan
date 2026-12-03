class LoanPaymentEntity {
  const LoanPaymentEntity({
    required this.id,
    required this.requestId,
    required this.loanId,
    required this.reference,
    required this.amount,
    required this.paymentDate,
    required this.recordedBy,
  });

  final String id;
  final String requestId;
  final String loanId;
  final String reference;
  final double amount;
  final DateTime paymentDate;
  final String recordedBy;
}
