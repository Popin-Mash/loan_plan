import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../features/applications/models/loan_application_form_data.dart';
import '../features/applications/models/registration_pdf_details.dart';
import '../models/entities.dart';
import '../theme/app_theme.dart';
import 'common.dart';
import 'workflow.dart';

/// User-friendly customer and co-borrower input sections backing the loan
/// application and paper-form export.
class RegistrationBorrowerTable extends StatefulWidget {
  const RegistrationBorrowerTable({
    super.key,
    required this.details,
    required this.name,
    required this.gender,
    required this.birthDate,
    required this.phone,
    required this.birthPlace,
    this.currentAddress,
    this.requireCurrentAddress = false,
    this.onCurrentAddressChanged,
    this.useStoredAmounts = false,
    this.requestedAmount,
    this.collapseOptional = false,
    this.showLoanRequestSection = true,
  });

  final RegistrationPdfDetails details;
  final Widget name;
  final Widget gender;
  final Widget birthDate;
  final Widget phone;
  final Widget birthPlace;
  final Widget? currentAddress;
  final bool requireCurrentAddress;
  final ValueChanged<String>? onCurrentAddressChanged;
  final bool useStoredAmounts;
  final Widget? requestedAmount;

  /// When true, optional sections (job & income, co-borrower, paper-form info,
  /// and detailed birth addresses) start collapsed unless they already contain
  /// saved values.
  final bool collapseOptional;

  /// Whether to show the loan request amount field inside the extra section.
  /// Step 0 of the guided wizard sets this false because loan terms have their
  /// own dedicated step.
  final bool showLoanRequestSection;

  @override
  State<RegistrationBorrowerTable> createState() =>
      _RegistrationBorrowerTableState();
}

class _RegistrationBorrowerTableState extends State<RegistrationBorrowerTable> {
  final _fieldControllers = <RegistrationField, TextEditingController>{};
  final _addressControllers =
      <(RegistrationAddress, RegistrationAddressPart), TextEditingController>{};

  static final _dateFormat = DateFormat('dd/MM/yyyy');
  static const _moneyFields = {
    RegistrationField.borrowerIncome,
    RegistrationField.borrowerExpenses,
    RegistrationField.coIncome,
    RegistrationField.coExpenses,
  };

  RegistrationPdfDetails get details => widget.details;

  @override
  void dispose() {
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    for (final controller in _addressControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerForField(RegistrationField field) =>
      _fieldControllers.putIfAbsent(
        field,
        () => TextEditingController(text: details.fields[field] ?? ''),
      );

  TextEditingController _controllerForAddress(
    RegistrationAddress address,
    RegistrationAddressPart part,
  ) => _addressControllers.putIfAbsent(
    (address, part),
    () => TextEditingController(text: details.addresses[address]?[part] ?? ''),
  );

  bool _hasFields(Iterable<RegistrationField> fields) =>
      fields.any((field) => (details.fields[field] ?? '').trim().isNotEmpty);

  bool _hasAddress(RegistrationAddress address) =>
      details.composedAddress(address).isNotEmpty;

  Future<void> _pickDate(RegistrationField field) async {
    final now = DateTime.now();
    final currentText = (details.fields[field] ?? '').trim();
    final parsed =
        _dateFormat.tryParseStrict(currentText) ??
        DateTime.tryParse(currentText);
    final isBirth = field == RegistrationField.coBirthDate;
    final initial = parsed != null && parsed.year >= 1920 && parsed.year <= 2100
        ? (isBirth && parsed.isAfter(now) ? now : parsed)
        : (isBirth ? DateTime(1995, 1, 1) : now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1920),
      lastDate: isBirth ? now : DateTime(now.year + 20),
      helpText: workflowText(field.english, field.khmer),
    );
    if (!mounted || picked == null) return;
    final formatted = _dateFormat.format(picked);
    details.fields[field] = formatted;
    _controllerForField(field).text = formatted;
    setState(() {});
  }

  String? _hintFor(RegistrationField field) => switch (field) {
    RegistrationField.date => 'DD/MM/YYYY',
    RegistrationField.code => workflowText('e.g. APP-001', 'ឧ. APP-001'),
    RegistrationField.borrowerId ||
    RegistrationField.coId => workflowText('e.g. 012345678', 'ឧ. 012345678'),
    RegistrationField.coName => workflowText(
      'Full name of co-borrower',
      'ឈ្មោះពេញអ្នករួមខ្ចី',
    ),
    RegistrationField.coBirthDate => 'DD/MM/YYYY',
    RegistrationField.relationship => workflowText(
      'e.g. Spouse, Parent',
      'ឧ. ប្តី/ប្រពន្ធ, ឪពុកម្តាយ',
    ),
    RegistrationField.borrowerJob || RegistrationField.coJob => workflowText(
      'e.g. Shopkeeper, Farmer',
      'ឧ. លក់ដូរ, កសិករ',
    ),
    RegistrationField.borrowerIncome || RegistrationField.coIncome =>
      workflowText('e.g. 1,500,000', 'ឧ. 1,500,000'),
    RegistrationField.borrowerExpenses ||
    RegistrationField.coExpenses => workflowText('e.g. 600,000', 'ឧ. 600,000'),
    RegistrationField.requestedWords => workflowText(
      'e.g. One million riel',
      'ឧ. មួយលានរៀល',
    ),
    RegistrationField.requestedDuration => workflowText(
      'e.g. 12 months',
      'ឧ. ១២ ខែ',
    ),
    RegistrationField.purpose => workflowText(
      'e.g. Shop inventory, Farming',
      'ឧ. បង្កើនដើមទុន, កសិកម្ម',
    ),
    _ => null,
  };

  String? _addressHint(RegistrationAddressPart part) => switch (part) {
    RegistrationAddressPart.group => workflowText('e.g. 3', 'ឧ. ៣'),
    RegistrationAddressPart.village => workflowText('e.g. Phum 1', 'ឧ. ភូមិ១'),
    RegistrationAddressPart.commune => workflowText(
      'e.g. Tuek Thla',
      'ឧ. ទឹកថ្លា',
    ),
    RegistrationAddressPart.district => workflowText(
      'e.g. Sen Sok',
      'ឧ. សែនសុខ',
    ),
    RegistrationAddressPart.province => workflowText(
      'e.g. Phnom Penh',
      'ឧ. រាជធានីភ្នំពេញ',
    ),
  };

  Widget _field(RegistrationField field) {
    final label = workflowText(field.english, field.khmer);
    final isDate = LoanApplicationFormData.isDateField(field);
    final isMoney = _moneyFields.contains(field);
    final decoration = InputDecoration(
      labelText: label,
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
    );
    if (field == RegistrationField.coGender) {
      final gender = switch (details.fields[field]?.toLowerCase()) {
        'female' || 'ស្រី' => 'female',
        'male' || 'ប្រុស' => 'male',
        'other' || 'ផ្សេងទៀត' => 'other',
        _ => '',
      };
      return DropdownButtonFormField<String>(
        key: ValueKey(field),
        initialValue: gender,
        isExpanded: true,
        decoration: decoration,
        items: [
          DropdownMenuItem(
            value: '',
            child: Text(workflowText('Unspecified', 'មិនបញ្ជាក់')),
          ),
          DropdownMenuItem(
            value: 'female',
            child: Text(workflowText('Female', 'ស្រី')),
          ),
          DropdownMenuItem(
            value: 'male',
            child: Text(workflowText('Male', 'ប្រុស')),
          ),
          DropdownMenuItem(
            value: 'other',
            child: Text(workflowText('Other', 'ផ្សេងទៀត')),
          ),
        ],
        onChanged: (value) => details.fields[field] = value ?? '',
      );
    }
    if (widget.useStoredAmounts &&
        (field == RegistrationField.borrowerNet ||
            field == RegistrationField.coNet)) {
      final net = LoanApplicationFormData.remainingIncome(
        details,
        coBorrower: field == RegistrationField.coNet,
      );
      return InputDecorator(
        key: ValueKey(field),
        decoration: decoration.copyWith(
          filled: true,
          fillColor: AppColors.canvas,
          helperText: workflowText(
            'Auto-calculated (income − expenses)',
            'គណនាដោយស្វ័យប្រវត្តិ (ចំណូល − ចំណាយ)',
          ),
          helperMaxLines: 2,
        ),
        child: Text(
          net == null ? '—' : money(net.toDouble(), LoanCurrency.khr),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: net != null && net < 0 ? AppColors.danger : AppColors.ink,
          ),
        ),
      );
    }
    final controller = _controllerForField(field);
    return TextFormField(
      key: ValueKey(field),
      controller: controller,
      readOnly:
          widget.useStoredAmounts && field == RegistrationField.requestedAmount,
      keyboardType: isMoney ? TextInputType.number : null,
      onChanged: (value) {
        details.fields[field] = value.trim();
        if (widget.useStoredAmounts && _moneyFields.contains(field)) {
          setState(() {});
        }
      },
      decoration: decoration,
    );
  }

  Widget _address(
    RegistrationAddress address, {
    ValueChanged<String>? onComposedChanged,
  }) => _RegistrationRow(
    children: [
      for (final part in RegistrationAddressPart.values)
        TextFormField(
          key: ValueKey((address, part)),
          controller: _controllerForAddress(address, part),
          onChanged: (value) {
            details.addresses.putIfAbsent(address, () => {})[part] = value
                .trim();
            if (onComposedChanged != null) {
              onComposedChanged(details.composedAddress(address));
            }
            if (address == RegistrationAddress.current) setState(() {});
          },
          decoration: InputDecoration(
            labelText: workflowText(part.english, part.khmer),
            hintText: _addressHint(part),
            floatingLabelBehavior: FloatingLabelBehavior.always,
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final composedCurrent = details.composedAddress(
      RegistrationAddress.current,
    );

    final hasBorrowerBirthParts = _hasAddress(
      RegistrationAddress.borrowerBirth,
    );
    final hasJobIncome = _hasFields(const [
      RegistrationField.borrowerJob,
      RegistrationField.borrowerIncome,
      RegistrationField.borrowerExpenses,
      RegistrationField.borrowerNet,
    ]);
    final hasCoBorrower =
        _hasFields(const [
          RegistrationField.coName,
          RegistrationField.coGender,
          RegistrationField.coBirthDate,
          RegistrationField.coId,
          RegistrationField.relationship,
          RegistrationField.coJob,
          RegistrationField.coIncome,
          RegistrationField.coExpenses,
          RegistrationField.coNet,
        ]) ||
        _hasAddress(RegistrationAddress.coBorrowerBirth);
    final hasExtraInfo = _hasFields(const [
      RegistrationField.purpose,
      RegistrationField.requestedWords,
      RegistrationField.requestedDuration,
      RegistrationField.code,
    ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Required Borrower Identity Card
        _FormSectionCard(
          icon: Icons.person_outline_rounded,
          title: workflowText('1. Borrower information', '១. ព័ត៌មានអ្នកខ្ចី'),
          subtitle: workflowText(
            'Enter the customer’s basic identity details.',
            'បំពេញព័ត៌មានមូលដ្ឋានរបស់អតិថិជន។',
          ),
          badgeText: workflowText('Required', 'តម្រូវ'),
          badgeColor: AppColors.teal,
          badgeBackground: AppColors.tealBackground,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              _RegistrationRow(children: [widget.name, widget.phone]),
              _RegistrationRow(children: [widget.gender, widget.birthDate]),
              _RegistrationRow(
                children: [
                  widget.birthPlace,
                  _field(RegistrationField.borrowerId),
                ],
              ),
              _InlineOptionalDrawer(
                title: workflowText(
                  'Detailed birth address (optional)',
                  'អាសយដ្ឋានកំណើតលម្អិត (មិនតម្រូវ)',
                ),
                subtitle: workflowText(
                  'Village, commune, district, province for the printed form',
                  'ភូមិ ឃុំ/សង្កាត់ ស្រុក/ខណ្ឌ ខេត្ត សម្រាប់ទម្រង់បោះពុម្ព',
                ),
                initiallyExpanded:
                    !widget.collapseOptional || hasBorrowerBirthParts,
                child: _address(RegistrationAddress.borrowerBirth),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Current Address Card
        _FormSectionCard(
          icon: Icons.home_outlined,
          title: widget.requireCurrentAddress
              ? workflowText('Current address *', 'អាសយដ្ឋានបច្ចុប្បន្ន *')
              : workflowText('Current address', 'អាសយដ្ឋានបច្ចុប្បន្ន'),
          subtitle: workflowText(
            'Fill in at least one field where the customer currently lives.',
            'បំពេញយ៉ាងតិចមួយប្រអប់នៃទីលំនៅបច្ចុប្បន្នរបស់អតិថិជន។',
          ),
          badgeText: widget.requireCurrentAddress
              ? workflowText('Required', 'តម្រូវ')
              : workflowText('Optional', 'មិនតម្រូវ'),
          badgeColor: widget.requireCurrentAddress
              ? AppColors.teal
              : AppColors.muted,
          badgeBackground: widget.requireCurrentAddress
              ? AppColors.tealBackground
              : AppColors.canvas,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              ?widget.currentAddress,
              if (widget.requireCurrentAddress)
                FormField<String>(
                  key: const Key('registration-current-address-group'),
                  initialValue: composedCurrent,
                  validator: (_) =>
                      details
                          .composedAddress(RegistrationAddress.current)
                          .isEmpty
                      ? workflowText(
                          'Enter at least one current address field.',
                          'សូមបំពេញអាសយដ្ឋានបច្ចុប្បន្នយ៉ាងតិចមួយប្រអប់។',
                        )
                      : null,
                  builder: (field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _address(
                        RegistrationAddress.current,
                        onComposedChanged: (composed) {
                          field.didChange(composed);
                          if (field.hasError) field.validate();
                          widget.onCurrentAddressChanged?.call(composed);
                        },
                      ),
                      if (field.hasError)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, left: 4),
                          child: Text(
                            field.errorText!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                )
              else
                _address(
                  RegistrationAddress.current,
                  onComposedChanged: widget.onCurrentAddressChanged,
                ),
              if (composedCurrent.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.tealBackground,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: AppColors.teal,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          composedCurrent,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. Optional Job & Income Card
        _OptionalSectionCard(
          icon: Icons.work_outline_rounded,
          title: workflowText('Occupation and income', 'មុខរបរ និងចំណូល'),
          subtitle: workflowText(
            'Borrower job, monthly income & expenses (KHR)',
            'មុខរបរ ចំណូល និងចំណាយប្រចាំខែរបស់អ្នកខ្ចី (រៀល)',
          ),
          initiallyExpanded: !widget.collapseOptional || hasJobIncome,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              _RegistrationRow(
                children: [
                  _field(RegistrationField.borrowerJob),
                  _field(RegistrationField.borrowerIncome),
                ],
              ),
              _RegistrationRow(
                children: [
                  _field(RegistrationField.borrowerExpenses),
                  _field(RegistrationField.borrowerNet),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Optional Co-borrower Card
        _OptionalSectionCard(
          icon: Icons.people_outline_rounded,
          title: workflowText('2. Co-borrower', '២. អ្នករួមខ្ចី'),
          subtitle: workflowText(
            'Add spouse or family member co-signing this loan',
            'បន្ថែមប្តី/ប្រពន្ធ ឬសមាជិកគ្រួសារដែលរួមខ្ចី',
          ),
          initiallyExpanded: !widget.collapseOptional || hasCoBorrower,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              _RegistrationRow(
                children: [
                  _field(RegistrationField.coName),
                  _field(RegistrationField.relationship),
                ],
              ),
              _RegistrationRow(
                children: [
                  _field(RegistrationField.coGender),
                  _field(RegistrationField.coBirthDate),
                  _field(RegistrationField.coId),
                ],
              ),
              _RegistrationRow(
                children: [
                  _field(RegistrationField.coJob),
                  _field(RegistrationField.coIncome),
                ],
              ),
              _RegistrationRow(
                children: [
                  _field(RegistrationField.coExpenses),
                  _field(RegistrationField.coNet),
                ],
              ),
              _InlineOptionalDrawer(
                title: workflowText(
                  'Co-borrower place of birth (optional)',
                  'ទីកន្លែងកំណើតអ្នករួមខ្ចី (មិនតម្រូវ)',
                ),
                initiallyExpanded:
                    !widget.collapseOptional ||
                    _hasAddress(RegistrationAddress.coBorrowerBirth),
                child: _address(RegistrationAddress.coBorrowerBirth),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. Optional Loan Purpose & Paper Form Info Card
        _OptionalSectionCard(
          icon: Icons.description_outlined,
          title: workflowText(
            'Loan purpose & paper form info',
            'គោលបំណងកម្ចី និងព័ត៌មានឯកសារ',
          ),
          subtitle: workflowText(
            'Loan purpose, form date, code number & amount in words',
            'គោលបំណងប្រើប្រាស់ កាលបរិច្ឆេទ លេខកូដ និងប្រាក់ជាអក្សរ',
          ),
          initiallyExpanded: !widget.collapseOptional || hasExtraInfo,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              _field(RegistrationField.purpose),
              if (widget.showLoanRequestSection)
                _RegistrationRow(
                  children: [
                    widget.requestedAmount ??
                        _field(RegistrationField.requestedAmount),
                    _field(RegistrationField.requestedWords),
                    _field(RegistrationField.requestedDuration),
                  ],
                )
              else
                _RegistrationRow(
                  children: [
                    _field(RegistrationField.requestedWords),
                    _field(RegistrationField.requestedDuration),
                  ],
                ),
              _RegistrationRow(
                children: [
                  _field(RegistrationField.date),
                  _field(RegistrationField.code),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FormSectionCard extends StatelessWidget {
  const _FormSectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.badgeColor,
    required this.badgeBackground,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String badgeText;
  final Color badgeColor;
  final Color badgeBackground;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.tealBackground,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, size: 20, color: AppColors.teal),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBackground,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badgeText,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: badgeColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _OptionalSectionCard extends StatefulWidget {
  const _OptionalSectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.initiallyExpanded,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool initiallyExpanded;
  final Widget child;

  @override
  State<_OptionalSectionCard> createState() => _OptionalSectionCardState();
}

class _OptionalSectionCardState extends State<_OptionalSectionCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.canvas,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          widget.icon,
                          size: 20,
                          color: AppColors.navy,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                widget.title,
                                style: theme.textTheme.titleMedium,
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.canvas,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  workflowText('Optional', 'មិនតម្រូវ'),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: widget.child,
            ),
          ],
        ],
      ),
    );
  }
}

class _InlineOptionalDrawer extends StatefulWidget {
  const _InlineOptionalDrawer({
    required this.title,
    required this.initiallyExpanded,
    required this.child,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool initiallyExpanded;
  final Widget child;

  @override
  State<_InlineOptionalDrawer> createState() => _InlineOptionalDrawerState();
}

class _InlineOptionalDrawerState extends State<_InlineOptionalDrawer> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (widget.subtitle != null)
                            Text(
                              widget.subtitle!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.muted,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: widget.child,
            ),
        ],
      ),
    );
  }
}

class _RegistrationRow extends StatelessWidget {
  const _RegistrationRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = (constraints.maxWidth / (180 * scale)).floor().clamp(
        1,
        children.length,
      );
      final cellWidth = (constraints.maxWidth - (columns - 1) * gap) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children)
            SizedBox(width: cellWidth, child: child),
        ],
      );
    },
  );
}
