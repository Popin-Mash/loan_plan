import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/services/schedule_engine.dart';

void main() {
  group('ScheduleEngine', () {
    test('daily due dates move weekend dates to Monday', () {
      final schedule = ScheduleEngine.generate(
        principal: 100,
        term: 3,
        periodicRatePercent: 1,
        frequency: RepaymentFrequency.daily,
        currency: LoanCurrency.usd,
        disbursedAt: DateTime(2026, 11, 27),
      );
      expect(schedule[0].dueDate, DateTime(2026, 11, 30));
      expect(schedule[1].dueDate, DateTime(2026, 11, 30));
      expect(schedule[2].dueDate, DateTime(2026, 11, 30));
    });

    test('weekly schedule advances in seven-day periods', () {
      final schedule = ScheduleEngine.generate(
        principal: 120,
        term: 2,
        periodicRatePercent: 1,
        frequency: RepaymentFrequency.weekly,
        currency: LoanCurrency.usd,
        disbursedAt: DateTime(2026, 11, 27),
      );
      expect(schedule.map((item) => item.dueDate), [
        DateTime(2026, 12, 4),
        DateTime(2026, 12, 11),
      ]);
    });

    test('monthly schedule preserves month end before weekend adjustment', () {
      final schedule = ScheduleEngine.generate(
        principal: 300,
        term: 2,
        periodicRatePercent: 1.5,
        frequency: RepaymentFrequency.monthly,
        currency: LoanCurrency.usd,
        disbursedAt: DateTime(2026, 1, 31),
      );
      expect(schedule[0].dueDate, DateTime(2026, 3, 2));
      expect(schedule[1].dueDate, DateTime(2026, 3, 31));
    });

    test('currency rounding preserves exact principal totals', () {
      final usd = ScheduleEngine.generate(
        principal: 100,
        term: 3,
        periodicRatePercent: .5,
        frequency: RepaymentFrequency.monthly,
        currency: LoanCurrency.usd,
        disbursedAt: DateTime(2026, 2, 1),
      );
      final khr = ScheduleEngine.generate(
        principal: 10000,
        term: 3,
        periodicRatePercent: .5,
        frequency: RepaymentFrequency.monthly,
        currency: LoanCurrency.khr,
        disbursedAt: DateTime(2026, 2, 1),
      );
      expect(usd.fold<double>(0, (sum, item) => sum + item.principalDue), 100);
      expect(
        khr.fold<double>(0, (sum, item) => sum + item.principalDue),
        10000,
      );
      expect(
        khr.every((item) => item.principalDue == item.principalDue.round()),
        isTrue,
      );
    });

    test('partial payment allocates oldest interest before principal', () {
      final schedule = ScheduleEngine.generate(
        principal: 100,
        term: 2,
        periodicRatePercent: 10,
        frequency: RepaymentFrequency.monthly,
        currency: LoanCurrency.usd,
        disbursedAt: DateTime(2026, 1, 1),
      );
      ScheduleEngine.allocate(
        installments: schedule,
        amount: 25,
        currency: LoanCurrency.usd,
        paidAt: DateTime(2026, 2, 5),
      );
      expect(schedule.first.interestPaid, 10);
      expect(schedule.first.principalPaid, 15);
      expect(
        schedule.first.stateOn(DateTime(2026, 2, 5)),
        InstallmentState.partial,
      );
      expect(schedule[1].paid, 0);
    });

    test('custom rates round half cents and half riel like PostgreSQL', () {
      for (final (currency, rate, interest) in [
        (LoanCurrency.usd, 0.1005, 1.01),
        (LoanCurrency.usd, 0.100499, 1.00),
        (LoanCurrency.khr, 0.05, 1.0),
        (LoanCurrency.khr, 0.049999, 0.0),
      ]) {
        final schedule = ScheduleEngine.generate(
          principal: 1000,
          term: 2,
          periodicRatePercent: rate,
          frequency: RepaymentFrequency.monthly,
          currency: currency,
          disbursedAt: DateTime(2026, 1, 1),
        );
        expect(
          schedule.map((item) => item.interestDue),
          everyElement(interest),
        );
      }
    });

    test('settled late installment freezes days late at settlement date', () {
      final item =
          LoanInstallmentEntity(
              id: '1',
              number: 1,
              dueDate: DateTime(2026, 1, 1),
              principalDue: 90,
              interestDue: 10,
              remainingPrincipal: 0,
            )
            ..principalPaid = 90
            ..interestPaid = 10
            ..fullyPaidAt = DateTime(2026, 1, 5);
      expect(item.daysLate(DateTime(2026, 2, 1)), 4);
      expect(item.stateOn(DateTime(2026, 2, 1)), InstallmentState.paidLate);
    });
  });
}
