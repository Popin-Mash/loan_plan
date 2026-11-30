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
import '../theme/app_theme.dart';
import '../widgets/application_schedule_preview.dart';
import '../widgets/common.dart';
import '../widgets/workflow.dart';
import '../widgets/workflow_schedule.dart';

class ApplicationFormPage extends StatefulWidget {
  const ApplicationFormPage({
    super.key,
    this.existingCustomer,
    this.startWithNewCustomer = false,
    this.guided = false,
    this.draft,
  });

  final CustomerEntity? existingCustomer;
  final bool startWithNewCustomer;
  final bool guided;
  final LoanApplicationEntity? draft;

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
  String photoExtension = 'jpg';
  late int _step;
  bool _pinSelected = false;
  bool _consent = false;
  LoanApplicationEntity? _saved;
  LoanApplicationEntity? _draft;
  CustomerEntity? _savedCustomer;
  String? _workflowError;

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
    _draft = widget.draft;
    _step = _draft == null ? 0 : 2;
    if (_draft case final draft?) {
      final product = _productsById[draft.productId];
      _selectProduct(product);
      principal.text = draft.requestedPrincipal.toStringAsFixed(0);
      term.text = '${draft.term}';
      interestRate.text = PeriodicInterestRate.format(
        draft.periodicRatePercent ?? product?.periodicRatePercent ?? 0,
      );
    }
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
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text('application_take_photo'.tr),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null || !mounted) return;
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        throw StateError('Choose a photo smaller than 5 MB.');
      }
      final rawExtension = file.name.split('.').last.toLowerCase();
      if (mounted) {
        setState(() {
          photo = bytes;
          photoExtension =
              const {'jpg', 'jpeg', 'png', 'webp'}.contains(rawExtension)
              ? rawExtension
              : 'jpg';
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('application_photo_error'.tr)));
    }
  }

  Future<void> _pickMap() async {
    final result = await Get.toNamed(AppRoutes.mapPicker, arguments: pin);
    if (mounted && result is LatLng)
      setState(() {
        pin = result;
        _pinSelected = true;
      });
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
      if (widget.guided)
        setState(() => _workflowError = 'application_choose_product'.tr);
      return;
    }
    final customer =
        _savedCustomer ?? (existing ? selectedCustomer! : _buildNewCustomer());
    final amount = double.tryParse(principal.text);
    final installments = int.tryParse(term.text);
    final rate = PeriodicInterestRate.tryParse(interestRate.text);
    if (_validatePrincipal(principal.text) != null ||
        amount == null ||
        installments == null ||
        installments < 1 ||
        installments > 365 ||
        rate == null) {
      if (widget.guided)
        setState(
          () => _workflowError = workflowText(
            'Check the loan terms before saving.',
            'សូមពិនិត្យលក្ខខណ្ឌឥណទាន។',
          ),
        );
      return;
    }
    setState(() {
      busy = true;
      _workflowError = null;
    });
    try {
      final command = NewApplication(
        customer: customer,
        productId: selectedProduct.id,
        principal: amount,
        currency: currency,
        term: installments,
        periodicRatePercent: rate,
        submitNow: submit,
        createCustomer: !existing && _draft == null,
        photoBytes: photo,
        photoExtension: photoExtension,
      );
      final saved = _draft == null
          ? await home.repository.createApplication(command)
          : await home.repository.reviseApplication(_draft!.id, command);
      await home.load();
      if (!mounted) return;
      if (widget.guided) {
        setState(() {
          _saved = saved;
          if (!submit) _draft = saved;
          _savedCustomer =
              home.customers.firstWhereOrNull(
                (item) => item.id == saved.customerId,
              ) ??
              customer;
        });
        return;
      }
      Get.back<void>();
      Get.snackbar(
        'application_saved'.tr,
        submit ? 'application_submitted'.tr : 'application_draft_saved'.tr,
      );
    } catch (exception) {
      if (!mounted) return;
      if (widget.guided) {
        setState(() => _workflowError = exception.toString());
        return;
      }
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
    if (widget.guided) return _guided();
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

  List<LoanInstallmentEntity> _guidedSchedule() {
    final product = _productsById[_productId];
    final amount = double.tryParse(principal.text);
    final length = int.tryParse(term.text);
    final rate = PeriodicInterestRate.tryParse(interestRate.text);
    if (product == null ||
        amount == null ||
        _validatePrincipal(principal.text) != null ||
        length == null ||
        length < 1 ||
        length > 365 ||
        rate == null)
      return [];
    return ScheduleEngine.generate(
      principal: amount,
      term: length,
      periodicRatePercent: rate,
      frequency: product.frequency,
      currency: currency,
      disbursedAt: DateTime.now(),
    );
  }

  Widget _guided() => Obx(() {
    final customer =
        _savedCustomer ??
        widget.existingCustomer ??
        (existing ? _customersById[_customerId] : null);
    final product = _productsById[_productId];
    if (_saved case final saved?) return _savedPage(saved, customer, product);
    final (caption, title) = switch (_step) {
      0 => ('Borrower details', 'ពាក្យស្នើសុំឥណទាន'),
      1 => ('Location and photo', 'ទីតាំង និងរូបថត'),
      2 => ('Loan terms', 'លក្ខខណ្ឌឥណទាន'),
      _ => ('Review application', 'ពិនិត្យពាក្យស្នើសុំ'),
    };
    return Form(
      key: formKey,
      onChanged: () {
        if (_step == 0 || _step == 2) setState(() {});
      },
      child: WorkflowPage(
        section: 1,
        title: workflowText(caption, title),
        caption: caption,
        children: [
          Wrap(
            spacing: 20,
            runSpacing: 8,
            children: [
              for (final (index, label) in [
                workflowText('Borrower details', 'ព័ត៌មានអ្នកខ្ចី'),
                workflowText('Location and photo', 'ទីតាំង និងរូបថត'),
                workflowText('Loan terms', 'លក្ខខណ្ឌ'),
                workflowText('Review', 'ពិនិត្យ'),
              ].indexed)
                Semantics(
                  selected: index == _step,
                  child: Text(
                    '${index < _step ? '✓' : ['①', '②', '③', '④'][index]} $label${index < 3 ? '   →' : ''}',
                    style: const TextStyle(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          if (_draft?.status == ApplicationStatus.changesRequested) ...[
            WorkflowPanel(
              color: AppColors.warningBackground,
              child: Text(
                _draft?.rejectionReason ??
                    applicationStatusText(_draft!.status),
              ),
            ),
            const SizedBox(height: 12),
          ],
          switch (_step) {
            0 => _borrowerStep(),
            1 => _locationStep(),
            2 => _termsStep(product, customer),
            _ => _reviewStep(customer, product),
          },
          if (_workflowError != null) ...[
            const SizedBox(height: 12),
            Text(
              _workflowError!,
              style: const TextStyle(color: AppColors.danger),
            ),
          ],
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (_step > 0)
                WorkflowButton(
                  workflowText('← Back', '← ថយក្រោយ'),
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          _step = _draft != null && _step == 2 ? 0 : _step - 1;
                          _workflowError = null;
                        }),
                ),
              if (_step < 3)
                WorkflowButton(
                  'save_draft'.tr,
                  onPressed: busy || (!existing && !_pinSelected)
                      ? null
                      : () => _save(false),
                ),
              WorkflowButton(
                busy
                    ? 'application_saving'.tr
                    : switch (_step) {
                        0 => workflowText('Continue →', 'បន្តទៅទីតាំង →'),
                        1 => workflowText(
                          'Continue to loan terms →',
                          'បន្តទៅលក្ខខណ្ឌ →',
                        ),
                        2 => workflowText(
                          'Review application →',
                          'ពិនិត្យពាក្យ →',
                        ),
                        _ => '${'submit'.tr} →',
                      },
                primary: true,
                onPressed: busy || (_step == 3 && !_consent)
                    ? null
                    : () {
                        if (!_validateForm()) return;
                        if (_step == 3) {
                          _save(true);
                          return;
                        }
                        if (_step == 1 &&
                            !existing &&
                            (!_pinSelected || photo == null)) {
                          setState(
                            () => _workflowError = workflowText(
                              'Select a location and add a face photo.',
                              'សូមកំណត់ទីតាំង និងបន្ថែមរូបថត។',
                            ),
                          );
                          return;
                        }
                        setState(() {
                          _step = _step == 0 && existing ? 2 : _step + 1;
                          _workflowError = null;
                        });
                      },
              ),
            ],
          ),
        ],
      ),
    );
  });

  Widget _borrowerStep() {
    final fixed = _savedCustomer ?? widget.existingCustomer;
    if (fixed != null || existing) return _customerSection();
    return WorkflowPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            workflowText('Borrower details', 'ព័ត៌មានអ្នកខ្ចី'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 10),
          Text(
            workflowText('* Required', '* តម្រូវឱ្យបំពេញ'),
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          WorkflowColumns(
            breakpoint: 490,
            children: [
              _guidedField(name, 'application_full_name'.tr),
              DropdownButtonFormField<String>(
                initialValue: gender,
                isExpanded: true,
                decoration: _guidedDecoration('application_gender'.tr),
                items: [
                  for (final value in ['Female', 'Male', 'Other'])
                    DropdownMenuItem(
                      value: value,
                      child: Text('gender_${value.toLowerCase()}'.tr),
                    ),
                ],
                onChanged: (value) => setState(() => gender = value!),
              ),
            ],
          ),
          const SizedBox(height: 12),
          WorkflowColumns(
            breakpoint: 490,
            children: [
              InkWell(
                onTap: _pickBirthDate,
                child: InputDecorator(
                  decoration: _guidedDecoration('application_birth_date'.tr),
                  child: Text('${workflowDate(birthDate)} ▾'),
                ),
              ),
              InputDecorator(
                decoration: _guidedDecoration(workflowText('Age', 'អាយុ')),
                child: Text(
                  '${_buildNewCustomer().ageOn(DateTime.now())} ${workflowText('years', 'ឆ្នាំ')} • ${workflowDate(DateTime.now())}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          WorkflowColumns(
            breakpoint: 490,
            children: [
              _guidedField(place, 'application_birth_place'.tr),
              _guidedField(
                phone,
                'application_phone'.tr,
                keyboard: TextInputType.phone,
                validator: (value) =>
                    (value ?? '').replaceAll(RegExp(r'\D'), '').length < 8
                    ? workflowText(
                        'Enter a valid phone number',
                        'សូមបញ្ចូលលេខទូរស័ព្ទត្រឹមត្រូវ',
                      )
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _guidedField(address, 'application_address'.tr),
          if (!widget.startWithNewCustomer) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => existing = true),
                child: Text('existing_customer'.tr),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _locationStep() => WorkflowColumns(
    weights: const [64, 36],
    children: [
      WorkflowPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              workflowText('Current location *', 'ទីតាំងបច្ចុប្បន្ន *'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: _guidedDecoration('application_address'.tr),
              child: Text(address.text),
            ),
            const SizedBox(height: 12),
            Material(
              color: AppColors.tealBackground,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: _pickMap,
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: 280,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.location_on,
                          color: AppColors.teal,
                          size: 36,
                        ),
                        Text(
                          'application_set_pin'.tr,
                          style: const TextStyle(
                            color: AppColors.teal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _pinSelected
                  ? '✓ ${pin.latitude.toStringAsFixed(4)}, ${pin.longitude.toStringAsFixed(4)}'
                  : 'application_location'.tr,
            ),
          ],
        ),
      ),
      WorkflowPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              workflowText('Face photo *', 'រូបថតមុខ *'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            if (photo case final image?)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  image,
                  width: 220,
                  height: 220,
                  fit: BoxFit.cover,
                ),
              )
            else
              Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.person_outline,
                  size: 56,
                  color: AppColors.muted,
                ),
              ),
            const SizedBox(height: 12),
            WorkflowButton(
              (photo == null
                      ? 'application_take_photo'
                      : 'application_retake_photo')
                  .tr,
              onPressed: _pickPhoto,
            ),
            const SizedBox(height: 8),
            const Text(
              'Assigned officer access only.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _termsStep(LoanProductEntity? product, CustomerEntity? customer) {
    final rows = _guidedSchedule();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WorkflowPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'application_loan_terms'.tr,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              WorkflowColumns(
                breakpoint: 630,
                children: [
                  _guidedField(
                    principal,
                    'application_principal'.tr,
                    keyboard: TextInputType.number,
                    validator: _validatePrincipal,
                  ),
                  const InputDecorator(
                    decoration: InputDecoration(labelText: 'Currency'),
                    child: Text('KHR · Cambodian riel (៛)'),
                  ),
                  _guidedField(
                    term,
                    'application_term'.tr,
                    keyboard: TextInputType.number,
                    validator: (value) =>
                        ((int.tryParse(value ?? '') ?? 0) < 1 ||
                            (int.tryParse(value ?? '') ?? 0) > 365)
                        ? 'application_term_invalid'.tr
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              WorkflowColumns(
                breakpoint: 630,
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey(_productsById.keys.join(',')),
                    initialValue: product?.id,
                    isExpanded: true,
                    decoration: _guidedDecoration('application_product'.tr),
                    items: [
                      for (final entry in _productsById.values)
                        DropdownMenuItem(
                          value: entry.id,
                          child: Text(entry.frequency.name.tr),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _selectProduct(_productsById[value])),
                    validator: (value) =>
                        value == null ? 'application_choose_product'.tr : null,
                  ),
                  InputDecorator(
                    decoration: _guidedDecoration(
                      workflowText('First due date', 'ថ្ងៃសងដំបូង'),
                    ),
                    child: Text(
                      rows.isEmpty ? '—' : workflowDate(rows.first.dueDate),
                    ),
                  ),
                  InputDecorator(
                    decoration: _guidedDecoration(
                      workflowText('Interest method', 'វិធីគណនាការប្រាក់'),
                    ),
                    child: Text(workflowText('Flat rate', 'អត្រាថេរ')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              WorkflowColumns(
                breakpoint: 630,
                children: [
                  TextFormField(
                    key: const Key('application-interest'),
                    controller: interestRate,
                    decoration: _guidedDecoration('interest_rate_label'.tr),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) =>
                        PeriodicInterestRate.tryParse(value ?? '') == null
                        ? 'interest_rate_invalid'.tr
                        : null,
                  ),
                  InputDecorator(
                    decoration: _guidedDecoration(
                      workflowText('Rate period', 'រយៈពេលអត្រា'),
                    ),
                    child: Text(product?.frequency.name.tr ?? '—'),
                  ),
                  InputDecorator(
                    decoration: _guidedDecoration(
                      workflowText('Fees', 'កម្រៃសរុប'),
                    ),
                    child: const Text('KHR 0'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 24),
          WorkflowPanel(
            color: AppColors.tealBackground,
            child: _termTotals(rows),
          ),
          const SizedBox(height: 24),
          WorkflowSchedule(
            items: rows,
            currency: currency,
            title: '${'schedule_preview'.tr} • All values KHR',
            action: TextButton(
              onPressed: () => _previewPdf(rows, product!, customer),
              child: const Text('A4 / PDF preview'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _termTotals(List<LoanInstallmentEntity> rows) => WorkflowColumns(
    breakpoint: 660,
    children: [
      for (final (label, amount) in [
        (workflowText('Per installment', 'ក្នុងមួយគ្រា'), rows.first.totalDue),
        (
          'preview_interest_total'.tr,
          rows.fold<double>(0, (sum, row) => sum + row.interestDue),
        ),
        (workflowText('Fees', 'កម្រៃសរុប'), 0.0),
        (
          'preview_payment_total'.tr,
          rows.fold<double>(0, (sum, row) => sum + row.totalDue),
        ),
      ])
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Text(
              explicitMoney(amount, currency),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ],
        ),
    ],
  );

  Widget _reviewStep(CustomerEntity? customer, LoanProductEntity? product) {
    final borrower = customer ?? _buildNewCustomer();
    final rows = _guidedSchedule();
    return WorkflowPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            borrower.fullName,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          Text(
            '✓ Borrower details entered${_pinSelected ? '    ✓ Location selected' : ''}${photo != null ? '    ✓ Photo attached' : ''}',
            style: const TextStyle(color: AppColors.success),
          ),
          const SizedBox(height: 12),
          WorkflowColumns(
            children: [
              WorkflowPanel(
                color: AppColors.canvas,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'application_customer'.tr,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${borrower.fullName}\n${'gender_${borrower.gender.toLowerCase()}'.tr} • ${borrower.ageOn(DateTime.now())} years\n${workflowDate(borrower.dateOfBirth)}\n'
                      '${portfolioPhone(borrower, home.auth.currentUser.value)}',
                    ),
                  ],
                ),
              ),
              WorkflowPanel(
                color: AppColors.tealBackground,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'application_loan_terms'.tr,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${explicitMoney(double.tryParse(principal.text) ?? 0, currency)} • ${product?.frequency.name.tr ?? ''} • ${term.text} installments',
                    ),
                    Text(
                      'Flat interest: ${interestRate.text}% per installment',
                    ),
                    if (rows.isNotEmpty)
                      Text(
                        'First due ${workflowDate(rows.first.dueDate)}\n${'preview_payment_total'.tr} ${explicitMoney(rows.fold<double>(0, (sum, row) => sum + row.totalDue), currency)}',
                      ),
                  ],
                ),
              ),
            ],
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _consent,
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (value) => setState(() => _consent = value == true),
            title: Text(
              workflowText(
                'I verified the details and obtained the borrower’s consent.',
                'ខ្ញុំបានផ្ទៀងផ្ទាត់ព័ត៌មាន និងទទួលការយល់ព្រមពីអតិថិជន។',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _savedPage(
    LoanApplicationEntity saved,
    CustomerEntity? customer,
    LoanProductEntity? product,
  ) {
    final submitted = saved.status == ApplicationStatus.submitted;
    final caption = submitted ? 'Application submitted' : 'Draft saved';
    return WorkflowPage(
      section: 1,
      title: workflowText(
        caption,
        submitted ? 'បានដាក់ស្នើពាក្យ' : 'បានរក្សាទុកព្រាង',
      ),
      caption: caption,
      children: [
        WorkflowPanel(
          padding: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                workflowText(
                  '✓ $caption',
                  submitted ? '✓ បានដាក់ស្នើដោយជោគជ័យ' : '✓ ព្រាងបានរក្សាទុក',
                ),
                style: Theme.of(
                  context,
                ).textTheme.headlineLarge?.copyWith(color: AppColors.success),
              ),
              const SizedBox(height: 16),
              Text(
                '${saved.reference}  •  ${customer?.fullName ?? ''}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(
                submitted
                    ? '${explicitMoney(saved.requestedPrincipal, saved.currency)} • ${saved.term} installments • ${product?.frequency.name.tr ?? ''}\nNext: manager reviews the application before disbursement.'
                    : 'Saved at ${DateFormat('HH:mm').format(DateTime.now())}.\nResume this application from the loan list.',
              ),
              const SizedBox(height: 12),
              WorkflowButton(
                submitted
                    ? workflowText('Open application list →', 'បើកបញ្ជីពាក្យ →')
                    : workflowText('Continue draft →', 'បន្តពាក្យព្រាង →'),
                primary: true,
                onPressed: submitted
                    ? () {
                        home.selectedTab.value = 1;
                        Get.back<void>();
                      }
                    : () => setState(() {
                        _saved = null;
                        existing = true;
                        _customerId = saved.customerId;
                        _step = 2;
                      }),
              ),
              const SizedBox(height: 12),
              WorkflowButton(
                submitted || customer == null
                    ? workflowText('Back to dashboard', 'ត្រឡប់ទំព័រដើម')
                    : workflowText(
                        'View customer profile',
                        'មើលប្រវត្តិអតិថិជន',
                      ),
                onPressed: submitted || customer == null
                    ? () {
                        home.selectedTab.value = 0;
                        Get.back<void>();
                      }
                    : () => Get.offNamed<void>(
                        AppRoutes.customerLoanHistory,
                        arguments: customer,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _previewPdf(
    List<LoanInstallmentEntity> rows,
    LoanProductEntity product,
    CustomerEntity? customer,
  ) {
    final borrower = customer ?? _buildNewCustomer();
    final preview = LoanEntity(
      id: '',
      reference: _draft?.reference ?? 'DRAFT',
      applicationId: _draft?.id ?? '',
      customerId: borrower.id,
      productName: product.name,
      frequency: product.frequency,
      currency: currency,
      principal: double.parse(principal.text),
      term: rows.length,
      periodicRatePercent: PeriodicInterestRate.tryParse(interestRate.text)!,
      disbursedAt: DateTime.now(),
      disbursedBy: '',
      installments: rows,
    );
    openWorkflowPdf(preview, borrower);
  }

  InputDecoration _guidedDecoration(String label) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    errorMaxLines: 3,
  );

  Widget _guidedField(
    TextEditingController controller,
    String label, {
    TextInputType? keyboard,
    FormFieldValidator<String>? validator,
  }) => TextFormField(
    controller: controller,
    enabled: !busy,
    keyboardType: keyboard,
    decoration: _guidedDecoration('$label *'),
    validator:
        validator ??
        (value) =>
            (value ?? '').trim().isEmpty ? 'application_required'.tr : null,
  );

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
