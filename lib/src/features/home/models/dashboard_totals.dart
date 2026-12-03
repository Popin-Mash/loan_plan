import '../../loans/models/loan_currency.dart';

class DashboardTotals {
  const DashboardTotals({
    required this.disbursed,
    required this.outstanding,
    required this.dueToday,
    required this.collectedToday,
    required this.overdue,
  });

  final Map<LoanCurrency, double> disbursed;
  final Map<LoanCurrency, double> outstanding;
  final Map<LoanCurrency, double> dueToday;
  final Map<LoanCurrency, double> collectedToday;
  final Map<LoanCurrency, double> overdue;
}
