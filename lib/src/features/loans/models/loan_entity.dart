import 'loan_currency.dart';
import 'repayment_frequency.dart';
import 'loan_installment_entity.dart';

class LoanEntity {
  LoanEntity({
    required this.id,
    required this.reference,
    required this.applicationId,
    required this.customerId,
    required this.productName,
    required this.frequency,
    required this.currency,
    required this.principal,
    required this.term,
    required this.periodicRatePercent,
    required this.disbursedAt,
    required this.disbursedBy,
    required this.installments,
  });

  final String id;
  final String reference;
  final String applicationId;
  final String customerId;
  final String productName;
  final RepaymentFrequency frequency;
  final LoanCurrency currency;
  final double principal;
  final int term;
  final double periodicRatePercent;
  final DateTime disbursedAt;
  final String disbursedBy;
  final List<LoanInstallmentEntity> installments;

  bool get isSettled =>
      installments.isNotEmpty &&
      installments.length == term &&
      installments.every((item) => item.isPaid);

  double get outstandingPrincipal =>
      installments.fold(0, (s, i) => s + i.principalDue - i.principalPaid);
}
