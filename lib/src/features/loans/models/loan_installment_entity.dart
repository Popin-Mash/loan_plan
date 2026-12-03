import 'installment_state.dart';

class LoanInstallmentEntity {
  LoanInstallmentEntity({
    required this.id,
    required this.number,
    required this.dueDate,
    required this.principalDue,
    required this.interestDue,
    required this.remainingPrincipal,
    this.principalPaid = 0,
    this.interestPaid = 0,
    this.fullyPaidAt,
  });

  final String id;
  final int number;
  final DateTime dueDate;
  final double principalDue;
  final double interestDue;
  final double remainingPrincipal;
  double principalPaid;
  double interestPaid;
  DateTime? fullyPaidAt;

  double get totalDue => principalDue + interestDue;
  double get paid => principalPaid + interestPaid;
  double get balance => totalDue - paid;
  bool get isPaid => balance <= 0.00001;

  int daysLate(DateTime reportDate) {
    final end = fullyPaidAt ?? reportDate;
    final due = DateTime.utc(dueDate.year, dueDate.month, dueDate.day);
    final day = DateTime.utc(end.year, end.month, end.day);
    return day.isAfter(due) ? day.difference(due).inDays : 0;
  }

  InstallmentState stateOn(DateTime reportDate) {
    final today = DateTime.utc(
      reportDate.year,
      reportDate.month,
      reportDate.day,
    );
    final due = DateTime.utc(dueDate.year, dueDate.month, dueDate.day);
    if (isPaid) {
      return daysLate(reportDate) > 0
          ? InstallmentState.paidLate
          : InstallmentState.paidOnTime;
    }
    if (paid > 0) return InstallmentState.partial;
    if (due.isBefore(today)) return InstallmentState.overdue;
    if (due == today) return InstallmentState.dueToday;
    return InstallmentState.upcoming;
  }
}
