import 'package:intl/intl.dart';

import '../../../models/entities.dart';
import 'registration_pdf_details.dart';
import 'loan_form_field_error.dart';

export 'loan_form_field_error.dart';

/// Maps the editable paper form to typed database columns. The requested
/// principal and repayment term live on the parent loan application.
abstract final class LoanApplicationFormData {
  static const _formFields = {
    RegistrationField.date: 'form_date',
    RegistrationField.code: 'paper_code',
    RegistrationField.requestedWords: 'requested_amount_in_words',
    RegistrationField.requestedDuration: 'requested_duration_text',
    RegistrationField.purpose: 'loan_purpose',
    RegistrationField.contractAmount: 'agreement_amount_khr',
    RegistrationField.contractWords: 'agreement_amount_in_words',
    RegistrationField.contractRate: 'agreement_rate_percent',
    RegistrationField.contractDuration: 'agreement_duration_text',
    RegistrationField.adminFee: 'administration_fee_khr',
    RegistrationField.servicePayment: 'service_payment_schedule',
    RegistrationField.collateralPayment: 'collateral_payment_schedule',
    RegistrationField.generalTerms: 'general_terms',
    RegistrationField.specialTerms: 'special_terms',
    RegistrationField.contractDate: 'agreement_date',
    RegistrationField.preparedDate: 'prepared_date',
  };
  static const _borrowerFields = {
    RegistrationField.borrowerId: 'national_id',
    RegistrationField.borrowerJob: 'occupation',
    RegistrationField.borrowerIncome: 'income_khr',
    RegistrationField.borrowerExpenses: 'expenses_khr',
  };
  static const _coBorrowerFields = {
    RegistrationField.coName: 'full_name',
    RegistrationField.coGender: 'gender',
    RegistrationField.coBirthDate: 'date_of_birth',
    RegistrationField.coId: 'national_id',
    RegistrationField.relationship: 'relationship_to_borrower',
    RegistrationField.coJob: 'occupation',
    RegistrationField.coIncome: 'income_khr',
    RegistrationField.coExpenses: 'expenses_khr',
  };
  static const _witnessFields = {RegistrationField.witness: 'full_name'};
  static const _collateralFields = [
    {
      RegistrationField.assetType1: 'asset_type',
      RegistrationField.assetNumber1: 'registration_number',
      RegistrationField.assetDate1: 'registered_on',
    },
    {
      RegistrationField.assetType2: 'asset_type',
      RegistrationField.assetNumber2: 'registration_number',
      RegistrationField.assetDate2: 'registered_on',
    },
  ];
  static const _dates = {
    RegistrationField.date,
    RegistrationField.coBirthDate,
    RegistrationField.assetDate1,
    RegistrationField.assetDate2,
    RegistrationField.contractDate,
    RegistrationField.preparedDate,
  };
  static const _amounts = {
    RegistrationField.borrowerIncome,
    RegistrationField.borrowerExpenses,
    RegistrationField.coIncome,
    RegistrationField.coExpenses,
    RegistrationField.contractAmount,
    RegistrationField.adminFee,
  };
  // Largest integer that is exact on every platform, including the web
  // (JavaScript's Number.MAX_SAFE_INTEGER). It is also within the database
  // check of 9999999999999999 on the KHR amount columns.
  static const _maxAmount = 9007199254740991;
  static final _khmerDigits = RegExp(r'[០-៩]');
  static final _moneySyntax = RegExp(r'^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)$');
  static final _isoDateSyntax = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _localDateSyntax = RegExp(r'^\d{1,2}/\d{1,2}/\d{4}$');
  static final _iso = DateFormat('yyyy-MM-dd');
  static final _localDate = DateFormat('dd/MM/yyyy');

  static bool isDateField(RegistrationField field) => _dates.contains(field);

  static int? tryParseAdministrationFee(String? value) {
    try {
      return _encodeValue(RegistrationField.adminFee, value) as int?;
    } on LoanFormFieldError {
      return null;
    }
  }

  static int? remainingIncome(
    RegistrationPdfDetails details, {
    required bool coBorrower,
  }) {
    final incomeField = coBorrower
        ? RegistrationField.coIncome
        : RegistrationField.borrowerIncome;
    final expenseField = coBorrower
        ? RegistrationField.coExpenses
        : RegistrationField.borrowerExpenses;
    try {
      final income =
          _encodeValue(incomeField, details.fields[incomeField]) as int?;
      final expenses =
          _encodeValue(expenseField, details.fields[expenseField]) as int?;
      return income == null || expenses == null ? null : income - expenses;
    } on LoanFormFieldError {
      return null;
    }
  }

  static String _digits(String value) => value.replaceAllMapped(
    _khmerDigits,
    (match) => (match[0]!.codeUnitAt(0) - '០'.codeUnitAt(0)).toString(),
  );

  static Object? _encodeValue(RegistrationField field, String? input) {
    final value = input?.trim() ?? '';
    if (value.isEmpty) return null;
    if (_dates.contains(field)) {
      final date = _digits(value);
      final parsed = _isoDateSyntax.hasMatch(date)
          ? _iso.tryParseStrict(date)
          : _localDateSyntax.hasMatch(date)
          ? _localDate.tryParseStrict(date)
          : null;
      if (parsed == null ||
          parsed.year < 1 ||
          parsed.year > 9999 ||
          (field == RegistrationField.coBirthDate &&
              parsed.isAfter(DateTime.now()))) {
        throw LoanFormFieldError(field);
      }
      return _iso.format(parsed);
    }
    if (_amounts.contains(field)) {
      final digits = _digits(
        value,
      ).replaceFirst(RegExp(r'\s*(?:KHR|៛|រៀល)$', caseSensitive: false), '');
      final amount = _moneySyntax.hasMatch(digits)
          ? int.tryParse(digits.replaceAll(',', ''))
          : null;
      if (amount == null ||
          amount > _maxAmount ||
          (field == RegistrationField.contractAmount && amount == 0)) {
        throw LoanFormFieldError(field);
      }
      return amount;
    }
    if (field == RegistrationField.coGender) {
      return switch (value.toLowerCase()) {
        'female' || 'ស្រី' => 'female',
        'male' || 'ប្រុស' => 'male',
        'other' || 'ផ្សេងទៀត' => 'other',
        _ => throw LoanFormFieldError(field),
      };
    }
    if (field == RegistrationField.contractRate) {
      final rate = PeriodicInterestRate.tryParse(
        value.replaceFirst(
          RegExp(r'\s*%(?:\s*/\s*(?:installment|វគ្គបង់))?$'),
          '',
        ),
      );
      if (rate == null) throw LoanFormFieldError(field);
      return rate;
    }
    return value;
  }

  static Map<String, Object?> encode(
    RegistrationPdfDetails details,
    CustomerEntity customer,
  ) {
    Map<String, Object?> values(Map<RegistrationField, String> columns) => {
      for (final entry in columns.entries)
        entry.value: _encodeValue(entry.key, details.fields[entry.key]),
    };
    Map<String, Object?> address(RegistrationAddress address, String prefix) =>
        {
          for (final part in RegistrationAddressPart.values)
            '${prefix}_${part.name}': switch (details.addresses[address]?[part]
                ?.trim()) {
              null || '' => null,
              final value => value,
            },
        };
    final currentAddress = customer.address.trim().isNotEmpty
        ? customer.address.trim()
        : details.composedAddress(RegistrationAddress.current);
    return {
      'form': {
        ...values(_formFields),
        ...address(RegistrationAddress.current, 'current'),
        'current_address_text': currentAddress,
      },
      'people': [
        {
          'party_role': 'borrower',
          'full_name': customer.fullName,
          'gender': customer.gender.toLowerCase(),
          'date_of_birth': _iso.format(customer.dateOfBirth),
          'phone': customer.phone,
          'birth_place_text': customer.placeOfBirth,
          ...values(_borrowerFields),
          ...address(RegistrationAddress.borrowerBirth, 'birth'),
        },
        {
          'party_role': 'co_borrower',
          ...values(_coBorrowerFields),
          ...address(RegistrationAddress.coBorrowerBirth, 'birth'),
        },
        {'party_role': 'guarantor_or_witness', ...values(_witnessFields)},
      ],
      'collateral': [
        for (final (index, columns) in _collateralFields.indexed)
          {'item_number': index + 1, ...values(columns)},
      ],
    };
  }

  static RegistrationPdfDetails decode(Map<String, dynamic> row) {
    final people = {
      for (final person in row['loan_application_form_people'] as List<dynamic>)
        person['party_role'] as String: Map<String, dynamic>.from(
          person as Map,
        ),
    };
    final collateral = {
      for (final item
          in row['loan_application_form_collateral'] as List<dynamic>)
        item['item_number'] as int: Map<String, dynamic>.from(item as Map),
    };
    final borrower = people['borrower'] ?? const <String, dynamic>{};
    final coBorrower = people['co_borrower'] ?? const <String, dynamic>{};
    final fields = <RegistrationField, String>{};
    void append(
      Map<RegistrationField, String> columns,
      Map<String, dynamic> record,
    ) {
      for (final entry in columns.entries) {
        if (record[entry.value] case final value?) {
          fields[entry.key] = _dates.contains(entry.key)
              ? _localDate.format(_iso.parseStrict(value as String))
              : value.toString();
        }
      }
    }

    Map<RegistrationAddressPart, String> address(
      Map<String, dynamic> record,
      String prefix,
    ) => {
      for (final part in RegistrationAddressPart.values)
        if (record['${prefix}_${part.name}'] case final String value)
          part: value,
    };
    append(_formFields, row);
    append({
      ..._borrowerFields,
      RegistrationField.borrowerNet: 'remaining_income_khr',
    }, borrower);
    append({
      ..._coBorrowerFields,
      RegistrationField.coNet: 'remaining_income_khr',
    }, coBorrower);
    append(_witnessFields, people['guarantor_or_witness'] ?? const {});
    for (final (index, columns) in _collateralFields.indexed) {
      append(columns, collateral[index + 1] ?? const {});
    }
    return RegistrationPdfDetails(
      fields: fields,
      addresses: {
        RegistrationAddress.current: address(row, 'current'),
        RegistrationAddress.borrowerBirth: address(borrower, 'birth'),
        RegistrationAddress.coBorrowerBirth: address(coBorrower, 'birth'),
      },
    );
  }
}
