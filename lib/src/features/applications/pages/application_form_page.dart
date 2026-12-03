import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../controllers/home_controller.dart';
import '../../../data/loan_repository.dart';
import '../../../models/entities.dart';
import '../../../routes/app_routes.dart';
import '../../../services/auth_service.dart';
import '../../../services/error_messages.dart';
import '../../../services/pdf_permissions.dart';
import '../../../services/schedule_engine.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/application_schedule_preview.dart';
import '../../../widgets/common.dart';
import '../../../widgets/document_preview.dart';
import '../../../widgets/registration_borrower_table.dart';
import '../../../widgets/workflow.dart';
import '../models/loan_application_form_data.dart';
import '../models/registration_pdf_details.dart';
import 'registration_pdf_details_page.dart';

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
  final home = HomeController.ensure();
  final name = TextEditingController();
  final phone = TextEditingController();
  final place = TextEditingController();
  final address = TextEditingController();
  final principal = TextEditingController(text: '1000000');
  final term = TextEditingController();
  final interestRate = TextEditingController();
  final administrationFee = TextEditingController();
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
  RegistrationPdfDetails? _registrationPdfDetails;
  bool _loadingFormDetails = false;
  bool _formDetailsLoadFailed = false;

  bool get _canSaveForm =>
      !busy && !_loadingFormDetails && !_formDetailsLoadFailed;

  bool get _isNewBorrower => !existing && _draft == null;

  bool get _canGeneratePdf => canGenerateApplicationPdf(
    user: AuthService.instance.currentUser.value,
    status: _draft?.status,
  );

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
      _loadFormDetails(draft.id);
    }
  }

  Future<void> _loadFormDetails(String id) async {
    setState(() {
      _loadingFormDetails = true;
      _formDetailsLoadFailed = false;
    });
    try {
      final details = await home.repository.applicationFormDetails(id);
      if (!mounted) return;
      administrationFee.text =
          details?.fields[RegistrationField.adminFee] ?? '';
      setState(() => _registrationPdfDetails = details);
    } catch (_) {
      if (mounted) setState(() => _formDetailsLoadFailed = true);
    } finally {
      if (mounted) setState(() => _loadingFormDetails = false);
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
      administrationFee,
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
                title: Text(
                  workflowText('Choose from gallery', 'ជ្រើសរើសពីវិចិត្រសាល'),
                ),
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
        throw StateError(
          workflowText(
            'Choose a photo smaller than 5 MB.',
            'សូមជ្រើសរើសរូបភាពទំហំតូចជាង 5 MB។',
          ),
        );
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
    } on StateError catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('application_photo_error'.tr)));
    }
  }

  Future<void> _pickMap() async {
    final result = await Get.toNamed(AppRoutes.mapPicker, arguments: pin);
    if (mounted && result is LatLng) {
      setState(() {
        pin = result;
        _pinSelected = true;
      });
    }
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

  String _resolvedCurrentAddress() {
    if (widget.guided && _isNewBorrower) {
      final composed =
          _registrationPdfDetails?.composedAddress(
            RegistrationAddress.current,
          ) ??
          '';
      if (composed.isNotEmpty) return composed;
    }
    return address.text.trim();
  }

  CustomerEntity _buildNewCustomer() => CustomerEntity(
    id: const Uuid().v4(),
    fullName: name.text.trim(),
    gender: gender,
    dateOfBirth: birthDate,
    placeOfBirth: place.text.trim(),
    address: _resolvedCurrentAddress(),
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
    if (!_canSaveForm || !_validateForm()) return;
    final selectedProduct = _productsById[_productId];
    final selectedCustomer =
        widget.existingCustomer ?? _customersById[_customerId];
    if (selectedProduct == null || (existing && selectedCustomer == null)) {
      if (widget.guided) {
        setState(() => _workflowError = 'application_choose_product'.tr);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('application_choose_product'.tr)),
        );
      }
      return;
    }
    final customer =
        _savedCustomer ?? (existing ? selectedCustomer! : _buildNewCustomer());
    final amount = double.tryParse(principal.text);
    final installments = int.tryParse(term.text);
    final rate = PeriodicInterestRate.tryParse(interestRate.text);
    final termError = _validateTerm(term.text, selectedProduct);
    if (_validatePrincipal(principal.text) != null ||
        amount == null ||
        installments == null ||
        termError != null ||
        rate == null) {
      final message =
          termError ??
          workflowText(
            'Check the loan terms before saving.',
            'សូមពិនិត្យលក្ខខណ្ឌឥណទាន។',
          );
      if (widget.guided) {
        setState(() => _workflowError = message);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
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
        formDetails: _applicationFormDetails(),
      );
      final saved = _draft == null
          ? await home.repository.createApplication(command)
          : await home.repository.reviseApplication(_draft!.id, command);
      await home.load();
      if (!mounted) return;
      if (widget.guided || _isNewBorrower) {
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
      final message = friendlyErrorMessage(
        exception,
        fallbackEn: 'Could not save the application. Please try again.',
        fallbackKm: 'មិនអាចរក្សាទុកពាក្យស្នើសុំបានទេ។ សូមព្យាយាមម្ដងទៀត។',
      );
      if (widget.guided) {
        setState(() => _workflowError = message);
        return;
      }
      Get.snackbar(
        'application_save_error'.tr,
        message,
        snackPosition: SnackPosition.BOTTOM,
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  RegistrationPdfDetails? _applicationFormDetails() {
    final details = _registrationPdfDetails;
    final fee = administrationFee.text.trim();
    if (details == null && fee.isEmpty) return null;
    return RegistrationPdfDetails(
      fields: {
        ...?details?.fields,
        if (fee.isNotEmpty ||
            details?.fields.containsKey(RegistrationField.adminFee) == true)
          RegistrationField.adminFee: fee,
      },
      addresses: details?.addresses ?? const {},
      sketch: details?.sketch,
    );
  }

  Future<void> _openApplicationDetails(CustomerEntity customer) async {
    FocusScope.of(context).unfocus();
    setState(() => _workflowError = null);
    final previous = _applicationFormDetails();
    final amount = double.tryParse(principal.text);
    final installments = int.tryParse(term.text);
    final details = await Navigator.of(context).push<RegistrationPdfDetails>(
      MaterialPageRoute(
        builder: (_) => RegistrationPdfDetailsPage(
          customer: customer,
          initial: RegistrationPdfDetails(
            fields: {
              RegistrationField.date: DateFormat(
                'dd/MM/yyyy',
              ).format(DateTime.now()),
              if (_draft case final draft?)
                RegistrationField.code: draft.reference,
              if (installments != null &&
                  installments >= 1 &&
                  installments <= 365)
                RegistrationField.requestedDuration:
                    '$installments ${workflowText('installments', 'វគ្គបង់')}',
              ...?previous?.fields,
              if (amount != null && _validatePrincipal(principal.text) == null)
                RegistrationField.requestedAmount: money(amount, currency),
            },
            addresses: previous?.addresses ?? const {},
            sketch: previous?.sketch,
          ),
        ),
      ),
    );
    if (!mounted || details == null) return;
    setState(() {
      _registrationPdfDetails = details;
      if (widget.guided && _isNewBorrower) {
        address.text = details.composedAddress(RegistrationAddress.current);
      }
    });
  }

  Widget _formDetailsAction(CustomerEntity? customer) {
    if (_loadingFormDetails) {
      return Text(
        workflowText(
          'Loading saved application details…',
          'កំពុងផ្ទុកព័ត៌មានពាក្យស្នើសុំ…',
        ),
      );
    }
    if (_formDetailsLoadFailed) {
      return OutlinedButton.icon(
        onPressed: () => _loadFormDetails(_draft!.id),
        icon: const Icon(Icons.refresh),
        label: Text(
          workflowText(
            'Could not load application details. Retry',
            'មិនអាចផ្ទុកព័ត៌មានពាក្យស្នើសុំ។ សាកល្បងម្តងទៀត',
          ),
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: !_canSaveForm || customer == null
          ? null
          : () => _openApplicationDetails(customer),
      icon: const Icon(Icons.edit_note_outlined),
      label: Text(
        workflowText('Edit application details', 'កែព័ត៌មានពាក្យស្នើសុំ'),
      ),
    );
  }

  String? _validateTerm(String? value, [LoanProductEntity? product]) {
    final parsed = int.tryParse((value ?? '').trim());
    final activeProduct = product ?? _productsById[_productId];
    final min = activeProduct?.minTerm ?? 1;
    final max = activeProduct?.maxTerm ?? 365;
    if (parsed == null || parsed < min || parsed > max) {
      return activeProduct == null
          ? 'application_term_invalid'.tr
          : workflowText(
              'Enter between $min and $max installments.',
              'សូមបញ្ចូលចំនួនវគ្គបង់ចាប់ពី $min ដល់ $max។',
            );
    }
    return null;
  }

  void _preview() {
    final selectedProduct = _productsById[_productId];
    if (busy || !_validateForm() || selectedProduct == null) return;
    if (_validateTerm(term.text, selectedProduct) != null) return;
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
    if (widget.guided || _saved != null) return _guided();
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
            onChanged: () => setState(() {}),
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
        _validateTerm(term.text, product) != null ||
        rate == null) {
      return [];
    }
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
    // Observe current user role so PDF actions react immediately.
    AuthService.instance.currentUser.value;
    final customer =
        _savedCustomer ??
        widget.existingCustomer ??
        (existing ? _customersById[_customerId] : null);
    final product = _productsById[_productId];
    if (_saved case final saved?) return _savedPage(saved, customer, product);
    final (caption, title) = switch (_step) {
      0 => ('Borrower details', 'ព័ត៌មានអ្នកខ្ចី'),
      1 => ('Location and photo', 'ទីតាំង និងរូបថត'),
      2 => ('Loan terms', 'លក្ខខណ្ឌឥណទាន'),
      _ => ('Review application', 'ពិនិត្យពាក្យស្នើសុំ'),
    };
    final stepNumber = existing && _step > 0 ? _step : _step + 1;
    final stepCount = existing ? 3 : 4;
    final actions = Wrap(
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
          )
        else
          WorkflowButton(
            workflowText('Cancel', 'បោះបង់'),
            onPressed: busy ? null : Get.back,
          ),
        if (_step >= 2 || !_isNewBorrower)
          WorkflowButton(
            'save_draft'.tr,
            onPressed: !_canSaveForm ? null : () => _save(false),
          ),
        WorkflowButton(
          busy
              ? 'application_saving'.tr
              : switch (_step) {
                  0 => workflowText('Continue →', 'បន្ត →'),
                  1 => workflowText(
                    'Continue to loan terms →',
                    'បន្តទៅលក្ខខណ្ឌ →',
                  ),
                  2 => workflowText('Review application →', 'ពិនិត្យពាក្យ →'),
                  _ => '${'submit'.tr} →',
                },
          primary: true,
          onPressed: busy || (_step == 3 && (!_consent || !_canSaveForm))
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
    );
    return Form(
      key: formKey,
      onChanged: () {
        if (_step == 2) setState(() {});
      },
      child: WorkflowPage(
        key: ValueKey(_step),
        section: 1,
        title: workflowText(caption, title),
        caption: caption,
        subtitle: workflowText(
          'Step $stepNumber of $stepCount',
          'ជំហាន $stepNumber នៃ $stepCount',
        ),
        footer: Builder(
          builder: (context) => MediaQuery.viewInsetsOf(context).bottom > 0
              ? const SizedBox.shrink()
              : Material(
                  color: Theme.of(context).colorScheme.surface,
                  elevation: 2,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_workflowError case final error?) ...[
                          Semantics(
                            liveRegion: true,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.dangerBackground,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                error,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        actions,
                      ],
                    ),
                  ),
                ),
        ),
        children: [
          _StepProgressStrip(
            existing: existing,
            currentStep: _step,
            onJumpBack: busy
                ? null
                : (target) => setState(() {
                    _step = target;
                    _workflowError = null;
                  }),
          ),
          const SizedBox(height: 16),
          if (_draft?.status == ApplicationStatus.changesRequested) ...[
            WorkflowPanel(
              color: AppColors.warningBackground,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: AppColors.warning,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          workflowText(
                            'Manager requested changes',
                            'អ្នកគ្រប់គ្រងស្នើសុំកែប្រែ',
                          ),
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(color: AppColors.warning),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _draft?.rejectionReason ??
                              applicationStatusText(_draft!.status),
                        ),
                      ],
                    ),
                  ),
                ],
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
        ],
      ),
    );
  });

  Widget _borrowerStep() {
    final fixed = _savedCustomer ?? widget.existingCustomer;
    if (fixed != null || existing) return _customerSection();
    final details = _registrationPdfDetails ??= RegistrationPdfDetails(
      fields: {},
      addresses: {},
    );
    details.fields.putIfAbsent(
      RegistrationField.date,
      () => DateFormat('dd/MM/yyyy').format(DateTime.now()),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.tealBackground,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 18, color: AppColors.teal),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  workflowText(
                    'Fill in the required fields (*) first. Optional sections can stay closed.',
                    'បំពេញប្រអប់ដែលមានសញ្ញា (*) ជាមុនសិន។ ផ្នែកមិនតម្រូវអាចទុកបិទបាន។',
                  ),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppColors.ink),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        RegistrationBorrowerTable(
          key: ObjectKey(details),
          details: details,
          useStoredAmounts: true,
          collapseOptional: true,
          showLoanRequestSection: false,
          name: _guidedField(
            name,
            'application_full_name'.tr,
            hint: workflowText('e.g. Sokha Dara', 'ឧ. សុខា តារា'),
          ),
          gender: DropdownButtonFormField<String>(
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
            onChanged: busy ? null : (value) => setState(() => gender = value!),
          ),
          birthDate: InkWell(
            onTap: busy ? null : _pickBirthDate,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: _guidedDecoration('application_birth_date'.tr),
              child: Row(
                children: [
                  Expanded(child: Text(workflowDate(birthDate))),
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: AppColors.muted,
                  ),
                ],
              ),
            ),
          ),
          phone: _guidedField(
            phone,
            'application_phone'.tr,
            hint: '012 345 678',
            keyboard: TextInputType.phone,
            validator: (value) =>
                (value ?? '').replaceAll(RegExp(r'\D'), '').length < 8
                ? workflowText(
                    'Enter a valid phone number',
                    'សូមបញ្ចូលលេខទូរស័ព្ទត្រឹមត្រូវ',
                  )
                : null,
          ),
          birthPlace: _guidedField(
            place,
            'application_birth_place'.tr,
            hint: workflowText('e.g. Phnom Penh', 'ឧ. រាជធានីភ្នំពេញ'),
          ),
          requireCurrentAddress: true,
          onCurrentAddressChanged: (value) => address.text = value,
        ),
        if (!widget.startWithNewCustomer) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => existing = true),
              icon: const Icon(Icons.person_search_outlined, size: 18),
              label: Text('existing_customer'.tr),
            ),
          ),
        ],
      ],
    );
  }

  Widget _locationStep() => WorkflowColumns(
    weights: const [60, 40],
    children: [
      WorkflowPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    workflowText('Current location *', 'ទីតាំងបច្ចុប្បន្ន *'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                StatusChip(
                  _pinSelected
                      ? workflowText('Done', 'រួចរាល់')
                      : workflowText('Required', 'តម្រូវ'),
                  color: _pinSelected ? AppColors.success : AppColors.teal,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              workflowText(
                'Tap below to drop a pin at the customer’s home or business.',
                'ចុចខាងក្រោមដើម្បីជ្រើសទីតាំងផ្ទះ ឬកន្លែងរកស៊ីរបស់អតិថិជនលើផែនទី។',
              ),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: _guidedDecoration(
                'application_address'.tr,
              ).copyWith(filled: true, fillColor: AppColors.canvas),
              child: Text(_resolvedCurrentAddress()),
            ),
            const SizedBox(height: 12),
            Material(
              color: _pinSelected
                  ? AppColors.successBackground
                  : AppColors.tealBackground,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                onTap: _pickMap,
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 170,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _pinSelected
                              ? Icons.check_circle_outline
                              : Icons.add_location_alt_outlined,
                          color: _pinSelected
                              ? AppColors.success
                              : AppColors.teal,
                          size: 38,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'application_set_pin'.tr,
                          style: TextStyle(
                            color: _pinSelected
                                ? AppColors.success
                                : AppColors.teal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (_pinSelected) ...[
                          const SizedBox(height: 4),
                          Text(
                            workflowText(
                              'Tap to adjust pin',
                              'ចុចដើម្បីកែទីតាំង',
                            ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  _pinSelected
                      ? Icons.check_circle_outline
                      : Icons.location_searching_outlined,
                  size: 18,
                  color: _pinSelected ? AppColors.success : AppColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _pinSelected
                        ? '${pin.latitude.toStringAsFixed(4)}, ${pin.longitude.toStringAsFixed(4)}'
                        : 'application_location'.tr,
                    style: TextStyle(
                      color: _pinSelected ? AppColors.ink : AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      WorkflowPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    workflowText('Face photo *', 'រូបថតមុខ *'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                StatusChip(
                  photo != null
                      ? workflowText('Done', 'រួចរាល់')
                      : workflowText('Required', 'តម្រូវ'),
                  color: photo != null ? AppColors.success : AppColors.teal,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              workflowText(
                'Take a clear front-facing photo of the customer.',
                'ថតរូបមុខអតិថិជនឱ្យបានច្បាស់។',
              ),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            Center(
              child: photo != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        photo!,
                        width: 200,
                        height: 200,
                        fit: BoxFit.cover,
                      ),
                    )
                  : Container(
                      width: 200,
                      height: 200,
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: const Icon(
                        Icons.person_outline,
                        size: 56,
                        color: AppColors.muted,
                      ),
                    ),
            ),
            const SizedBox(height: 14),
            WorkflowButton(
              (photo == null
                      ? 'application_take_photo'
                      : 'application_retake_photo')
                  .tr,
              primary: photo == null,
              onPressed: _pickPhoto,
            ),
            const SizedBox(height: 8),
            Text(
              workflowText(
                'Visible only to authorized loan staff.',
                'អាចមើលឃើញតែបុគ្គលិកដែលមានសិទ្ធិប៉ុណ្ណោះ។',
              ),
              style: const TextStyle(color: AppColors.muted, fontSize: 13),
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
              const SizedBox(height: 4),
              Text(
                workflowText(
                  'Choose a loan product, then enter principal, installments, and interest rate.',
                  'ជ្រើសរើសផលិតផលកម្ចី រួចបញ្ចូលប្រាក់ដើម ចំនួនវគ្គបង់ និងអត្រាការប្រាក់។',
                ),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              WorkflowColumns(
                breakpoint: 630,
                weights: const [62, 38],
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey(_productsById.keys.join(',')),
                    initialValue: product?.id,
                    isExpanded: true,
                    decoration: _guidedDecoration(
                      '${'application_product'.tr} *',
                    ),
                    items: [
                      for (final entry in _productsById.values)
                        DropdownMenuItem(
                          value: entry.id,
                          child: Text(
                            '${entry.name} · ${entry.frequency.name.tr} · ${PeriodicInterestRate.format(entry.periodicRatePercent)}%',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) =>
                        setState(() => _selectProduct(_productsById[value])),
                    validator: (value) =>
                        value == null ? 'application_choose_product'.tr : null,
                  ),
                  InputDecorator(
                    decoration: _guidedDecoration(
                      'currency'.tr,
                    ).copyWith(filled: true, fillColor: AppColors.canvas),
                    child: const Text('KHR · Cambodian riel (៛)'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              WorkflowColumns(
                breakpoint: 630,
                children: [
                  _guidedField(
                    principal,
                    'application_principal'.tr,
                    hint: '1000000',
                    suffixText: '៛',
                    helperText: workflowText(
                      'Whole riel amount requested',
                      'ចំនួនប្រាក់ដើមគិតជារៀល',
                    ),
                    keyboard: TextInputType.number,
                    validator: _validatePrincipal,
                  ),
                  _guidedField(
                    term,
                    'application_term'.tr,
                    hint: '${product?.defaultTerm ?? 12}',
                    helperText: product == null
                        ? null
                        : workflowText(
                            '${product.frequency.name.tr} · Allowed: ${product.minTerm}–${product.maxTerm}',
                            '${product.frequency.name.tr} · អនុញ្ញាត៖ ${product.minTerm}–${product.maxTerm}',
                          ),
                    keyboard: TextInputType.number,
                    validator: (value) => _validateTerm(value, product),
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
                    decoration:
                        _guidedDecoration(
                          '${'interest_rate_label'.tr} *',
                        ).copyWith(
                          hintText: '0.25',
                          suffixText: '%',
                          helperText: 'interest_rate_helper'.tr,
                          helperMaxLines: 3,
                        ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) =>
                        PeriodicInterestRate.tryParse(value ?? '') == null
                        ? 'interest_rate_invalid'.tr
                        : null,
                  ),
                  _administrationFeeField(),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        WorkflowPanel(
          padding: 16,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    workflowText(
                      'Additional form details (optional)',
                      'ព័ត៌មានបន្ថែមក្នុងទម្រង់ពាក្យស្នើសុំ (មិនតម្រូវ)',
                    ),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    workflowText(
                      'Collateral, guarantor/witness, co-borrower, or contract notes.',
                      'ទ្រព្យធានា សាក្សី អ្នករួមខ្ចី ឬលក្ខខណ្ឌកិច្ចសន្យា។',
                    ),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                  ),
                ],
              ),
              _formDetailsAction(
                customer ?? (_isNewBorrower ? _buildNewCustomer() : null),
              ),
            ],
          ),
        ),
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 14),
          WorkflowPanel(
            color: AppColors.tealBackground,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      workflowText('Repayment summary', 'សង្ខេបការសងប្រាក់'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    StatusChip(
                      '${product?.frequency.name.tr ?? ''} · ${workflowText('Flat rate', 'អត្រាថេរ')}',
                      color: AppColors.teal,
                    ),
                    StatusChip(
                      '${workflowText('First due', 'ថ្ងៃសងដំបូង')}: ${workflowDate(rows.first.dueDate)}',
                      color: AppColors.navy,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _termTotals(rows),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                      ),
                      onPressed: busy ? null : _preview,
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text('application_preview'.tr),
                    ),
                    if (_canGeneratePdf)
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => _previewPdf(rows, product!, customer),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: Text(
                          workflowText('Schedule PDF', 'តារាងសងប្រាក់ PDF'),
                        ),
                      ),
                  ],
                ),
                if (!_canGeneratePdf) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.lock_outline,
                        size: 16,
                        color: AppColors.ink,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          pdfApprovalRequiredMessage(),
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: AppColors.ink),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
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
        (
          workflowText('Administration fee', 'កម្រៃសេវារដ្ឋបាល'),
          (LoanApplicationFormData.tryParseAdministrationFee(
                    administrationFee.text,
                  ) ??
                  0)
              .toDouble(),
        ),
        (
          workflowText('Scheduled repayment', 'ប្រាក់ត្រូវសងតាមតារាង'),
          rows.fold<double>(0, (sum, row) => sum + row.totalDue),
        ),
      ])
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(color: AppColors.ink, fontSize: 13),
            ),
            const SizedBox(height: 4),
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
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusChip(
                workflowText(
                  'Borrower details entered',
                  'បានបំពេញព័ត៌មានអ្នកខ្ចី',
                ),
                color: AppColors.success,
              ),
              if (_pinSelected)
                StatusChip(
                  workflowText('Location selected', 'បានជ្រើសទីតាំង'),
                  color: AppColors.success,
                ),
              if (photo != null)
                StatusChip(
                  workflowText('Photo attached', 'បានភ្ជាប់រូបថត'),
                  color: AppColors.success,
                ),
            ],
          ),
          const SizedBox(height: 16),
          WorkflowColumns(
            children: [
              WorkflowPanel(
                color: AppColors.canvas,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'application_customer'.tr,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        if (_draft == null)
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => setState(() => _step = 0),
                            child: Text(workflowText('Edit', 'កែ')),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${borrower.fullName}\n'
                      '${'gender_${borrower.gender.toLowerCase()}'.tr} · '
                      '${borrower.ageOn(DateTime.now())} ${workflowText('years', 'ឆ្នាំ')}\n'
                      '${workflowDate(borrower.dateOfBirth)}\n'
                      '${portfolioPhone(borrower, home.auth.currentUser.value)}'
                      '${borrower.address.trim().isEmpty ? '' : '\n${borrower.address.trim()}'}',
                    ),
                  ],
                ),
              ),
              WorkflowPanel(
                color: AppColors.tealBackground,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'application_loan_terms'.tr,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => setState(() => _step = 2),
                          child: Text(workflowText('Edit', 'កែ')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${explicitMoney(double.tryParse(principal.text) ?? 0, currency)} · '
                      '${product?.frequency.name.tr ?? ''} · '
                      '${'loan_installment_count'.trParams({'count': term.text})}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'interest_rate_value'.trParams({
                        'rate': interestRate.text,
                      }),
                    ),
                    if (LoanApplicationFormData.tryParseAdministrationFee(
                          administrationFee.text,
                        )
                        case final fee?)
                      Text(
                        '${workflowText('Administration fee (separate)', 'កម្រៃសេវារដ្ឋបាល (ដាច់ដោយឡែក)')} · ${explicitMoney(fee.toDouble(), currency)}',
                      ),
                    if (rows.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${workflowText('First due', 'ថ្ងៃសងដំបូង')} ${workflowDate(rows.first.dueDate)}\n'
                        '${'preview_payment_total'.tr}: ${explicitMoney(rows.fold<double>(0, (sum, row) => sum + row.totalDue), currency)}',
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: _formDetailsAction(borrower),
          ),
          const SizedBox(height: 14),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _consent ? AppColors.teal : AppColors.line,
              ),
            ),
            child: CheckboxListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 4,
              ),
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
          ),
          if (!_canGeneratePdf) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.lock_outline,
                  size: 16,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    pdfApprovalRequiredMessage(),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                  ),
                ),
              ],
            ),
          ],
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
    final isDraft = saved.status == ApplicationStatus.draft;
    final savedCustomer = home.customers.firstWhereOrNull(
      (item) => item.id == saved.customerId,
    );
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
          padding: 32,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                workflowText(
                  caption,
                  submitted ? 'បានដាក់ស្នើដោយជោគជ័យ' : 'ព្រាងបានរក្សាទុក',
                ),
                style: Theme.of(
                  context,
                ).textTheme.headlineLarge?.copyWith(color: AppColors.success),
              ),
              const SizedBox(height: 14),
              Text(
                '${saved.reference}  •  ${customer?.fullName ?? ''}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Text(
                submitted
                    ? '${explicitMoney(saved.requestedPrincipal, saved.currency)} · '
                          '${'loan_installment_count'.trParams({'count': '${saved.term}'})} · '
                          '${product?.frequency.name.tr ?? ''}\n'
                          '${workflowText('Next: your manager reviews the application.', 'បន្ទាប់៖ អ្នកគ្រប់គ្រងនឹងពិនិត្យពាក្យស្នើសុំ។')}'
                    : workflowText(
                        'Saved at ${DateFormat('HH:mm').format(DateTime.now())}. Resume this application from the loan list.',
                        'បានរក្សាទុកនៅម៉ោង ${DateFormat('HH:mm').format(DateTime.now())}។ អ្នកអាចបន្តពាក្យស្នើសុំនេះពីបញ្ជីពាក្យស្នើសុំ។',
                      ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  WorkflowButton(
                    'view_application_form'.tr,
                    primary: true,
                    onPressed: () => openSavedApplicationPdf(
                      context,
                      repository: home.repository,
                      user: home.auth.currentUser.value,
                      application: saved,
                      customer: savedCustomer,
                      product: product,
                    ),
                  ),
                  WorkflowButton(
                    submitted
                        ? workflowText(
                            'Open application list →',
                            'បើកបញ្ជីពាក្យ →',
                          )
                        : workflowText('Continue draft →', 'បន្តពាក្យព្រាង →'),
                    onPressed: !isDraft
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
    if (!_canGeneratePdf) {
      final message = pdfApprovalRequiredMessage();
      if (widget.guided) {
        setState(() => _workflowError = message);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
      return;
    }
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
    openWorkflowPdf(context, preview, borrower);
  }

  InputDecoration _guidedDecoration(String label) => InputDecoration(
    labelText: label,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    errorMaxLines: 3,
  );

  Widget _guidedField(
    TextEditingController controller,
    String label, {
    String? hint,
    String? helperText,
    String? suffixText,
    TextInputType? keyboard,
    FormFieldValidator<String>? validator,
  }) => TextFormField(
    controller: controller,
    enabled: !busy,
    keyboardType: keyboard,
    decoration: _guidedDecoration('$label *').copyWith(
      hintText: hint,
      helperText: helperText,
      helperMaxLines: 2,
      suffixText: suffixText,
    ),
    validator:
        validator ??
        (value) =>
            (value ?? '').trim().isEmpty ? 'application_required'.tr : null,
  );

  Widget _customerSection() {
    if (widget.existingCustomer case final repeat?) {
      return _ApplicationSection(
        title: 'application_customer'.tr,
        subtitle: workflowText(
          'Creating a new loan for this existing borrower.',
          'បង្កើតកម្ចីថ្មីសម្រាប់អតិថិជនដែលមានស្រាប់នេះ។',
        ),
        icon: Icons.person_outline_rounded,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  repeat.fullName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(repeat.phone),
                if (repeat.address.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    repeat.address.trim(),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                  ),
                ],
              ],
            ),
          ),
          if (!widget.guided) _formDetailsAction(repeat),
        ],
      );
    }
    return _ApplicationSection(
      title: 'application_customer'.tr,
      subtitle: workflowText(
        'Select an existing customer or register a new borrower.',
        'ជ្រើសរើសអតិថិជនមានស្រាប់ ឬចុះឈ្មោះអតិថិជនថ្មី។',
      ),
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
              _textField(
                name,
                'application_full_name'.tr,
                hint: workflowText('e.g. Sokha Dara', 'ឧ. សុខា តារា'),
              ),
              _textField(
                phone,
                'application_phone'.tr,
                hint: '012 345 678',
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
          _textField(
            place,
            'application_birth_place'.tr,
            hint: workflowText('e.g. Phnom Penh', 'ឧ. រាជធានីភ្នំពេញ'),
          ),
          _textField(
            address,
            'application_address'.tr,
            hint: workflowText(
              'Village, commune, district, province',
              'ភូមិ ឃុំ/សង្កាត់ ស្រុក/ខណ្ឌ ខេត្ត/រាជធានី',
            ),
          ),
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
    final selectedProduct = _productsById[_productId];
    final rows = _guidedSchedule();
    return _ApplicationSection(
      title: 'application_loan_terms'.tr,
      subtitle: workflowText(
        'Enter the loan amount, installments, and interest rate.',
        'បញ្ចូលទឹកប្រាក់កម្ចី ចំនួនវគ្គបង់ និងអត្រាការប្រាក់។',
      ),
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
                    child: Text(
                      '${entry.name} · ${entry.frequency.name.tr} · ${PeriodicInterestRate.format(entry.periodicRatePercent)}%',
                    ),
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
              hint: '1000000',
              suffixText: '៛',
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
          hint: '${selectedProduct?.defaultTerm ?? 12}',
          helperText: selectedProduct == null
              ? null
              : workflowText(
                  '${selectedProduct.frequency.name.tr} · Allowed: ${selectedProduct.minTerm}–${selectedProduct.maxTerm}',
                  '${selectedProduct.frequency.name.tr} · អនុញ្ញាត៖ ${selectedProduct.minTerm}–${selectedProduct.maxTerm}',
                ),
          keyboard: TextInputType.number,
          validator: (value) => _validateTerm(value),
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
                  hintText: '0.25',
                  suffixText: '%',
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
        _administrationFeeField(),
        if (rows.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.tealBackground,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workflowText('Per installment', 'ក្នុងមួយគ្រា'),
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.ink),
                    ),
                    Text(
                      explicitMoney(rows.first.totalDue, currency),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workflowText(
                        'Scheduled repayment',
                        'ប្រាក់ត្រូវសងតាមតារាង',
                      ),
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.ink),
                    ),
                    Text(
                      explicitMoney(
                        rows.fold<double>(0, (sum, row) => sum + row.totalDue),
                        currency,
                      ),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ],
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

  Widget _administrationFeeField() => TextFormField(
    key: const Key('application-administration-fee'),
    controller: administrationFee,
    keyboardType: TextInputType.number,
    enabled: !busy && !_loadingFormDetails && !_formDetailsLoadFailed,
    decoration: InputDecoration(
      labelText: workflowText(
        'Administration fee (KHR)',
        'កម្រៃសេវារដ្ឋបាល (រៀល)',
      ),
      hintText: '0',
      suffixText: '៛',
      floatingLabelBehavior: FloatingLabelBehavior.always,
      helperText: workflowText(
        'Optional. Recorded separately from repayments.',
        'មិនតម្រូវឲ្យបំពេញ។ កត់ត្រាដាច់ដោយឡែកពីការសងប្រាក់។',
      ),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    validator: (value) =>
        (value?.trim().isNotEmpty ?? false) &&
            LoanApplicationFormData.tryParseAdministrationFee(value) == null
        ? workflowText(
            'Enter a non-negative whole riel amount.',
            'សូមបញ្ចូលចំនួនគត់រៀលធំជាង ឬស្មើសូន្យ។',
          )
        : null,
  );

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
    String? hint,
    String? helperText,
    String? suffixText,
    TextInputType? keyboard,
    FormFieldValidator<String>? validator,
  }) => _LabeledField(
    label: label,
    child: TextFormField(
      controller: controller,
      enabled: !busy,
      keyboardType: keyboard,
      decoration: InputDecoration(
        hintText: hint,
        helperText: helperText,
        helperMaxLines: 2,
        suffixText: suffixText,
        errorMaxLines: 4,
      ),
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
      onPressed: !_canSaveForm ? null : () => _save(false),
      child: Text('save_draft'.tr, textAlign: TextAlign.center),
    );
    final submit = FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      onPressed: !_canSaveForm ? null : () => _save(true),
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

class _StepProgressStrip extends StatelessWidget {
  const _StepProgressStrip({
    required this.existing,
    required this.currentStep,
    required this.onJumpBack,
  });

  final bool existing;
  final int currentStep;
  final ValueChanged<int>? onJumpBack;

  @override
  Widget build(BuildContext context) {
    final steps = <(int, String)>[
      (
        0,
        existing
            ? workflowText('Customer', 'អតិថិជន')
            : workflowText('Borrower', 'អ្នកខ្ចី'),
      ),
      if (!existing) (1, workflowText('Location & Photo', 'ទីតាំង/រូបថត')),
      (2, workflowText('Loan Terms', 'លក្ខខណ្ឌ')),
      (3, workflowText('Review', 'ពិនិត្យ')),
    ];
    final activeIndex = steps.indexWhere((step) => step.$1 == currentStep);
    final progress = (activeIndex + 1) / steps.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: progress,
          minHeight: 6,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          semanticsLabel: workflowText(
            'Application progress',
            'ដំណើរការពាក្យស្នើសុំ',
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (index, (stepId, label)) in steps.indexed)
              _stepPill(
                context,
                number: index + 1,
                label: label,
                active: stepId == currentStep,
                completed: index < activeIndex,
                onTap: index < activeIndex && onJumpBack != null
                    ? () => onJumpBack!(stepId)
                    : null,
              ),
          ],
        ),
      ],
    );
  }

  Widget _stepPill(
    BuildContext context, {
    required int number,
    required String label,
    required bool active,
    required bool completed,
    VoidCallback? onTap,
  }) {
    final background = active
        ? AppColors.teal
        : completed
        ? AppColors.successBackground
        : Colors.white;
    final foreground = active
        ? Colors.white
        : completed
        ? AppColors.success
        : AppColors.muted;
    final border = active
        ? AppColors.teal
        : completed
        ? AppColors.success.withValues(alpha: .35)
        : AppColors.line;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (completed)
            Icon(Icons.check_circle, size: 16, color: foreground)
          else
            Text(
              '$number.',
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: foreground,
              fontWeight: active || completed
                  ? FontWeight.w700
                  : FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: border),
        ),
        child: content,
      );
    }
    return Material(
      color: background,
      shape: StadiumBorder(side: BorderSide(color: border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Center(widthFactor: 1, child: content),
        ),
      ),
    );
  }
}

class _ApplicationSection extends StatelessWidget {
  const _ApplicationSection({
    required this.title,
    required this.icon,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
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
              crossAxisAlignment: CrossAxisAlignment.start,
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        headingLevel: 2,
                        container: true,
                        child: Text(title, style: theme.textTheme.titleLarge),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ],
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
