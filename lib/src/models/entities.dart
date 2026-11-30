import 'dart:typed_data';

enum StaffRole { officer, manager }

enum LoanCurrency { usd, khr }

enum RepaymentFrequency { daily, weekly, monthly }

enum ApplicationStatus {
  draft,
  submitted,
  underReview,
  approved,
  rejected,
  changesRequested,
}

enum InstallmentState {
  upcoming,
  dueToday,
  overdue,
  partial,
  paidOnTime,
  paidLate,
}

extension LoanCurrencyX on LoanCurrency {
  String get code => name.toUpperCase();
  int get decimals => this == LoanCurrency.usd ? 2 : 0;
}

extension FrequencyX on RepaymentFrequency {
  String get label => switch (this) {
    RepaymentFrequency.daily => 'Daily · ប្រចាំថ្ងៃ',
    RepaymentFrequency.weekly => 'Weekly · ប្រចាំសប្ដាហ៍',
    RepaymentFrequency.monthly => 'Monthly · ប្រចាំខែ',
  };
}

class StaffUserEntity {
  const StaffUserEntity({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
  });
  final String id;
  final String name;
  final String email;
  final StaffRole role;
}

class StaffMemberEntity {
  const StaffMemberEntity({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    this.employeeCode = '',
    this.phone = '',
    this.gender = '',
    this.dateOfBirth,
    this.nationalId = '',
    this.address = '',
    this.jobTitle = '',
    this.startDate,
    this.notes = '',
    this.avatarPath,
    this.avatarUrl,
    this.avatarBytes,
  });

  final String id;
  final String fullName;
  final String email;
  final StaffRole role;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String employeeCode;
  final String phone;
  final String gender;
  final DateTime? dateOfBirth;
  final String nationalId;
  final String address;
  final String jobTitle;
  final DateTime? startDate;
  final String notes;
  final String? avatarPath;
  final String? avatarUrl;
  final Uint8List? avatarBytes;
}

class CustomerEntity {
  CustomerEntity({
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
    this.photoPath,
    this.photoUrl,
    this.photoBytes,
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
  final String? photoPath;
  final String? photoUrl;
  final Uint8List? photoBytes;

  int ageOn(DateTime date) {
    var value = date.year - dateOfBirth.year;
    if (date.month < dateOfBirth.month ||
        (date.month == dateOfBirth.month && date.day < dateOfBirth.day)) {
      value--;
    }
    return value;
  }
}

class LoanProductEntity {
  const LoanProductEntity({
    required this.id,
    required this.name,
    required this.frequency,
    required this.defaultTerm,
    required this.periodicRatePercent,
  });
  final String id;
  final String name;
  final RepaymentFrequency frequency;
  final int defaultTerm;
  final double periodicRatePercent;
}

abstract final class PeriodicInterestRate {
  // Match the precision of the saved loan rate (numeric(9,6)).
  static final _decimal = RegExp(r'^([0-9]+(\.[0-9]{1,6})?|\.[0-9]{1,6})$');
  static final _khmerDigit = RegExp(r'[០-៩]');

  static double? tryParse(String value) {
    final decimal = value.trim().replaceAllMapped(
      _khmerDigit,
      (match) => (match[0]!.codeUnitAt(0) - '០'.codeUnitAt(0)).toString(),
    );
    if (!_decimal.hasMatch(decimal)) return null;
    final rate = double.tryParse(decimal);
    return rate != null && isValid(rate) ? rate : null;
  }

  static bool isValid(double rate) =>
      rate >= 0 &&
      rate <= 999.999999 &&
      rate == double.parse(rate.toStringAsFixed(6));

  static String format(double rate) =>
      rate.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
}

class LoanApplicationEntity {
  LoanApplicationEntity({
    required this.id,
    required this.reference,
    required this.customerId,
    required this.productId,
    required this.requestedPrincipal,
    required this.currency,
    required this.term,
    required this.status,
    required this.officerId,
    required this.createdAt,
    this.periodicRatePercent,
    this.submittedAt,
    this.reviewedBy,
    this.reviewedAt,
    this.rejectionReason,
  });
  final String id;
  final String reference;
  final String customerId;
  String productId;
  double requestedPrincipal;
  final LoanCurrency currency;
  int term;
  double? periodicRatePercent;
  ApplicationStatus status;
  final String officerId;
  final DateTime createdAt;
  DateTime? submittedAt;
  String? reviewedBy;
  DateTime? reviewedAt;
  String? rejectionReason;
}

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
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final day = DateTime(end.year, end.month, end.day);
    return day.isAfter(due) ? day.difference(due).inDays : 0;
  }

  InstallmentState stateOn(DateTime reportDate) {
    final today = DateTime(reportDate.year, reportDate.month, reportDate.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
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

class LoanPaymentEntity {
  const LoanPaymentEntity({
    required this.id,
    required this.requestId,
    required this.loanId,
    required this.reference,
    required this.amount,
    required this.paymentDate,
    required this.recordedBy,
  });
  final String id;
  final String requestId;
  final String loanId;
  final String reference;
  final double amount;
  final DateTime paymentDate;
  final String recordedBy;
}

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
