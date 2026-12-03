import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../models/entities.dart';

/// Demo mirror of the official SQL schedule rules.
///
/// Flat interest per installment = original principal × periodic rate.
/// Principal is equal by period, with the rounding residual in the final period.
/// First due date is one frequency after disbursement. Month-end is preserved.
/// Saturday/Sunday due dates move forward to Monday. Allocation is oldest due
/// first, interest first, then principal. USD rounds to 2 decimals; KHR to 1 riel.
abstract final class ScheduleEngine {
  static final _uuid = const Uuid();

  static List<LoanInstallmentEntity> generate({
    required double principal,
    required int term,
    required double periodicRatePercent,
    required RepaymentFrequency frequency,
    required LoanCurrency currency,
    required DateTime disbursedAt,
  }) {
    if (!principal.isFinite ||
        principal <= 0 ||
        principal >= 1e16 ||
        term <= 0 ||
        !PeriodicInterestRate.isValid(periodicRatePercent)) {
      throw ArgumentError(
        'Principal, term, or interest rate is outside the supported range.',
      );
    }
    final regularPrincipal = _divideMoney(principal, term, currency);
    final interest = _interestPerInstallment(
      principal,
      periodicRatePercent,
      currency,
    );
    var allocatedPrincipal = 0.0;
    var scheduledRemaining = principal;
    return List.generate(term, (index) {
      final number = index + 1;
      final principalDue = number == term
          ? roundMoney(principal - allocatedPrincipal, currency)
          : math.min(
              regularPrincipal,
              roundMoney(principal - allocatedPrincipal, currency),
            );
      allocatedPrincipal = roundMoney(
        allocatedPrincipal + principalDue,
        currency,
      );
      scheduledRemaining = roundMoney(
        scheduledRemaining - principalDue,
        currency,
      );
      return LoanInstallmentEntity(
        id: _uuid.v4(),
        number: number,
        dueDate: dueDate(disbursedAt, frequency, number),
        principalDue: principalDue,
        interestDue: interest,
        remainingPrincipal: scheduledRemaining,
      );
    });
  }

  static double _divideMoney(
    double principal,
    int term,
    LoanCurrency currency,
  ) {
    final principalUnits = BigInt.parse(
      principal.toStringAsFixed(currency.decimals).replaceFirst('.', ''),
    );
    final divisor = BigInt.from(term);
    final units =
        (principalUnits * BigInt.two + divisor) ~/ (divisor * BigInt.two);
    return units.toDouble() / (currency == LoanCurrency.usd ? 100 : 1);
  }

  static double _interestPerInstallment(
    double principal,
    double rate,
    LoanCurrency currency,
  ) {
    final principalUnits = BigInt.parse(
      principal.toStringAsFixed(currency.decimals).replaceFirst('.', ''),
    );
    final rateMicros = BigInt.parse(
      rate.toStringAsFixed(6).replaceFirst('.', ''),
    );
    // A percent is divided by 100, and the rate has six decimal places.
    // Round in currency units so half cents and half riel match PostgreSQL.
    final denominator = BigInt.from(100000000);
    final interestUnits =
        (principalUnits * rateMicros + denominator ~/ BigInt.two) ~/
        denominator;
    return interestUnits.toDouble() / (currency == LoanCurrency.usd ? 100 : 1);
  }

  static DateTime dueDate(
    DateTime start,
    RepaymentFrequency frequency,
    int period,
  ) {
    final date = switch (frequency) {
      RepaymentFrequency.daily => DateTime(
        start.year,
        start.month,
        start.day + period,
      ),
      RepaymentFrequency.weekly => DateTime(
        start.year,
        start.month,
        start.day + period * 7,
      ),
      RepaymentFrequency.monthly => _addMonths(start, period),
    };
    return switch (date.weekday) {
      DateTime.saturday => DateTime(date.year, date.month, date.day + 2),
      DateTime.sunday => DateTime(date.year, date.month, date.day + 1),
      _ => date,
    };
  }

  static DateTime _addMonths(DateTime source, int months) {
    final first = DateTime(source.year, source.month + months, 1);
    final lastTargetDay = DateTime(first.year, first.month + 1, 0).day;
    final sourceIsMonthEnd =
        source.day == DateTime(source.year, source.month + 1, 0).day;
    final day = sourceIsMonthEnd
        ? lastTargetDay
        : math.min(source.day, lastTargetDay);
    return DateTime(first.year, first.month, day);
  }

  static double roundMoney(double value, LoanCurrency currency) {
    final factor = currency == LoanCurrency.usd ? 100 : 1;
    return (value * factor).round() / factor;
  }

  static void allocate({
    required List<LoanInstallmentEntity> installments,
    required double amount,
    required LoanCurrency currency,
    required DateTime paidAt,
  }) {
    var remaining = roundMoney(amount, currency);
    if (remaining <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Payment must be positive.');
    }
    final ordered = installments.toList()
      ..sort((a, b) {
        final byDate = a.dueDate.compareTo(b.dueDate);
        return byDate != 0 ? byDate : a.number.compareTo(b.number);
      });
    final totalBalance = roundMoney(
      ordered.fold<double>(
        0,
        (sum, item) => item.isPaid ? sum : sum + item.balance,
      ),
      currency,
    );
    if (remaining > totalBalance + 0.00001) {
      throw StateError('Payment exceeds the loan balance.');
    }
    for (final item in ordered) {
      if (remaining <= 0) break;
      if (item.isPaid) continue;
      final interest = math.min(
        remaining,
        roundMoney(item.interestDue - item.interestPaid, currency),
      );
      item.interestPaid = roundMoney(item.interestPaid + interest, currency);
      remaining = roundMoney(remaining - interest, currency);
      final principal = math.min(
        remaining,
        roundMoney(item.principalDue - item.principalPaid, currency),
      );
      item.principalPaid = roundMoney(item.principalPaid + principal, currency);
      remaining = roundMoney(remaining - principal, currency);
      if (item.isPaid && item.fullyPaidAt == null) {
        item.fullyPaidAt = paidAt;
      }
    }
    if (remaining > 0) throw StateError('Payment exceeds the loan balance.');
  }
}
