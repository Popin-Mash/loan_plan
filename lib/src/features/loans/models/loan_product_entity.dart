import 'repayment_frequency.dart';

class LoanProductEntity {
  const LoanProductEntity({
    required this.id,
    required this.name,
    required this.frequency,
    required this.defaultTerm,
    required this.periodicRatePercent,
    this.minTerm = 1,
    this.maxTerm = 365,
  });

  final String id;
  final String name;
  final RepaymentFrequency frequency;
  final int defaultTerm;
  final int minTerm;
  final int maxTerm;
  final double periodicRatePercent;
}
