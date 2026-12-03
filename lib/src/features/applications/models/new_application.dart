import 'dart:typed_data';

import '../../customers/models/customer_entity.dart';
import '../../loans/models/loan_currency.dart';
import 'registration_pdf_details.dart';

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
    this.formDetails,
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
  final RegistrationPdfDetails? formDetails;
}
