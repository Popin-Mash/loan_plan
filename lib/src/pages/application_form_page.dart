import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../controllers/home_controller.dart';
import '../data/loan_repository.dart';
import '../models/entities.dart';
import '../routes/app_routes.dart';
import '../services/auth_service.dart';
import '../services/schedule_engine.dart';
import '../widgets/application_schedule_preview.dart';

class ApplicationFormPage extends StatefulWidget {
  const ApplicationFormPage({
    super.key,
    this.existingCustomer,
    this.startWithNewCustomer = false,
  });

  final CustomerEntity? existingCustomer;
  final bool startWithNewCustomer;

  @override
  State<ApplicationFormPage> createState() => _ApplicationFormPageState();
}

class _ApplicationFormPageState extends State<ApplicationFormPage> {
  final formKey = GlobalKey<FormState>();
  final home = Get.find<HomeController>();
  final name = TextEditingController();
  final phone = TextEditingController();
  final place = TextEditingController();
  final address = TextEditingController();
  final principal = TextEditingController(text: '1000000');
  final term = TextEditingController();
  final interestRate = TextEditingController();
  bool existing = true, busy = false;
  String? _customerId;
  String? _productId;
  LoanCurrency currency = LoanCurrency.khr;
  String gender = 'Female';
  DateTime birthDate = DateTime(1995, 1, 1);
  LatLng pin = const LatLng(11.5564, 104.9282);
  Uint8List? photo;

  Map<String, CustomerEntity> get _customersById => {
    for (final customer in home.customers) customer.id: customer,
  };

  Map<String, LoanProductEntity> get _productsById => {
    for (final product in home.products) product.id: product,
  };

  @override
  void initState() {
    super.initState();
    _customerId = widget.existingCustomer?.id ?? home.customers.firstOrNull?.id;
    existing = _customerId != null && !widget.startWithNewCustomer;
    term.text = '12';
    _selectProduct(_productsById.values.firstOrNull);
  }

  @override
  void dispose() {
    for (final field in [
      name,
      phone,
      place,
      address,
      principal,
      term,
      interestRate,
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  void _selectProduct(LoanProductEntity? value) {
    _productId = value?.id;
    if (value == null) return;
    term.text = value.defaultTerm.toString();
    interestRate.text = PeriodicInterestRate.format(value.periodicRatePercent);
  }

  Future<void> _pickPhoto() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 75,
        maxWidth: 1200,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (mounted) setState(() => photo = bytes);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('application_photo_error'.tr)));
    }
  }

  Future<void> _pickMap() async {
    final result = await Get.toNamed(AppRoutes.mapPicker, arguments: pin);
    if (mounted && result is LatLng) setState(() => pin = result);
  }

  Future<void> _pickBirthDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: birthDate,
      firstDate: DateTime(1940),
      lastDate: DateTime.now(),
      helpText: 'application_birth_date'.tr,
    );
    if (mounted && date != null) setState(() => birthDate = date);
  }

  CustomerEntity _buildNewCustomer() => CustomerEntity(
    id: const Uuid().v4(),
    fullName: name.text.trim(),
    gender: gender,
    dateOfBirth: birthDate,
    placeOfBirth: place.text.trim(),
    address: address.text.trim(),
    phone: phone.text.trim(),
    latitude: pin.latitude,
    longitude: pin.longitude,
    officerId: AuthService.instance.currentUser.value?.id ?? '',
  );

  bool _validateForm() {
    FocusScope.of(context).unfocus();
    final invalid = formKey.currentState!.validateGranularly();
    if (invalid.isEmpty) return true;
    final first = invalid.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !first.mounted) return;
      Scrollable.ensureVisible(
        first.context,
        alignment: .12,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
    return false;
  }

  Future<void> _save(bool submit) async {
    if (busy || !_validateForm()) return;
    final selectedProduct = _productsById[_productId];
    final selectedCustomer =
        widget.existingCustomer ?? _customersById[_customerId];
    if (selectedProduct == null || (existing && selectedCustomer == null)) {
      return;
    }
    setState(() => busy = true);
    try {
      await home.repository.createApplication(
        NewApplication(
          customer: existing ? selectedCustomer! : _buildNewCustomer(),
          productId: selectedProduct.id,
          principal: double.parse(principal.text),
          currency: currency,
          term: int.parse(term.text),
          periodicRatePercent: PeriodicInterestRate.tryParse(
            interestRate.text,
          )!,
          submitNow: submit,
          createCustomer: !existing,
          photoBytes: photo,
        ),
      );
      await home.load();
      if (!mounted) return;
      Get.back<void>();
      Get.snackbar(
        'application_saved'.tr,
        submit ? 'application_submitted'.tr : 'application_draft_saved'.tr,
      );
    } catch (exception) {
      if (!mounted) return;
      Get.snackbar(
        'application_save_error'.tr,
        exception.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _preview() {
    final selectedProduct = _productsById[_productId];
    if (busy || !_validateForm() || selectedProduct == null) return;
    final rate = PeriodicInterestRate.tryParse(interestRate.text)!;
    final items = ScheduleEngine.generate(
      principal: double.parse(principal.text),
      term: int.parse(term.text),
      periodicRatePercent: rate,
      frequency: selectedProduct.frequency,
      currency: currency,
      disbursedAt: DateTime.now(),
    );
    showApplicationSchedulePreview(
      context,
      items: items,
      frequency: selectedProduct.frequency,
      rate: rate,
      currency: currency,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.outline),
    );
    return Scaffold(
      backgroundColor: colors.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(
          'new_application'.tr,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Theme(
          data: theme.copyWith(
            inputDecorationTheme: theme.inputDecorationTheme.copyWith(
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: BorderSide(color: colors.primary, width: 2),
              ),
              filled: true,
              fillColor: colors.surfaceContainerLowest,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
            ),
          ),
          child: Form(
            key: formKey,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                final twoPanels =
                    constraints.maxWidth >= 900 * scale.clamp(1, 1.2);
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    _inset(constraints.maxWidth),
                    wide ? 28 : 16,
                    _inset(constraints.maxWidth),
                    24,
                  ),
                  child: Flex(
                    direction: twoPanels ? Axis.horizontal : Axis.vertical,
                    crossAxisAlignment: twoPanels
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.stretch,
                    children: [
                      if (twoPanels)
                        Expanded(flex: 5, child: _customerSection())
                      else
                        _customerSection(),
                      const SizedBox(width: 20, height: 16),
                      if (twoPanels)
                        Expanded(flex: 6, child: _loanSection())
                      else
                        _loanSection(),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: _actions(),
    );
  }

  Widget _customerSection() {
    if (widget.existingCustomer case final repeat?) {
      return _ApplicationSection(
        title: 'application_customer'.tr,
        icon: Icons.person_outline_rounded,
        children: [
          Text(repeat.fullName, style: Theme.of(context).textTheme.titleMedium),
          Text(repeat.phone),
        ],
      );
    }
    return _ApplicationSection(
      title: 'application_customer'.tr,
      icon: Icons.person_outline_rounded,
      children: [
        _FieldPair(
          children: [
            _modeButton(
              true,
              'existing_customer'.tr,
              Icons.person_search_outlined,
            ),
            _modeButton(
              false,
              'register_customer'.tr,
              Icons.person_add_outlined,
            ),
          ],
        ),
        if (existing)
          _LabeledField(
            label: 'choose_customer'.tr,
            child: Obx(() {
              final customers = _customersById;
              return _dropdown<String>(
                key: ValueKey(customers.keys.join(',')),
                value: customers.containsKey(_customerId) ? _customerId : null,
                items: [
                  for (final entry in customers.values)
                    DropdownMenuItem(
                      value: entry.id,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(entry.fullName),
                            Text(
                              entry.phone,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
                onChanged: (value) => setState(() => _customerId = value),
                validator: (value) =>
                    value == null ? 'choose_customer'.tr : null,
              );
            }),
          )
        else ...[
          _FieldPair(
            children: [
              _textField(name, 'application_full_name'.tr),
              _textField(
                phone,
                'application_phone'.tr,
                keyboard: TextInputType.phone,
              ),
            ],
          ),
          _FieldPair(
            children: [
              _LabeledField(
                label: 'application_gender'.tr,
                child: _dropdown<String>(
                  value: gender,
                  items: [
                    for (final value in ['Female', 'Male', 'Other'])
                      DropdownMenuItem(
                        value: value,
                        child: Text('gender_${value.toLowerCase()}'.tr),
                      ),
                  ],
                  onChanged: (value) => setState(() => gender = value!),
                ),
              ),
              _LabeledField(
                label: 'application_birth_date'.tr,
                child: OutlinedButton.icon(
                  style: _buttonStyle,
                  onPressed: busy ? null : _pickBirthDate,
                  icon: const Icon(Icons.calendar_today_outlined, size: 19),
                  label: Text(DateFormat('dd/MM/yyyy').format(birthDate)),
                ),
              ),
            ],
          ),
          _textField(place, 'application_birth_place'.tr),
          _textField(address, 'application_address'.tr),
          _FieldPair(
            children: [
              OutlinedButton.icon(
                style: _buttonStyle,
                onPressed: busy ? null : _pickPhoto,
                icon: photo == null
                    ? const Icon(Icons.camera_alt_outlined, size: 20)
                    : ExcludeSemantics(
                        child: CircleAvatar(
                          radius: 12,
                          backgroundImage: MemoryImage(photo!),
                        ),
                      ),
                label: Text(
                  (photo == null
                          ? 'application_take_photo'
                          : 'application_retake_photo')
                      .tr,
                ),
              ),
              OutlinedButton.icon(
                style: _buttonStyle,
                onPressed: busy ? null : _pickMap,
                icon: const Icon(Icons.location_on_outlined, size: 20),
                label: Text('application_set_pin'.tr),
              ),
            ],
          ),
          Text(
            '${'application_location'.tr} · ${pin.latitude.toStringAsFixed(4)}, ${pin.longitude.toStringAsFixed(4)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _modeButton(bool value, String label, IconData icon) {
    final colors = Theme.of(context).colorScheme;
    final selected = existing == value;
    return Semantics(
      selected: selected,
      child: OutlinedButton.icon(
        style: _buttonStyle.copyWith(
          backgroundColor: WidgetStatePropertyAll(
            selected ? colors.secondaryContainer : null,
          ),
          foregroundColor: WidgetStatePropertyAll(
            selected ? colors.onSecondaryContainer : null,
          ),
        ),
        onPressed: busy ? null : () => setState(() => existing = value),
        icon: Icon(selected ? Icons.check_rounded : icon, size: 20),
        label: Text(label, textAlign: TextAlign.center),
      ),
    );
  }

  Widget _loanSection() {
    final colors = Theme.of(context).colorScheme;
    return _ApplicationSection(
      title: 'application_loan_terms'.tr,
      icon: Icons.account_balance_wallet_outlined,
      children: [
        _LabeledField(
          label: 'application_product'.tr,
          child: Obx(() {
            final products = _productsById;
            return _dropdown<String>(
              // Dismiss any open menu whose options have changed.
              key: ValueKey(products.keys.join(',')),
              value: products.containsKey(_productId) ? _productId : null,
              items: [
                for (final entry in products.values)
                  DropdownMenuItem(
                    value: entry.id,
                    child: Text('${entry.name} · ${entry.frequency.name.tr}'),
                  ),
              ],
              onChanged: (value) =>
                  setState(() => _selectProduct(_productsById[value])),
              validator: (value) =>
                  value == null ? 'application_choose_product'.tr : null,
            );
          }),
        ),
        _FieldPair(
          children: [
            _textField(
              principal,
              'application_principal'.tr,
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              validator: _validatePrincipal,
            ),
            _LabeledField(
              label: 'currency'.tr,
              child: const InputDecorator(
                key: Key('application-currency'),
                decoration: InputDecoration(),
                child: Text('KHR · Cambodian riel (៛)'),
              ),
            ),
          ],
        ),
        _textField(
          term,
          'application_term'.tr,
          keyboard: TextInputType.number,
          validator: (value) => (int.tryParse(value ?? '') ?? 0) > 0
              ? null
              : 'application_term_invalid'.tr,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: .38),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: _LabeledField(
              label: 'interest_rate_label'.tr,
              child: TextFormField(
                key: const Key('application-interest'),
                controller: interestRate,
                enabled: !busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  helperText: 'interest_rate_helper'.tr,
                  helperMaxLines: 8,
                  errorMaxLines: 6,
                ),
                validator: (value) =>
                    PeriodicInterestRate.tryParse(value ?? '') == null
                    ? 'interest_rate_invalid'.tr
                    : null,
              ),
            ),
          ),
        ),
        OutlinedButton.icon(
          style: _buttonStyle,
          onPressed: busy ? null : _preview,
          icon: const Icon(Icons.preview_outlined, size: 20),
          label: Text('application_preview'.tr, textAlign: TextAlign.center),
        ),
      ],
    );
  }

  String? _validatePrincipal(String? value) {
    final amount = double.tryParse(value ?? '');
    if (amount == null ||
        !amount.isFinite ||
        amount <= 0 ||
        amount >= 1e16 ||
        amount != double.parse(amount.toStringAsFixed(currency.decimals))) {
      return 'application_amount_invalid'.tr;
    }
    return null;
  }

  Widget _textField(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    FormFieldValidator<String>? validator,
  }) => _LabeledField(
    label: label,
    child: TextFormField(
      controller: controller,
      enabled: !busy,
      keyboardType: keyboard,
      decoration: const InputDecoration(errorMaxLines: 4),
      validator:
          validator ??
          (value) =>
              (value ?? '').trim().isEmpty ? 'application_required'.tr : null,
    ),
  );

  Widget _dropdown<T>({
    Key? key,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
    FormFieldValidator<T>? validator,
    bool compact = false,
  }) => DropdownButtonFormField<T>(
    key: key,
    initialValue: value,
    isExpanded: true,
    isDense: compact,
    itemHeight: null,
    decoration: InputDecoration(
      errorMaxLines: 4,
      contentPadding: compact
          ? const EdgeInsets.symmetric(horizontal: 14, vertical: 12)
          : null,
    ),
    items: items,
    onChanged: busy ? null : onChanged,
    validator: validator,
  );

  ButtonStyle get _buttonStyle => OutlinedButton.styleFrom(
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  );

  Widget _actions() {
    final colors = Theme.of(context).colorScheme;
    final draft = OutlinedButton(
      style: _buttonStyle,
      onPressed: busy ? null : () => _save(false),
      child: Text('save_draft'.tr, textAlign: TextAlign.center),
    );
    final submit = FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      onPressed: busy ? null : () => _save(true),
      icon: busy
          ? const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.send_outlined, size: 19),
      label: Text(
        (busy ? 'application_saving' : 'submit').tr,
        textAlign: TextAlign.center,
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) => Padding(
            padding: EdgeInsets.symmetric(
              horizontal: _inset(constraints.maxWidth),
              vertical: 10,
            ),
            child: constraints.maxWidth >= 660
                ? Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 12,
                    runSpacing: 8,
                    children: [draft, submit],
                  )
                : _FieldPair(minWidth: 96, children: [draft, submit]),
          ),
        ),
      ),
    );
  }

  double _inset(double width) =>
      (width - 1160).clamp(0, double.infinity) / 2 + (width >= 900 ? 24 : 16);
}

class _ApplicationSection extends StatelessWidget {
  const _ApplicationSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card.outlined(
      margin: EdgeInsets.zero,
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: colors.onPrimaryContainer),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    header: true,
                    headingLevel: 2,
                    container: true,
                    child: Text(title, style: theme.textTheme.titleLarge),
                  ),
                ),
              ],
            ),
            for (final child in children) ...[
              const SizedBox(height: 14),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ExcludeSemantics(
        child: Text(label, style: Theme.of(context).textTheme.titleSmall),
      ),
      const SizedBox(height: 6),
      MergeSemantics(
        child: Semantics(label: label, child: child),
      ),
    ],
  );
}

class _FieldPair extends StatelessWidget {
  const _FieldPair({this.minWidth = 132, required this.children});

  final double minWidth;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      const gap = 12.0;
      if (constraints.maxWidth < minWidth * scale * 2 + gap) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            children.first,
            const SizedBox(height: gap),
            children.last,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: children.first),
          const SizedBox(width: gap),
          Expanded(child: children.last),
        ],
      );
    },
  );
}
