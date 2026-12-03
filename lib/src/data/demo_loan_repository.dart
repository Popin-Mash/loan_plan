import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../models/entities.dart';
import '../features/applications/models/loan_application_form_data.dart';
import '../features/applications/models/registration_pdf_details.dart';
import '../services/auth_service.dart';
import '../services/schedule_engine.dart';
import 'loan_repository.dart';

class DemoLoanRepository implements LoanRepository {
  DemoLoanRepository() {
    _seed();
  }

  static const _uuid = Uuid();
  int _nextApplicationReference = 4;
  final _customers = <CustomerEntity>[];
  final _formData = <String, Map<String, dynamic>>{};
  final _products = <LoanProductEntity>[
    const LoanProductEntity(
      id: 'daily',
      name: 'Daily Micro',
      frequency: RepaymentFrequency.daily,
      defaultTerm: 20,
      minTerm: 5,
      maxTerm: 60,
      periodicRatePercent: 0.25,
    ),
    const LoanProductEntity(
      id: 'weekly',
      name: 'Weekly Trade',
      frequency: RepaymentFrequency.weekly,
      defaultTerm: 12,
      minTerm: 4,
      maxTerm: 52,
      periodicRatePercent: 1,
    ),
    const LoanProductEntity(
      id: 'monthly',
      name: 'Monthly Business',
      frequency: RepaymentFrequency.monthly,
      defaultTerm: 6,
      minTerm: 3,
      maxTerm: 36,
      periodicRatePercent: 1.5,
    ),
  ];
  final _applications = <LoanApplicationEntity>[];
  final _loans = <LoanEntity>[];
  final _payments = <LoanPaymentEntity>[];
  final _requests = <String, LoanPaymentEntity>{};

  void _seed() {
    final today = DateTime.now();
    final people = [
      CustomerEntity(
        id: 'customer-sokha',
        fullName: 'សុខា ចាន់',
        gender: 'Female',
        dateOfBirth: DateTime(1992, 4, 12),
        placeOfBirth: 'Kandal',
        address: 'Phnom Penh',
        phone: '012 345 678',
        latitude: 11.5564,
        longitude: 104.9282,
        officerId: 'demo-officer',
        photoPath: 'asset:assets/figma/borrower_1.png',
      ),
      CustomerEntity(
        id: 'customer-dara',
        fullName: 'ដារ៉ា សេង',
        gender: 'Male',
        dateOfBirth: DateTime(1988, 9, 2),
        placeOfBirth: 'Kampong Cham',
        address: 'Kampong Cham',
        phone: '097 555 0132',
        latitude: 11.9934,
        longitude: 105.4635,
        officerId: 'demo-officer',
        photoPath: 'asset:assets/figma/borrower_2.png',
      ),
      CustomerEntity(
        id: 'customer-sreyneang',
        fullName: 'ស្រីនាង ហេង',
        gender: 'Female',
        dateOfBirth: DateTime(1996, 1, 30),
        placeOfBirth: 'Siem Reap',
        address: 'Siem Reap',
        phone: '096 700 2401',
        latitude: 13.3633,
        longitude: 103.8564,
        officerId: 'demo-officer',
        photoPath: 'asset:assets/figma/borrower_3.png',
      ),
    ];
    _customers.addAll(people);
    for (var i = 0; i < 3; i++) {
      final product = _products[i];
      final app = LoanApplicationEntity(
        id: 'demo-app-$i',
        reference: 'APP-2026-00${i + 1}',
        customerId: people[i].id,
        productId: product.id,
        requestedPrincipal: switch (i) {
          0 => 1000000,
          1 => 4000000,
          _ => 2000000,
        },
        currency: LoanCurrency.khr,
        term: product.defaultTerm,
        periodicRatePercent: product.periodicRatePercent,
        status: ApplicationStatus.approved,
        officerId: 'demo-officer',
        createdAt: today.subtract(Duration(days: 40 + i)),
        reviewedBy: 'demo-manager',
        reviewedAt: today.subtract(Duration(days: 39 + i)),
      );
      _applications.add(app);
      final disbursed = switch (i) {
        0 => today.subtract(const Duration(days: 10)),
        1 => today.subtract(const Duration(days: 35)),
        _ => DateTime(today.year, today.month - 2, 31),
      };
      _loans.add(_makeLoan(app, product, disbursed));
    }
    final first = _loans.first;
    final amount = first.installments.first.totalDue / 2;
    ScheduleEngine.allocate(
      installments: first.installments,
      amount: amount,
      currency: first.currency,
      paidAt: today,
    );
    _payments.add(
      LoanPaymentEntity(
        id: 'demo-payment',
        requestId: 'seed-payment',
        loanId: first.id,
        reference: 'RCP-DEMO-001',
        amount: amount,
        paymentDate: today,
        recordedBy: 'demo-officer',
      ),
    );
  }

  LoanEntity _makeLoan(
    LoanApplicationEntity app,
    LoanProductEntity product,
    DateTime date,
  ) {
    final rate = app.periodicRatePercent ?? product.periodicRatePercent;
    return LoanEntity(
      id: _uuid.v4(),
      reference: app.reference.replaceFirst('APP', 'LN'),
      applicationId: app.id,
      customerId: app.customerId,
      productName: product.name,
      frequency: product.frequency,
      currency: app.currency,
      principal: app.requestedPrincipal,
      term: app.term,
      periodicRatePercent: rate,
      disbursedAt: date,
      disbursedBy: 'demo-manager',
      installments: ScheduleEngine.generate(
        principal: app.requestedPrincipal,
        term: app.term,
        periodicRatePercent: rate,
        frequency: product.frequency,
        currency: app.currency,
        disbursedAt: date,
      ),
    );
  }

  @override
  Future<List<CustomerEntity>> customers() async =>
      List.unmodifiable(_customers);
  @override
  Future<List<LoanProductEntity>> products() async =>
      List.unmodifiable(_products);
  @override
  Future<List<LoanApplicationEntity>> applications() async =>
      List.unmodifiable(_applications);
  @override
  Future<List<LoanEntity>> loans() async => List.unmodifiable(_loans);

  @override
  Future<List<LoanEntity>> loansForCustomer(String customerId) async =>
      _loans.where((loan) => loan.customerId == customerId).toList()..sort((
        a,
        b,
      ) {
        final dateOrder = b.disbursedAt.compareTo(a.disbursedAt);
        return dateOrder == 0 ? b.reference.compareTo(a.reference) : dateOrder;
      });

  @override
  Future<void> updateCustomerAvatar(
    CustomerEntity customer, {
    Uint8List? photoBytes,
    String photoExtension = 'jpg',
  }) async {
    final index = _customers.indexWhere((item) => item.id == customer.id);
    if (index < 0) throw StateError('Customer not found.');
    final old = _customers[index];
    _customers[index] = CustomerEntity(
      id: old.id,
      fullName: old.fullName,
      gender: old.gender,
      dateOfBirth: old.dateOfBirth,
      placeOfBirth: old.placeOfBirth,
      address: old.address,
      phone: old.phone,
      latitude: old.latitude,
      longitude: old.longitude,
      officerId: old.officerId,
      photoPath: photoBytes == null ? null : 'demo-avatar',
      photoBytes: photoBytes,
    );
  }

  @override
  Future<List<LoanPaymentEntity>> payments() async =>
      List.unmodifiable(_payments);

  @override
  Future<DashboardTotals?> dashboard({
    required DateTime from,
    required DateTime reportDate,
    RepaymentFrequency? frequency,
    LoanCurrency? currency,
  }) async => null;

  @override
  Future<LoanApplicationEntity> createApplication(
    NewApplication command,
  ) async {
    final form = _encodeForm(command);
    if (command.currency != LoanCurrency.khr) {
      throw ArgumentError.value(
        command.currency,
        'currency',
        'Only KHR currency is supported',
      );
    }
    if (command.principal <= 0 ||
        command.principal >= 1e16 ||
        command.principal != command.principal.roundToDouble()) {
      throw ArgumentError.value(
        command.principal,
        'principal',
        'KHR principal must be a positive whole riel amount',
      );
    }
    final product = _products.firstWhere(
      (item) => item.id == command.productId,
    );
    final rate = command.periodicRatePercent ?? product.periodicRatePercent;
    if (!PeriodicInterestRate.isValid(rate)) {
      throw ArgumentError.value(rate, 'periodicRatePercent', 'Invalid rate');
    }
    if (_customers.every((item) => item.id != command.customer.id)) {
      final customer = command.customer;
      _customers.add(
        CustomerEntity(
          id: customer.id,
          fullName: customer.fullName,
          gender: customer.gender,
          dateOfBirth: customer.dateOfBirth,
          placeOfBirth: customer.placeOfBirth,
          address: customer.address,
          phone: customer.phone,
          latitude: customer.latitude,
          longitude: customer.longitude,
          officerId: customer.officerId,
          photoPath: command.photoBytes == null ? null : 'demo-avatar',
          photoBytes: command.photoBytes,
        ),
      );
    }
    final app = LoanApplicationEntity(
      id: _uuid.v4(),
      reference:
          'APP-${DateTime.now().year}-${(_nextApplicationReference++).toString().padLeft(6, '0')}',
      customerId: command.customer.id,
      productId: command.productId,
      requestedPrincipal: command.principal,
      currency: command.currency,
      term: command.term,
      periodicRatePercent: rate,
      status: command.submitNow
          ? ApplicationStatus.submitted
          : ApplicationStatus.draft,
      submittedAt: command.submitNow ? DateTime.now() : null,
      officerId: AuthService.instance.currentUser.value?.id ?? 'demo-officer',
      createdAt: DateTime.now(),
    );
    _applications.insert(0, app);
    if (form != null) _formData[app.id] = form;
    return app;
  }

  Map<String, dynamic>? _encodeForm(NewApplication command) {
    final details = command.formDetails;
    if (details == null) return null;
    final data = LoanApplicationFormData.encode(details, command.customer);
    final people = (data['people'] as List<Map<String, Object?>>).map((person) {
      final income = person['income_khr'] as int?;
      final expenses = person['expenses_khr'] as int?;
      return {
        ...person,
        if (income != null && expenses != null)
          'remaining_income_khr': income - expenses,
      };
    }).toList();
    return {
      ...data['form'] as Map<String, Object?>,
      'loan_application_form_people': people,
      'loan_application_form_collateral': data['collateral'],
    };
  }

  @override
  Future<RegistrationPdfDetails?> applicationFormDetails(
    String applicationId,
  ) async {
    final user = AuthService.instance.currentUser.value;
    final staffId = user?.id ?? 'demo-officer';
    final isManager = user?.role == StaffRole.manager;
    if (!_applications.any(
      (app) =>
          app.id == applicationId && (isManager || app.officerId == staffId),
    )) {
      return null;
    }
    final data = _formData[applicationId];
    return data == null ? null : LoanApplicationFormData.decode(data);
  }

  @override
  Future<LoanApplicationEntity> reviseApplication(
    String id,
    NewApplication command,
  ) async {
    final app = _applications.firstWhere((item) => item.id == id);
    final staffId = AuthService.instance.currentUser.value?.id;
    if (staffId != app.officerId ||
        (app.status != ApplicationStatus.draft &&
            app.status != ApplicationStatus.changesRequested)) {
      throw StateError('Application is not editable by this staff member.');
    }
    final rate = command.periodicRatePercent;
    if (command.currency != LoanCurrency.khr ||
        command.term < 1 ||
        command.term > 365 ||
        !command.principal.isFinite ||
        command.principal <= 0 ||
        command.principal >= 1e16 ||
        command.principal != command.principal.roundToDouble() ||
        rate == null ||
        !PeriodicInterestRate.isValid(rate) ||
        !_products.any((item) => item.id == command.productId)) {
      throw ArgumentError('Invalid loan terms.');
    }
    final form = _encodeForm(command);
    if (form != null) _formData[app.id] = form;
    app
      ..productId = command.productId
      ..requestedPrincipal = command.principal
      ..term = command.term
      ..periodicRatePercent = rate;
    if (command.submitNow) {
      app
        ..status = ApplicationStatus.submitted
        ..submittedAt = DateTime.now()
        ..reviewedAt = null
        ..reviewedBy = null
        ..rejectionReason = null;
    }
    return app;
  }

  @override
  Future<void> requestApplicationChanges(String id, String reason) async {
    _requireManager();
    final app = _applications.firstWhere((item) => item.id == id);
    if (app.status != ApplicationStatus.submitted &&
        app.status != ApplicationStatus.underReview) {
      throw StateError(
        'Only submitted applications can be returned for changes.',
      );
    }
    final message = reason.trim();
    if (message.isEmpty || message.length > 1000) {
      throw ArgumentError('A review reason is required.');
    }
    app
      ..status = ApplicationStatus.changesRequested
      ..reviewedBy = AuthService.instance.currentUser.value!.id
      ..reviewedAt = DateTime.now()
      ..rejectionReason = message;
  }

  @override
  Future<void> submitApplication(String applicationId) async {
    final app = _applications.firstWhere((item) => item.id == applicationId);
    if (app.status != ApplicationStatus.draft) {
      throw StateError('Only draft applications can be submitted.');
    }
    app.status = ApplicationStatus.submitted;
    app.submittedAt = DateTime.now();
  }

  @override
  Future<void> reviewApplication(
    String applicationId, {
    required bool approve,
    String? reason,
  }) async {
    _requireManager();
    final app = _applications.firstWhere((item) => item.id == applicationId);
    if (app.status != ApplicationStatus.submitted &&
        app.status != ApplicationStatus.underReview) {
      throw StateError('Only submitted applications can be reviewed.');
    }
    app.status = approve
        ? ApplicationStatus.approved
        : ApplicationStatus.rejected;
    app.reviewedBy =
        AuthService.instance.currentUser.value?.id ?? 'demo-manager';
    app.reviewedAt = DateTime.now();
    app.rejectionReason = approve ? null : reason;
  }

  @override
  Future<LoanEntity> disburse(
    String applicationId,
    DateTime disbursementDate,
  ) async {
    _requireManager();
    if (_loans.any((item) => item.applicationId == applicationId)) {
      throw StateError('Application has already been disbursed.');
    }
    final app = _applications.firstWhere((item) => item.id == applicationId);
    if (app.status != ApplicationStatus.approved) {
      throw StateError('Application must be approved first.');
    }
    final product = _products.firstWhere((item) => item.id == app.productId);
    final loan = _makeLoan(app, product, disbursementDate);
    _loans.insert(0, loan);
    return loan;
  }

  @override
  Future<LoanPaymentEntity> recordPayment({
    required String loanId,
    required double amount,
    required DateTime paymentDate,
    required String requestId,
    required String reference,
  }) async {
    final existing = _requests[requestId];
    if (existing != null) {
      if (existing.loanId == loanId &&
          existing.amount == amount &&
          existing.paymentDate == paymentDate &&
          existing.reference == reference) {
        return existing;
      }
      throw StateError(
        'This request ID was already used with different payment data.',
      );
    }
    final loan = _loans.firstWhere((item) => item.id == loanId);
    final user = AuthService.instance.currentUser.value;
    final customer = _customers.firstWhere(
      (item) => item.id == loan.customerId,
    );
    if (user == null ||
        (user.role == StaffRole.officer && customer.officerId != user.id)) {
      throw StateError('Loan is outside this staff member’s scope.');
    }
    ScheduleEngine.allocate(
      installments: loan.installments,
      amount: amount,
      currency: loan.currency,
      paidAt: paymentDate,
    );
    final payment = LoanPaymentEntity(
      id: _uuid.v4(),
      requestId: requestId,
      loanId: loanId,
      reference: reference,
      amount: amount,
      paymentDate: paymentDate,
      recordedBy: AuthService.instance.currentUser.value?.id ?? 'demo-officer',
    );
    _payments.insert(0, payment);
    _requests[requestId] = payment;
    return payment;
  }

  void _requireManager() {
    if (AuthService.instance.currentUser.value?.role != StaffRole.manager) {
      throw StateError('Manager role required.');
    }
  }
}
