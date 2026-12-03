import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../config/app_config.dart';
import '../data/loan_repository.dart';
import '../models/entities.dart';
import '../routes/app_routes.dart';
import '../services/auth_service.dart';
import '../services/error_messages.dart';
import '../widgets/workflow.dart';

class HomeController extends GetxController {
  static HomeController ensure() => Get.isRegistered<HomeController>()
      ? Get.find<HomeController>()
      : Get.put(HomeController());
  final repository = Get.find<LoanRepository>();
  final auth = AuthService.instance;
  final selectedTab = 0.obs;
  final loading = false.obs;
  final error = RxnString();
  final customers = <CustomerEntity>[].obs;
  final products = <LoanProductEntity>[].obs;
  final applications = <LoanApplicationEntity>[].obs;
  final loans = <LoanEntity>[].obs;
  final payments = <LoanPaymentEntity>[].obs;
  final frequencyFilter = Rxn<RepaymentFrequency>();
  final currencyFilter = Rxn<LoanCurrency>(LoanCurrency.khr);
  final startDate = DateTime(DateTime.now().year, DateTime.now().month, 1).obs;
  final endDate = DateTime.now().obs;
  final serverTotals = Rxn<DashboardTotals>();
  var _dashboardRequestId = 0;

  @override
  void onInit() {
    super.onInit();
    everAll([
      frequencyFilter,
      currencyFilter,
      startDate,
      endDate,
    ], (_) => _loadServerTotals());
    if (!AppConfig.hasSupabase || auth.hasSession) {
      load();
    }
  }

  void reset() {
    _dashboardRequestId++;
    selectedTab.value = 0;
    loading.value = false;
    error.value = null;
    customers.clear();
    products.clear();
    applications.clear();
    loans.clear();
    payments.clear();
    serverTotals.value = null;
  }

  void setPeriod(DateTime from, DateTime through) {
    startDate.value = from;
    endDate.value = through;
  }

  Future<void> load() async {
    loading.value = true;
    error.value = null;
    try {
      await auth.restoreProfile();
      final values = await Future.wait([
        repository.customers(),
        repository.products(),
        repository.applications(),
        repository.loans(),
        repository.payments(),
      ]);
      customers.assignAll(values[0] as List<CustomerEntity>);
      products.assignAll(values[1] as List<LoanProductEntity>);
      applications.assignAll(values[2] as List<LoanApplicationEntity>);
      loans.assignAll(values[3] as List<LoanEntity>);
      payments.assignAll(values[4] as List<LoanPaymentEntity>);
      await _loadServerTotals();
    } on StaffAccessException catch (exception) {
      if (!isClosed) {
        Get.offAllNamed<void>(AppRoutes.login, arguments: exception);
      }
    } catch (exception) {
      error.value = friendlyErrorMessage(exception);
    } finally {
      loading.value = false;
    }
  }

  DashboardTotals get totals {
    if (serverTotals.value != null) return serverTotals.value!;
    Map<LoanCurrency, double> empty() => {
      LoanCurrency.usd: 0,
      LoanCurrency.khr: 0,
    };
    final disbursed = empty(),
        outstanding = empty(),
        due = empty(),
        collected = empty(),
        overdue = empty();
    final report = DateTime(
      endDate.value.year,
      endDate.value.month,
      endDate.value.day,
    );
    bool selected(LoanEntity loan) =>
        (frequencyFilter.value == null ||
            loan.frequency == frequencyFilter.value) &&
        (currencyFilter.value == null || loan.currency == currencyFilter.value);
    for (final loan in loans.where(selected)) {
      final date = DateTime(
        loan.disbursedAt.year,
        loan.disbursedAt.month,
        loan.disbursedAt.day,
      );
      if (!date.isBefore(startDate.value) && !date.isAfter(report)) {
        disbursed[loan.currency] = disbursed[loan.currency]! + loan.principal;
      }
      if (!date.isAfter(report)) {
        final principalPaid = loan.installments.fold<double>(0, (sum, item) {
          final paidAt = item.fullyPaidAt;
          if (paidAt == null) {
            return sum + item.principalPaid;
          }
          final paidDay = DateTime(paidAt.year, paidAt.month, paidAt.day);
          if (!paidDay.isAfter(report)) {
            return sum + item.principalPaid;
          }
          return sum;
        });
        outstanding[loan.currency] =
            outstanding[loan.currency]! + loan.principal - principalPaid;
      }
      for (final item in loan.installments) {
        final itemDate = DateTime(
          item.dueDate.year,
          item.dueDate.month,
          item.dueDate.day,
        );
        if (itemDate == report) {
          due[loan.currency] = due[loan.currency]! + item.balance;
        }
        if (itemDate.isBefore(report) && !item.isPaid) {
          overdue[loan.currency] = overdue[loan.currency]! + item.balance;
        }
      }
    }
    for (final payment in payments) {
      final date = DateTime(
        payment.paymentDate.year,
        payment.paymentDate.month,
        payment.paymentDate.day,
      );
      final loan = loans.firstWhereOrNull((item) => item.id == payment.loanId);
      if (loan != null && selected(loan) && date == report) {
        collected[loan.currency] = collected[loan.currency]! + payment.amount;
      }
    }
    return DashboardTotals(
      disbursed: disbursed,
      outstanding: outstanding,
      dueToday: due,
      collectedToday: collected,
      overdue: overdue,
    );
  }

  Future<void> _loadServerTotals() async {
    final requestId = ++_dashboardRequestId;
    try {
      final result = await repository.dashboard(
        from: startDate.value,
        reportDate: endDate.value,
        frequency: frequencyFilter.value,
        currency: currencyFilter.value,
      );
      if (requestId == _dashboardRequestId) {
        serverTotals.value = result;
      }
    } catch (_) {
      if (requestId == _dashboardRequestId) {
        serverTotals.value = null;
      }
    }
  }

  Future<void> review(LoanApplicationEntity app, bool approve) async {
    await _guard(
      () => repository.reviewApplication(
        app.id,
        approve: approve,
        reason: approve ? null : 'Not approved by manager',
      ),
    );
  }

  Future<void> submit(LoanApplicationEntity app) async =>
      _guard(() => repository.submitApplication(app.id));

  Future<LoanEntity?> disburse(LoanApplicationEntity app) async {
    LoanEntity? loan;
    await _guard(
      () async => loan = await repository.disburse(app.id, DateTime.now()),
    );
    return loan;
  }

  Future<void> pay(LoanEntity loan, double amount, String reference) => _guard(
    () => repository.recordPayment(
      loanId: loan.id,
      amount: amount,
      paymentDate: DateTime.now(),
      requestId: const Uuid().v4(),
      reference: reference,
    ),
  );

  Future<void> _guard(Future<void> Function() action) async {
    loading.value = true;
    try {
      await action();
      await load();
    } catch (exception) {
      Get.snackbar(
        workflowText('Error', 'មានបញ្ហា'),
        friendlyErrorMessage(exception),
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      loading.value = false;
    }
  }

  CustomerEntity customer(String id) =>
      customers.firstWhere((item) => item.id == id);
  LoanProductEntity product(String id) =>
      products.firstWhere((item) => item.id == id);
  LoanEntity? loanForApplication(String id) =>
      loans.firstWhereOrNull((item) => item.applicationId == id);
}
