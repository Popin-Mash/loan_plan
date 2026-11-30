import 'dart:typed_data';

import '../models/entities.dart';

class NewApplication {
  const NewApplication({
    required this.customer,
    required this.productId,
    required this.principal,
    required this.currency,
    required this.term,
    required this.submitNow,
    this.periodicRatePercent,
    this.createCustomer = true,
    this.photoBytes,
    this.photoExtension = 'jpg',
  });
  final CustomerEntity customer;
  final String productId;
  final double principal;
  final LoanCurrency currency;
  final int term;
  final double? periodicRatePercent;
  final bool submitNow;
  final bool createCustomer;
  final Uint8List? photoBytes;
  final String photoExtension;
}

abstract class LoanRepository {
  Future<List<CustomerEntity>> customers();
  Future<List<LoanProductEntity>> products();
  Future<List<LoanApplicationEntity>> applications();
  Future<List<LoanEntity>> loans();
  Future<List<LoanEntity>> loansForCustomer(String customerId);
  Future<void> updateCustomerAvatar(
    CustomerEntity customer, {
    Uint8List? photoBytes,
    String photoExtension = 'jpg',
  });
  Future<List<LoanPaymentEntity>> payments();
  Future<DashboardTotals?> dashboard({
    required DateTime from,
    required DateTime reportDate,
    RepaymentFrequency? frequency,
    LoanCurrency? currency,
  });
  Future<LoanApplicationEntity> createApplication(NewApplication command);
  Future<LoanApplicationEntity> reviseApplication(
    String id,
    NewApplication command,
  );
  Future<void> requestApplicationChanges(String id, String reason);
  Future<void> submitApplication(String applicationId);
  Future<void> reviewApplication(
    String applicationId, {
    required bool approve,
    String? reason,
  });
  Future<LoanEntity> disburse(String applicationId, DateTime disbursementDate);
  Future<LoanPaymentEntity> recordPayment({
    required String loanId,
    required double amount,
    required DateTime paymentDate,
    required String requestId,
    required String reference,
  });
}
