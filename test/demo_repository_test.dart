import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/services/auth_service.dart';

void main() {
  late AuthService auth;
  late DemoLoanRepository repository;

  setUp(() {
    Get.reset();
    auth = Get.put(AuthService());
    auth.currentUser.value = const StaffUserEntity(
      id: 'demo-officer',
      name: 'Officer',
      email: 'officer@demo.kh',
      role: StaffRole.officer,
    );
    repository = DemoLoanRepository();
  });

  tearDown(Get.reset);

  test('identical payment request retries return original result', () async {
    final loan = (await repository.loans()).first;
    final date = DateTime(2026, 11, 27);
    final first = await repository.recordPayment(
      loanId: loan.id,
      amount: 1,
      paymentDate: date,
      requestId: 'same-request',
      reference: 'RCP-100',
    );
    final retry = await repository.recordPayment(
      loanId: loan.id,
      amount: 1,
      paymentDate: date,
      requestId: 'same-request',
      reference: 'RCP-100',
    );
    expect(retry.id, first.id);
  });

  test('request ID reuse with different data is rejected', () async {
    final loan = (await repository.loans()).first;
    final date = DateTime(2026, 11, 27);
    await repository.recordPayment(
      loanId: loan.id,
      amount: 1,
      paymentDate: date,
      requestId: 'conflict-request',
      reference: 'RCP-101',
    );
    expect(
      () => repository.recordPayment(
        loanId: loan.id,
        amount: 2,
        paymentDate: date,
        requestId: 'conflict-request',
        reference: 'RCP-101',
      ),
      throwsStateError,
    );
  });

  test('officer cannot approve and manager can', () async {
    final customer = (await repository.customers()).first;
    final application = await repository.createApplication(
      NewApplication(
        customer: customer,
        productId: 'daily',
        principal: 100000,
        currency: LoanCurrency.khr,
        term: 5,
        submitNow: true,
        createCustomer: false,
      ),
    );
    expect(
      () => repository.reviewApplication(application.id, approve: true),
      throwsStateError,
    );
    auth.currentUser.value = const StaffUserEntity(
      id: 'demo-manager',
      name: 'Manager',
      email: 'manager@demo.kh',
      role: StaffRole.manager,
    );
    await repository.reviewApplication(application.id, approve: true);
    expect(application.status, ApplicationStatus.approved);
  });

  test('disbursement uses the saved custom, zero, or default rate', () async {
    final customer = (await repository.customers()).first;
    final date = DateTime(2026, 11, 27);
    for (final (input, rate, interest) in [
      (1.25, 1.25, 13.0),
      (0.0, 0.0, 0.0),
      (null, 0.25, 3.0),
    ]) {
      final application = await repository.createApplication(
        NewApplication(
          customer: customer,
          productId: 'daily',
          principal: 1000,
          currency: LoanCurrency.khr,
          term: 5,
          periodicRatePercent: input,
          submitNow: false,
          createCustomer: false,
        ),
      );
      expect(application.periodicRatePercent, rate);
      await repository.submitApplication(application.id);
      auth.currentUser.value = const StaffUserEntity(
        id: 'demo-manager',
        name: 'Manager',
        email: 'manager@demo.kh',
        role: StaffRole.manager,
      );
      await repository.reviewApplication(application.id, approve: true);
      final loan = await repository.disburse(application.id, date);
      expect(loan.periodicRatePercent, rate);
      expect(
        loan.installments.map((item) => item.interestDue),
        everyElement(interest),
      );
    }
  });

  test('interest rate accepts Khmer digits and rejects invalid precision', () {
    expect(PeriodicInterestRate.tryParse('០.៧៥'), .75);
    expect(PeriodicInterestRate.tryParse('0'), 0);
    expect(PeriodicInterestRate.format(0), '0');
    expect(PeriodicInterestRate.tryParse('999.999999'), 999.999999);
    for (final text in ['', '-1', '1000', '0.1234567', 'NaN', 'Infinity']) {
      expect(PeriodicInterestRate.tryParse(text), isNull, reason: text);
    }
  });
}
