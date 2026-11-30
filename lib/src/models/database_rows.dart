import 'entities.dart';

DateTime _dateTime(Object? value) => value == null
    ? DateTime.fromMillisecondsSinceEpoch(0)
    : DateTime.parse(value as String).toLocal();

DateTime _date(Object? value) => value == null
    ? DateTime.fromMillisecondsSinceEpoch(0)
    : DateTime.parse(value as String);

double _double(Object? value) => (value as num).toDouble();

class StaffProfileRow {
  const StaffProfileRow({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String fullName;
  final String? email;
  final StaffRole role;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory StaffProfileRow.fromMap(Map<String, dynamic> map) => StaffProfileRow(
    id: map['id'] as String,
    fullName: map['full_name'] as String,
    email: map['email'] as String?,
    role: map['role'] == 'manager' ? StaffRole.manager : StaffRole.officer,
    isActive: map['is_active'] as bool,
    createdAt: _dateTime(map['created_at']),
    updatedAt: _dateTime(map['updated_at'] ?? map['created_at']),
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'full_name': fullName,
    'email': email,
    'role': role.name,
    'is_active': isActive,
  };
}

class CustomerRow {
  const CustomerRow({
    required this.id,
    required this.fullName,
    required this.gender,
    required this.dateOfBirth,
    required this.placeOfBirth,
    required this.address,
    required this.phone,
    required this.latitude,
    required this.longitude,
    required this.officerId,
    required this.createdAt,
    required this.updatedAt,
    this.facePhotoPath,
  });

  final String id;
  final String fullName;
  final String gender;
  final DateTime dateOfBirth;
  final String placeOfBirth;
  final String address;
  final String phone;
  final double latitude;
  final double longitude;
  final String officerId;
  final String? facePhotoPath;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory CustomerRow.fromMap(Map<String, dynamic> map) => CustomerRow(
    id: map['id'] as String,
    fullName: map['full_name'] as String,
    gender: map['gender'] as String,
    dateOfBirth: _date(map['date_of_birth']),
    placeOfBirth: map['place_of_birth'] as String,
    address: map['current_address'] as String,
    phone: map['phone'] as String,
    latitude: _double(map['latitude']),
    longitude: _double(map['longitude']),
    officerId: map['officer_id'] as String,
    facePhotoPath: map['face_photo_path'] as String?,
    createdAt: _dateTime(map['created_at']),
    updatedAt: _dateTime(map['updated_at'] ?? map['created_at']),
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'full_name': fullName,
    'gender': gender,
    'date_of_birth':
        '${dateOfBirth.year.toString().padLeft(4, '0')}-${dateOfBirth.month.toString().padLeft(2, '0')}-${dateOfBirth.day.toString().padLeft(2, '0')}',
    'place_of_birth': placeOfBirth,
    'current_address': address,
    'phone': phone,
    'face_photo_path': facePhotoPath,
    'latitude': latitude,
    'longitude': longitude,
  };
}

class LoanProductRow {
  const LoanProductRow({
    required this.id,
    required this.name,
    required this.frequency,
    required this.defaultTerm,
    required this.minTerm,
    required this.maxTerm,
    required this.periodicRatePercent,
    required this.interestMethod,
    required this.firstDueRule,
    required this.weekendPolicy,
    required this.monthEndRule,
    required this.allocationOrder,
    required this.isActive,
    required this.createdAt,
  });

  final String id;
  final String name;
  final RepaymentFrequency frequency;
  final int defaultTerm;
  final int minTerm;
  final int maxTerm;
  final double periodicRatePercent;
  final String interestMethod;
  final String firstDueRule;
  final String weekendPolicy;
  final String monthEndRule;
  final String allocationOrder;
  final bool isActive;
  final DateTime createdAt;

  factory LoanProductRow.fromMap(Map<String, dynamic> map) => LoanProductRow(
    id: map['id'] as String,
    name: map['name'] as String,
    frequency: RepaymentFrequency.values.firstWhere(
      (item) => item.name == map['repayment_frequency'],
    ),
    defaultTerm: map['default_term'] as int,
    minTerm: map['min_term'] as int,
    maxTerm: map['max_term'] as int,
    periodicRatePercent: _double(map['periodic_rate_percent']),
    interestMethod: map['interest_method'] as String,
    firstDueRule: map['first_due_rule'] as String,
    weekendPolicy: map['weekend_policy'] as String,
    monthEndRule: map['month_end_rule'] as String,
    allocationOrder: map['allocation_order'] as String,
    isActive: map['is_active'] as bool,
    createdAt: _dateTime(map['created_at']),
  );
}

class LoanApplicationRow {
  const LoanApplicationRow({
    required this.id,
    required this.reference,
    required this.customerId,
    required this.productId,
    required this.requestedPrincipal,
    required this.currency,
    required this.term,
    required this.periodicRatePercent,
    required this.status,
    required this.officerId,
    required this.createdAt,
    required this.updatedAt,
    this.submittedAt,
    this.reviewedBy,
    this.reviewedAt,
    this.rejectionReason,
  });

  final String id;
  final String reference;
  final String customerId;
  final String productId;
  final double requestedPrincipal;
  final LoanCurrency currency;
  final int term;
  final double? periodicRatePercent;
  final ApplicationStatus status;
  final String officerId;
  final DateTime? submittedAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? rejectionReason;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory LoanApplicationRow.fromMap(Map<String, dynamic> map) =>
      LoanApplicationRow(
        id: map['id'] as String,
        reference: map['reference'] as String,
        customerId: map['customer_id'] as String,
        productId: map['product_id'] as String,
        requestedPrincipal: _double(map['requested_principal']),
        currency: map['currency'] == 'KHR'
            ? LoanCurrency.khr
            : LoanCurrency.usd,
        term: map['term'] as int,
        periodicRatePercent: map['periodic_rate_percent'] == null
            ? null
            : _double(map['periodic_rate_percent']),
        status: switch (map['status']) {
          'under_review' => ApplicationStatus.underReview,
          'changes_requested' => ApplicationStatus.changesRequested,
          final status => ApplicationStatus.values.byName(status as String),
        },
        officerId: map['officer_id'] as String,
        submittedAt: map['submitted_at'] == null
            ? null
            : _dateTime(map['submitted_at']),
        reviewedBy: map['reviewed_by'] as String?,
        reviewedAt: map['reviewed_at'] == null
            ? null
            : _dateTime(map['reviewed_at']),
        rejectionReason: map['rejection_reason'] as String?,
        createdAt: _dateTime(map['created_at']),
        updatedAt: _dateTime(map['updated_at']),
      );
}

class LoanRow {
  const LoanRow({
    required this.id,
    required this.reference,
    required this.applicationId,
    required this.customerId,
    required this.officerId,
    required this.productId,
    required this.productName,
    required this.frequency,
    required this.currency,
    required this.principal,
    required this.term,
    required this.periodicRatePercent,
    required this.disbursedAt,
    required this.disbursedBy,
    required this.createdAt,
  });

  final String id;
  final String reference;
  final String applicationId;
  final String customerId;
  final String officerId;
  final String productId;
  final String productName;
  final RepaymentFrequency frequency;
  final LoanCurrency currency;
  final double principal;
  final int term;
  final double periodicRatePercent;
  final DateTime disbursedAt;
  final String disbursedBy;
  final DateTime createdAt;

  factory LoanRow.fromMap(Map<String, dynamic> map) => LoanRow(
    id: map['id'] as String,
    reference: map['reference'] as String,
    applicationId: map['application_id'] as String,
    customerId: map['customer_id'] as String,
    officerId: map['officer_id'] as String,
    productId: map['product_id'] as String,
    productName: map['product_name'] as String,
    frequency: RepaymentFrequency.values.firstWhere(
      (item) => item.name == map['repayment_frequency'],
    ),
    currency: map['currency'] == 'KHR' ? LoanCurrency.khr : LoanCurrency.usd,
    principal: _double(map['principal']),
    term: map['term'] as int,
    periodicRatePercent: _double(map['periodic_rate_percent']),
    disbursedAt: _dateTime(map['disbursed_at']),
    disbursedBy: map['disbursed_by'] as String,
    createdAt: _dateTime(map['created_at']),
  );
}

class LoanInstallmentRow {
  const LoanInstallmentRow({
    required this.id,
    required this.loanId,
    required this.installmentNumber,
    required this.dueDate,
    required this.principalDue,
    required this.interestDue,
    required this.principalPaid,
    required this.interestPaid,
    required this.scheduledRemainingPrincipal,
    required this.createdAt,
    this.fullyPaidAt,
  });

  final String id;
  final String loanId;
  final int installmentNumber;
  final DateTime dueDate;
  final double principalDue;
  final double interestDue;
  final double principalPaid;
  final double interestPaid;
  final double scheduledRemainingPrincipal;
  final DateTime? fullyPaidAt;
  final DateTime createdAt;

  double get balance =>
      (principalDue - principalPaid) + (interestDue - interestPaid);

  factory LoanInstallmentRow.fromMap(Map<String, dynamic> map) =>
      LoanInstallmentRow(
        id: map['id'] as String,
        loanId: map['loan_id'] as String,
        installmentNumber: map['installment_number'] as int,
        dueDate: _date(map['due_date']),
        principalDue: _double(map['principal_due']),
        interestDue: _double(map['interest_due']),
        principalPaid: _double(map['principal_paid']),
        interestPaid: _double(map['interest_paid']),
        scheduledRemainingPrincipal: _double(
          map['scheduled_remaining_principal'],
        ),
        fullyPaidAt: map['fully_paid_at'] == null
            ? null
            : _dateTime(map['fully_paid_at']),
        createdAt: _dateTime(map['created_at']),
      );
}

class LoanPaymentRow {
  const LoanPaymentRow({
    required this.id,
    required this.requestId,
    required this.requestFingerprint,
    required this.loanId,
    required this.receiptReference,
    required this.amount,
    required this.paymentDate,
    required this.recordedBy,
    required this.recordedAt,
  });

  final String id;
  final String requestId;
  final String requestFingerprint;
  final String loanId;
  final String receiptReference;
  final double amount;
  final DateTime paymentDate;
  final String recordedBy;
  final DateTime recordedAt;

  factory LoanPaymentRow.fromMap(Map<String, dynamic> map) => LoanPaymentRow(
    id: map['id'] as String,
    requestId: map['request_id'] as String,
    requestFingerprint: map['request_fingerprint'] as String,
    loanId: map['loan_id'] as String,
    receiptReference: map['receipt_reference'] as String,
    amount: _double(map['amount']),
    paymentDate: _date(map['payment_date']),
    recordedBy: map['recorded_by'] as String,
    recordedAt: _dateTime(map['recorded_at']),
  );
}

class LoanPaymentAllocationRow {
  const LoanPaymentAllocationRow({
    required this.id,
    required this.paymentId,
    required this.installmentId,
    required this.principalAmount,
    required this.interestAmount,
    required this.createdAt,
  });

  final String id;
  final String paymentId;
  final String installmentId;
  final double principalAmount;
  final double interestAmount;
  final DateTime createdAt;

  factory LoanPaymentAllocationRow.fromMap(Map<String, dynamic> map) =>
      LoanPaymentAllocationRow(
        id: map['id'] as String,
        paymentId: map['payment_id'] as String,
        installmentId: map['installment_id'] as String,
        principalAmount: _double(map['principal_amount']),
        interestAmount: _double(map['interest_amount']),
        createdAt: _dateTime(map['created_at']),
      );
}

class StaffAuditEventRow {
  const StaffAuditEventRow({
    required this.id,
    required this.staffId,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.details,
    required this.createdAt,
  });

  final int id;
  final String staffId;
  final String action;
  final String entityType;
  final String entityId;
  final Map<String, dynamic> details;
  final DateTime createdAt;

  factory StaffAuditEventRow.fromMap(Map<String, dynamic> map) =>
      StaffAuditEventRow(
        id: map['id'] as int,
        staffId: map['staff_id'] as String,
        action: map['action'] as String,
        entityType: map['entity_type'] as String,
        entityId: map['entity_id'] as String,
        details: Map<String, dynamic>.from(map['details'] as Map),
        createdAt: _dateTime(map['created_at']),
      );
}
