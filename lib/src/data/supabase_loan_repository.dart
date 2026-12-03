import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/entities.dart';
import '../features/applications/models/loan_application_form_data.dart';
import '../features/applications/models/registration_pdf_details.dart';
import 'loan_repository.dart';

class SupabaseLoanRepository implements LoanRepository {
  SupabaseLoanRepository({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;
  SupabaseClient get _db => _client ?? Supabase.instance.client;
  static const _uuid = Uuid();

  @override
  Future<List<CustomerEntity>> customers() async {
    final rows = await _readAllRows(
      (from, to) => _db
          .from('customers')
          .select()
          .order('full_name')
          .order('id')
          .range(from, to)
          .count(CountOption.exact),
    );
    return Future.wait(
      rows.map<Future<CustomerEntity>>((row) async {
        final path = row['face_photo_path'] as String?;
        final url = await _signedFacePhotoUrl(path);
        return _customer(row, photoUrl: url);
      }),
    );
  }

  Future<String?> _signedFacePhotoUrl(String? path) async {
    if (path == null || path.isEmpty) return null;
    try {
      return await _db.storage
          .from('customer-faces')
          .createSignedUrl(path, 3600);
    } on Exception {
      return null;
    }
  }

  @override
  Future<List<LoanProductEntity>> products() async {
    final rows = await _db
        .from('loan_products')
        .select()
        .eq('is_active', true)
        .order('name');
    return rows
        .map<LoanProductEntity>(
          (row) => LoanProductEntity(
            id: row['id'] as String,
            name: row['name'] as String,
            frequency: _frequency(row['repayment_frequency'] as String),
            defaultTerm: row['default_term'] as int,
            minTerm: row['min_term'] as int? ?? 1,
            maxTerm: row['max_term'] as int? ?? 365,
            periodicRatePercent: (row['periodic_rate_percent'] as num)
                .toDouble(),
          ),
        )
        .toList();
  }

  @override
  Future<List<LoanApplicationEntity>> applications() async {
    final rows = await _readAllRows(
      (from, to) => _db
          .from('loan_applications')
          .select()
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(from, to)
          .count(CountOption.exact),
    );
    return rows.map<LoanApplicationEntity>(_application).toList();
  }

  @override
  Future<List<LoanEntity>> loans() async {
    final rows = await _readAllRows(
      (from, to) => _db
          .from('loans')
          .select('*, loan_installments(*)')
          .order('disbursed_at', ascending: false)
          .order('id', ascending: false)
          .range(from, to)
          .count(CountOption.exact),
    );
    final result = <LoanEntity>[];
    for (final row in rows) {
      result.add(await _completeLoan(row));
    }
    return result;
  }

  @override
  Future<List<LoanEntity>> loansForCustomer(String customerId) async {
    final rows = await _readAllRows(
      (from, to) => _db
          .from('loans')
          .select('*, loan_installments(*)')
          .eq('customer_id', customerId)
          .order('disbursed_at', ascending: false)
          .order('id', ascending: false)
          .range(from, to)
          .count(CountOption.exact),
    );
    final history = <LoanEntity>[];
    for (final row in rows) {
      history.add(await _completeLoan(row));
    }
    return history;
  }

  @override
  Future<void> updateCustomerAvatar(
    CustomerEntity customer, {
    Uint8List? photoBytes,
    String photoExtension = 'jpg',
  }) async {
    final staffId = _db.auth.currentUser?.id;
    if (staffId == null) {
      throw StateError('Sign in before changing a customer photo.');
    }
    if (customer.officerId != staffId) {
      throw StateError('Only the assigned officer can change this photo.');
    }
    String? newPath;
    if (photoBytes != null) {
      final extension = _safeImageExtension(photoExtension);
      newPath = '${customer.id}/$staffId/${_uuid.v4()}.$extension';
      await _db.storage
          .from('customer-faces')
          .uploadBinary(
            newPath,
            photoBytes,
            fileOptions: FileOptions(contentType: _imageContentType(extension)),
          );
    }
    try {
      await _db
          .from('customers')
          .update({'face_photo_path': newPath})
          .eq('id', customer.id)
          .select('id')
          .single();
    } catch (_) {
      if (newPath != null) {
        try {
          await _db.storage.from('customer-faces').remove([newPath]);
        } on Exception {
          // Preserve the original update error.
        }
      }
      rethrow;
    }
    final oldPath = customer.photoPath;
    if (oldPath != null && oldPath != newPath) {
      try {
        await _db.storage.from('customer-faces').remove([oldPath]);
      } on Exception {
        // The database update already succeeded; ignore cleanup errors.
      }
    }
  }

  static String _safeImageExtension(String extension) {
    final normalized = extension.trim().toLowerCase();
    return const {'jpg', 'jpeg', 'png', 'webp'}.contains(normalized)
        ? normalized
        : 'jpg';
  }

  static String _imageContentType(String extension) => switch (extension) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    _ => 'image/jpeg',
  };

  Future<List<Map<String, dynamic>>> _readAllRows(
    Future<PostgrestResponse<PostgrestList>> Function(int from, int to) fetch,
  ) async {
    const pageSize = 200;
    final rows = <String, Map<String, dynamic>>{};
    var offset = 0;
    while (true) {
      final page = await fetch(offset, offset + pageSize - 1);
      for (final row in page.data) {
        rows[row['id'] as String] = row;
      }
      offset += page.data.length;
      if (page.data.isEmpty || offset >= page.count) {
        return rows.values.toList();
      }
    }
  }

  Future<LoanEntity> _completeLoan(Map<String, dynamic> row) async {
    final embedded = row['loan_installments'] as List<dynamic>?;
    if ((embedded?.length ?? 0) >= (row['term'] as int)) return _loan(row);

    final installments = await _readAllRows(
      (from, to) => _db
          .from('loan_installments')
          .select()
          .eq('loan_id', row['id'])
          .order('installment_number', ascending: true)
          .range(from, to)
          .count(CountOption.exact),
    );
    return _loan({...row, 'loan_installments': installments});
  }

  LoanEntity _loan(Map<String, dynamic> row) {
    final rawItems =
        (row['loan_installments'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>()
            .toList()
          ..sort(
            (a, b) => (a['installment_number'] as int).compareTo(
              b['installment_number'] as int,
            ),
          );
    return LoanEntity(
      id: row['id'] as String,
      reference: row['reference'] as String,
      applicationId: row['application_id'] as String,
      customerId: row['customer_id'] as String,
      productName: row['product_name'] as String,
      frequency: _frequency(row['repayment_frequency'] as String),
      currency: _currency(row['currency'] as String),
      principal: (row['principal'] as num).toDouble(),
      term: row['term'] as int,
      periodicRatePercent: (row['periodic_rate_percent'] as num).toDouble(),
      disbursedAt: DateTime.parse(row['disbursed_at'] as String).toLocal(),
      disbursedBy: row['disbursed_by'] as String,
      installments: rawItems
          .map(
            (item) => LoanInstallmentEntity(
              id: item['id'] as String,
              number: item['installment_number'] as int,
              dueDate: DateTime.parse(item['due_date'] as String),
              principalDue: (item['principal_due'] as num).toDouble(),
              interestDue: (item['interest_due'] as num).toDouble(),
              remainingPrincipal: (item['scheduled_remaining_principal'] as num)
                  .toDouble(),
              principalPaid: (item['principal_paid'] as num).toDouble(),
              interestPaid: (item['interest_paid'] as num).toDouble(),
              fullyPaidAt: item['fully_paid_at'] == null
                  ? null
                  : DateTime.parse(item['fully_paid_at'] as String).toLocal(),
            ),
          )
          .toList(),
    );
  }

  @override
  Future<List<LoanPaymentEntity>> payments() async {
    final rows = await _readAllRows(
      (from, to) => _db
          .from('loan_payments')
          .select()
          .order('payment_date', ascending: false)
          .order('id', ascending: false)
          .range(from, to)
          .count(CountOption.exact),
    );
    return rows.map(_payment).toList();
  }

  @override
  Future<DashboardTotals?> dashboard({
    required DateTime from,
    required DateTime reportDate,
    RepaymentFrequency? frequency,
    LoanCurrency? currency,
  }) async {
    final rows =
        await _db.rpc(
              'portfolio_dashboard',
              params: {
                'p_from_date': _date(from),
                'p_report_date': _date(reportDate),
                'p_frequency': frequency?.name,
                'p_currency': currency?.code,
              },
            )
            as List<dynamic>;
    Map<LoanCurrency, double> values(String key) => {
      for (final code in LoanCurrency.values) code: 0,
      for (final row in rows.cast<Map<String, dynamic>>())
        _currency(row['currency'] as String): (row[key] as num).toDouble(),
    };
    return DashboardTotals(
      disbursed: values('total_disbursed'),
      outstanding: values('outstanding_principal'),
      dueToday: values('due_today'),
      collectedToday: values('collected_today'),
      overdue: values('overdue_amount'),
    );
  }

  @override
  Future<LoanApplicationEntity> createApplication(
    NewApplication command,
  ) async {
    final form = command.formDetails;
    final formPayload = form == null
        ? null
        : LoanApplicationFormData.encode(form, command.customer);
    if (command.currency != LoanCurrency.khr) {
      throw ArgumentError.value(
        command.currency,
        'currency',
        'Only KHR currency is supported',
      );
    }
    final rate = command.periodicRatePercent;
    if (rate != null && !PeriodicInterestRate.isValid(rate)) {
      throw ArgumentError.value(rate, 'periodicRatePercent', 'Invalid rate');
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

    String? photoPath;
    if (command.createCustomer && command.photoBytes != null) {
      final staffId = _db.auth.currentUser?.id;
      if (staffId == null) {
        throw StateError('Sign in before uploading a photo.');
      }
      final extension = _safeImageExtension(command.photoExtension);
      photoPath = '${command.customer.id}/$staffId/${_uuid.v4()}.$extension';
      await _db.storage
          .from('customer-faces')
          .uploadBinary(
            photoPath,
            command.photoBytes!,
            fileOptions: FileOptions(contentType: _imageContentType(extension)),
          );
    }

    final customer = command.customer;
    final newCustomer = command.createCustomer;
    final Map<String, dynamic> result;
    try {
      result = await _db.rpc<Map<String, dynamic>>(
        formPayload == null
            ? 'create_customer_application'
            : 'create_customer_application_with_form',
        params: {
          'p_customer_id': customer.id,
          'p_create_customer': newCustomer,
          if (newCustomer) ...{
            'p_full_name': customer.fullName,
            'p_gender': customer.gender.toLowerCase(),
            'p_date_of_birth': _date(customer.dateOfBirth),
            'p_place_of_birth': customer.placeOfBirth,
            'p_address': customer.address,
            'p_phone': customer.phone,
            'p_latitude': customer.latitude,
            'p_longitude': customer.longitude,
            'p_face_photo_path': photoPath,
          },
          'p_product_id': command.productId,
          'p_principal': command.principal,
          'p_term': command.term,
          'p_periodic_rate_percent': rate,
          'p_submit': command.submitNow,
          'p_form': ?formPayload,
        },
      );
    } on PostgrestException catch (error) {
      // A database rejection rolls back customer and application creation.
      // Leave the upload alone after a transport error with an unknown outcome.
      if (photoPath != null &&
          const {
            '22000',
            '22007',
            '22008',
            '22023',
            '22P02',
            '23502',
            '23503',
            '23505',
            '23514',
            '42501',
            'P0001',
            'PGRST202',
          }.contains(error.code)) {
        try {
          await _db.storage.from('customer-faces').remove([photoPath]);
        } on Exception {
          // Preserve the original application error.
        }
      }
      rethrow;
    }
    final row = await _db
        .from('loan_applications')
        .select()
        .eq('id', result['application_id'] as String)
        .single();
    return _application(row);
  }

  @override
  Future<RegistrationPdfDetails?> applicationFormDetails(
    String applicationId,
  ) async {
    final row = await _db
        .from('loan_application_forms')
        .select(
          '*, loan_application_form_people(*), loan_application_form_collateral(*)',
        )
        .eq('application_id', applicationId)
        .maybeSingle();
    return row == null ? null : LoanApplicationFormData.decode(row);
  }

  @override
  Future<LoanApplicationEntity> reviseApplication(
    String id,
    NewApplication command,
  ) async {
    final form = command.formDetails;
    final row = await _db.rpc<Map<String, dynamic>>(
      form == null
          ? 'revise_loan_application'
          : 'revise_loan_application_with_form',
      params: {
        'p_application_id': id,
        'p_product_id': command.productId,
        'p_principal': command.principal,
        'p_term': command.term,
        'p_periodic_rate_percent': command.periodicRatePercent,
        'p_submit': command.submitNow,
        if (form != null)
          'p_form': LoanApplicationFormData.encode(form, command.customer),
      },
    );
    return _application(row);
  }

  @override
  Future<void> requestApplicationChanges(String id, String reason) async {
    await _db.rpc(
      'request_loan_application_changes',
      params: {'p_application_id': id, 'p_reason': reason},
    );
  }

  @override
  Future<void> submitApplication(String applicationId) async {
    await _db.rpc(
      'submit_loan_application',
      params: {'p_application_id': applicationId},
    );
  }

  @override
  Future<void> reviewApplication(
    String applicationId, {
    required bool approve,
    String? reason,
  }) async {
    await _db.rpc(
      'review_loan_application',
      params: {
        'p_application_id': applicationId,
        'p_approve': approve,
        'p_rejection_reason': reason,
      },
    );
  }

  @override
  Future<LoanEntity> disburse(
    String applicationId,
    DateTime disbursementDate,
  ) async {
    final result =
        await _db.rpc(
              'disburse_loan',
              params: {
                'p_application_id': applicationId,
                'p_disbursement_date': _date(disbursementDate),
              },
            )
            as Map<String, dynamic>;
    final row = await _db
        .from('loans')
        .select('*, loan_installments(*)')
        .eq('id', result['loan_id'] as String)
        .single();
    return _completeLoan(row);
  }

  @override
  Future<LoanPaymentEntity> recordPayment({
    required String loanId,
    required double amount,
    required DateTime paymentDate,
    required String requestId,
    required String reference,
  }) async {
    final result =
        await _db.rpc(
              'record_loan_payment',
              params: {
                'p_loan_id': loanId,
                'p_amount': amount,
                'p_payment_date': _date(paymentDate),
                'p_request_id': requestId,
                'p_receipt_reference': reference,
              },
            )
            as Map<String, dynamic>;
    final row = await _db
        .from('loan_payments')
        .select()
        .eq('id', result['payment_id'] as String)
        .single();
    return _payment(row);
  }

  LoanPaymentEntity _payment(Map<String, dynamic> row) => LoanPaymentEntity(
    id: row['id'] as String,
    requestId: row['request_id'] as String,
    loanId: row['loan_id'] as String,
    reference: row['receipt_reference'] as String,
    amount: (row['amount'] as num).toDouble(),
    paymentDate: DateTime.parse(row['payment_date'] as String),
    recordedBy: row['recorded_by'] as String,
  );

  CustomerEntity _customer(Map<String, dynamic> row, {String? photoUrl}) =>
      CustomerEntity(
        id: row['id'] as String,
        fullName: row['full_name'] as String,
        gender: row['gender'] as String,
        dateOfBirth: DateTime.parse(row['date_of_birth'] as String),
        placeOfBirth: row['place_of_birth'] as String,
        address: row['current_address'] as String,
        phone: row['phone'] as String,
        latitude: (row['latitude'] as num).toDouble(),
        longitude: (row['longitude'] as num).toDouble(),
        officerId: row['officer_id'] as String,
        photoPath: row['face_photo_path'] as String?,
        photoUrl: photoUrl,
      );

  LoanApplicationEntity _application(Map<String, dynamic> row) =>
      LoanApplicationEntity(
        id: row['id'] as String,
        reference: row['reference'] as String,
        customerId: row['customer_id'] as String,
        productId: row['product_id'] as String,
        requestedPrincipal: (row['requested_principal'] as num).toDouble(),
        currency: _currency(row['currency'] as String),
        term: row['term'] as int,
        periodicRatePercent: (row['periodic_rate_percent'] as num?)?.toDouble(),
        status: _status(row['status'] as String),
        officerId: row['officer_id'] as String,
        createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
        submittedAt: row['submitted_at'] == null
            ? null
            : DateTime.parse(row['submitted_at'] as String).toLocal(),
        reviewedBy: row['reviewed_by'] as String?,
        reviewedAt: row['reviewed_at'] == null
            ? null
            : DateTime.parse(row['reviewed_at'] as String).toLocal(),
        rejectionReason: row['rejection_reason'] as String?,
      );

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  static LoanCurrency _currency(String value) =>
      value.toUpperCase() == 'KHR' ? LoanCurrency.khr : LoanCurrency.usd;
  static RepaymentFrequency _frequency(String value) =>
      RepaymentFrequency.values.firstWhere((item) => item.name == value);
  static ApplicationStatus _status(String value) => switch (value) {
    'under_review' => ApplicationStatus.underReview,
    'changes_requested' => ApplicationStatus.changesRequested,
    _ => ApplicationStatus.values.firstWhere((item) => item.name == value),
  };
}
