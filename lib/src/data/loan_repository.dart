import 'dart:typed_data';

import '../models/entities.dart';
import '../features/applications/models/registration_pdf_details.dart';
import '../features/applications/models/new_application.dart';

export '../features/applications/models/new_application.dart';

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
  Future<RegistrationPdfDetails?> applicationFormDetails(String applicationId);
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
