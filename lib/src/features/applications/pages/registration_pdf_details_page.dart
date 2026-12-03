import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../../models/entities.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/registration_borrower_table.dart';
import '../../../widgets/workflow.dart';
import '../models/loan_application_form_data.dart';
import '../models/registration_pdf_details.dart';

class RegistrationPdfDetailsPage extends StatefulWidget {
  const RegistrationPdfDetailsPage({
    super.key,
    required this.customer,
    required this.initial,
  });

  final CustomerEntity customer;
  final RegistrationPdfDetails initial;

  @override
  State<RegistrationPdfDetailsPage> createState() =>
      _RegistrationPdfDetailsPageState();
}

enum _DetailsSection {
  borrower('Borrower', 'អ្នកខ្ចី'),
  collateral('Collateral', 'ទ្រព្យធានា'),
  agreement('Agreement', 'កិច្ចសន្យា'),
  signatures('Signatures', 'ហត្ថលេខា');

  const _DetailsSection(this.english, this.khmer);
  final String english;
  final String khmer;
}

class _RegistrationPdfDetailsPageState extends State<RegistrationPdfDetailsPage>
    with SingleTickerProviderStateMixin {
  late final _fields = Map.of(widget.initial.fields);
  late final _addresses = {
    for (final address in RegistrationAddress.values)
      address: <RegistrationAddressPart, String>{
        ...?widget.initial.addresses[address],
      },
  };
  final _controllers = <RegistrationField, TextEditingController>{};
  static final _dateFormat = DateFormat('dd/MM/yyyy');
  static const _moneyFields = {
    RegistrationField.contractAmount,
    RegistrationField.adminFee,
  };

  String? _validationMessage;
  late final _tabs = TabController(
    length: _DetailsSection.values.length,
    vsync: this,
  );
  _DetailsSection _section = _DetailsSection.borrower;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      final section = _DetailsSection.values[_tabs.index];
      if (section != _section) setState(() => _section = section);
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _tabs.dispose();
    super.dispose();
  }

  TextEditingController _controllerFor(RegistrationField field) =>
      _controllers.putIfAbsent(
        field,
        () => TextEditingController(text: _fields[field] ?? ''),
      );

  Future<void> _pickDate(RegistrationField field) async {
    final now = DateTime.now();
    final currentText = (_fields[field] ?? '').trim();
    final parsed =
        _dateFormat.tryParseStrict(currentText) ??
        DateTime.tryParse(currentText);
    final initial = parsed != null && parsed.year >= 1950 && parsed.year <= 2100
        ? parsed
        : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1950),
      lastDate: DateTime(now.year + 20),
      helpText: workflowText(field.english, field.khmer),
    );
    if (!mounted || picked == null) return;
    final formatted = _dateFormat.format(picked);
    _fields[field] = formatted;
    _controllerFor(field).text = formatted;
    setState(() {});
  }

  void _finish() {
    FocusScope.of(context).unfocus();
    final details = RegistrationPdfDetails(
      fields: Map.of(_fields),
      addresses: {
        for (final entry in _addresses.entries) entry.key: Map.of(entry.value),
      },
      sketch: widget.initial.sketch,
    );
    try {
      final toValidate = RegistrationPdfDetails(
        fields: Map.of(details.fields)..remove(RegistrationField.adminFee),
        addresses: details.addresses,
        sketch: details.sketch,
      );
      LoanApplicationFormData.encode(toValidate, widget.customer);
    } on LoanFormFieldError catch (error) {
      final section = switch (error.field) {
        RegistrationField.assetDate1 ||
        RegistrationField.assetDate2 => _DetailsSection.collateral,
        RegistrationField.contractAmount ||
        RegistrationField.contractRate ||
        RegistrationField.adminFee ||
        RegistrationField.contractDate => _DetailsSection.agreement,
        RegistrationField.preparedDate => _DetailsSection.signatures,
        _ => _DetailsSection.borrower,
      };
      _tabs.animateTo(section.index);
      final field = workflowText(error.field.english, error.field.khmer);
      setState(
        () => _validationMessage = workflowText(
          'Check the format for $field. Use DD/MM/YYYY for dates and whole riel for amounts.',
          'សូមពិនិត្យទម្រង់ $field។ ប្រើ ថ្ងៃ/ខែ/ឆ្នាំ សម្រាប់កាលបរិច្ឆេទ និងចំនួនគត់សម្រាប់ប្រាក់រៀល។',
        ),
      );
      return;
    }
    Navigator.of(context).pop(details);
  }

  String? _hintFor(RegistrationField field) => switch (field) {
    RegistrationField.assetType1 || RegistrationField.assetType2 =>
      workflowText('e.g. Land title, Moto card', 'ឧ. ប្លង់ដី, កាតគ្រីម៉ូតូ'),
    RegistrationField.assetNumber1 || RegistrationField.assetNumber2 =>
      workflowText('Document or plate number', 'លេខឯកសារ ឬផ្លាកលេខ'),
    RegistrationField.assetDate1 ||
    RegistrationField.assetDate2 ||
    RegistrationField.contractDate ||
    RegistrationField.preparedDate ||
    RegistrationField.approvedDate => 'DD/MM/YYYY',
    RegistrationField.contractAmount => workflowText(
      'e.g. 1,000,000',
      'ឧ. 1,000,000',
    ),
    RegistrationField.contractWords => workflowText(
      'e.g. One million riel',
      'ឧ. មួយលានរៀល',
    ),
    RegistrationField.contractRate => workflowText(
      'e.g. 0.25% / installment',
      'ឧ. 0.25% / វគ្គបង់',
    ),
    RegistrationField.contractDuration => workflowText(
      'e.g. 12 months',
      'ឧ. ១២ ខែ',
    ),
    RegistrationField.adminFee => '0',
    RegistrationField.servicePayment => workflowText(
      'e.g. Paid at disbursement',
      'ឧ. បង់ពេលបញ្ចេញប្រាក់',
    ),
    RegistrationField.collateralPayment => workflowText(
      'e.g. None or fee schedule',
      'ឧ. គ្មាន ឬតាមកាលវិភាគ',
    ),
    RegistrationField.generalTerms => workflowText(
      'Standard repayment rules and borrower obligations',
      'លក្ខខណ្ឌសងប្រាក់ និងកាតព្វកិច្ចទូទៅរបស់អ្នកខ្ចី',
    ),
    RegistrationField.specialTerms => workflowText(
      'Any special conditions approved for this loan',
      'លក្ខខណ្ឌពិសេសបន្ថែមសម្រាប់កម្ចីនេះ',
    ),
    RegistrationField.witness => workflowText(
      'Full name of guarantor or witness',
      'ឈ្មោះពេញអ្នកធានា ឬសាក្សី',
    ),
    _ => null,
  };

  Widget _field(RegistrationField field, {int lines = 1, int? maxLength}) {
    final isDate =
        LoanApplicationFormData.isDateField(field) ||
        field == RegistrationField.approvedDate;
    final isMoney = _moneyFields.contains(field);
    return TextFormField(
      key: ValueKey(field),
      controller: _controllerFor(field),
      onChanged: (value) => _fields[field] = value.trim(),
      keyboardType: isMoney ? TextInputType.number : null,
      minLines: lines,
      maxLines: lines,
      maxLength: maxLength,
      decoration: InputDecoration(
        labelText: workflowText(field.english, field.khmer),
        hintText: _hintFor(field),
        floatingLabelBehavior: FloatingLabelBehavior.always,
        suffixText: isMoney ? '៛' : null,
        suffixIcon: isDate
            ? IconButton(
                tooltip: workflowText('Pick date', 'ជ្រើសរើសថ្ងៃខែឆ្នាំ'),
                onPressed: () => _pickDate(field),
                icon: const Icon(Icons.calendar_today_outlined, size: 19),
              )
            : null,
      ),
    );
  }

  List<Widget> _group(List<RegistrationField> fields) => [
    WorkflowColumns(breakpoint: 540, children: fields.map(_field).toList()),
    const SizedBox(height: 12),
  ];

  Widget _customerValue(String label, String value) => InputDecorator(
    decoration: InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      filled: true,
      fillColor: AppColors.canvas,
    ),
    child: Text(value),
  );

  Widget _panel(String title, String subtitle, List<Widget> fields) =>
      WorkflowPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            ...fields,
          ],
        ),
      );

  Widget _sectionContent() => switch (_section) {
    _DetailsSection.borrower => RegistrationBorrowerTable(
      useStoredAmounts: true,
      collapseOptional: false,
      details: RegistrationPdfDetails(fields: _fields, addresses: _addresses),
      name: _customerValue(
        'application_full_name'.tr,
        widget.customer.fullName,
      ),
      gender: _customerValue(
        'application_gender'.tr,
        'gender_${widget.customer.gender.toLowerCase()}'.tr,
      ),
      birthDate: _customerValue(
        'application_birth_date'.tr,
        workflowDate(widget.customer.dateOfBirth),
      ),
      phone: _customerValue('application_phone'.tr, widget.customer.phone),
      birthPlace: _customerValue(
        'application_birth_place'.tr,
        widget.customer.placeOfBirth,
      ),
      currentAddress:
          widget.initial.composedAddress(RegistrationAddress.current).isEmpty &&
              widget.customer.address.trim().isNotEmpty
          ? Text(
              widget.customer.address.trim(),
              style: Theme.of(context).textTheme.bodyMedium,
            )
          : null,
    ),
    _DetailsSection.collateral => _panel(
      workflowText('Collateral details', 'ព័ត៌មានទ្រព្យធានា'),
      workflowText(
        'Optional assets pledged to secure the loan (leave blank if unsecured).',
        'ទ្រព្យធានាបន្ថែមសម្រាប់កម្ចីនេះ (អាចទុកទំនេរប្រសិនបើគ្មាន)។',
      ),
      [
        ..._group([
          RegistrationField.assetType1,
          RegistrationField.assetNumber1,
          RegistrationField.assetDate1,
        ]),
        ..._group([
          RegistrationField.assetType2,
          RegistrationField.assetNumber2,
          RegistrationField.assetDate2,
        ]),
      ],
    ),
    _DetailsSection.agreement => _panel(
      workflowText('Loan agreement', 'កិច្ចសន្យាខ្ចីប្រាក់'),
      workflowText(
        'Optional printed contract fields and special repayment terms.',
        'ព័ត៌មានបន្ថែមសម្រាប់កិច្ចសន្យាបោះពុម្ព និងលក្ខខណ្ឌពិសេស (មិនតម្រូវ)។',
      ),
      [
        ..._group([
          RegistrationField.contractAmount,
          RegistrationField.contractWords,
        ]),
        ..._group([
          RegistrationField.contractRate,
          RegistrationField.contractDuration,
          RegistrationField.contractDate,
        ]),
        ..._group([
          RegistrationField.servicePayment,
          RegistrationField.collateralPayment,
        ]),
        _field(RegistrationField.generalTerms, lines: 3, maxLength: 550),
        const SizedBox(height: 12),
        _field(RegistrationField.specialTerms, lines: 4, maxLength: 750),
      ],
    ),
    _DetailsSection.signatures => _panel(
      workflowText('Witness and signatures', 'សាក្សី និងហត្ថលេខា'),
      workflowText(
        'Optional guarantor/witness name and form preparation date.',
        'ឈ្មោះអ្នកធានា ឬសាក្សី និងកាលបរិច្ឆេទរៀបចំឯកសារ (មិនតម្រូវ)។',
      ),
      [
        ..._group([RegistrationField.witness, RegistrationField.preparedDate]),
      ],
    ),
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        workflowText('Application details', 'ព័ត៌មានពាក្យស្នើសុំ'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      bottom: TabBar(
        controller: _tabs,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        onTap: (_) => FocusScope.of(context).unfocus(),
        tabs: [
          for (final section in _DetailsSection.values)
            Tab(text: workflowText(section.english, section.khmer)),
        ],
      ),
    ),
    body: SafeArea(
      top: false,
      bottom: false,
      child: SingleChildScrollView(
        key: PageStorageKey(_section),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.tealBackground,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        size: 18,
                        color: AppColors.teal,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          workflowText(
                            'These optional fields are saved with the application.',
                            'ព័ត៌មានបន្ថែមទាំងនេះនឹងរក្សាទុកជាមួយពាក្យស្នើសុំ។',
                          ),
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: AppColors.ink),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _sectionContent(),
              ],
            ),
          ),
        ),
      ),
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_validationMessage case final message?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          FilledButton.icon(
            onPressed: _finish,
            icon: const Icon(Icons.check),
            label: Text(workflowText('Use details', 'ប្រើព័ត៌មាននេះ')),
          ),
        ],
      ),
    ),
  );
}
