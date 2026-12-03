import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

import '../../../controllers/home_controller.dart';
import '../../../data/loan_repository.dart';
import '../../../models/entities.dart';
import '../../../routes/app_routes.dart';
import '../../../services/auth_service.dart';
import '../../../services/error_messages.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/saved_loan_installment.dart';
import '../../../widgets/workflow.dart';
import '../../applications/pages/application_form_page.dart';

class CustomerLoanHistoryPage extends StatefulWidget {
  const CustomerLoanHistoryPage({super.key, required this.customer});

  final CustomerEntity customer;

  @override
  State<CustomerLoanHistoryPage> createState() =>
      _CustomerLoanHistoryPageState();
}

class _CustomerLoanHistoryPageState extends State<CustomerLoanHistoryPage> {
  final _repository = Get.find<LoanRepository>();
  late Future<List<LoanEntity>> _history;
  late CustomerEntity _customer;
  var _savingAvatar = false;

  @override
  void initState() {
    super.initState();
    _customer = widget.customer;
    _history = _repository.loansForCustomer(_customer.id);
  }

  Future<void> _refresh() async {
    final request = _repository.loansForCustomer(_customer.id);
    setState(() {
      _history = request;
    });
    // The FutureBuilder displays a retry state when this request fails.
    await request.then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

  Future<void> _startNewLoan() async {
    await Get.toNamed<void>(AppRoutes.applicationForm, arguments: _customer);
    if (mounted) await _refresh();
  }

  Future<void> _editAvatar() async {
    if (_savingAvatar) return;
    final action = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            if (_customer.photoPath != null ||
                _customer.photoUrl != null ||
                _customer.photoBytes != null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remove photo'),
                onTap: () => Navigator.pop(context, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    try {
      setState(() => _savingAvatar = true);
      XFile? file;
      if (action is ImageSource) {
        file = await ImagePicker().pickImage(
          source: action,
          imageQuality: 80,
          maxWidth: 1200,
          maxHeight: 1200,
        );
        if (file == null) return;
      }
      final bytes = await file?.readAsBytes();
      if (bytes != null && bytes.length > 5 * 1024 * 1024) {
        throw StateError('Choose a photo smaller than 5 MB.');
      }
      final rawExtension = file?.name.split('.').last.toLowerCase() ?? 'jpg';
      final extension =
          const {'jpg', 'jpeg', 'png', 'webp'}.contains(rawExtension)
          ? rawExtension
          : 'jpg';
      await _repository.updateCustomerAvatar(
        _customer,
        photoBytes: bytes,
        photoExtension: extension,
      );
      if (!mounted) return;
      setState(() {
        _customer = CustomerEntity(
          id: _customer.id,
          fullName: _customer.fullName,
          gender: _customer.gender,
          dateOfBirth: _customer.dateOfBirth,
          placeOfBirth: _customer.placeOfBirth,
          address: _customer.address,
          phone: _customer.phone,
          latitude: _customer.latitude,
          longitude: _customer.longitude,
          officerId: _customer.officerId,
          photoPath: bytes == null ? null : 'pending-refresh',
          photoBytes: bytes,
        );
      });
      if (Get.isRegistered<HomeController>()) {
        final home = Get.find<HomeController>();
        await home.load();
        final refreshed = home.customers.firstWhereOrNull(
          (item) => item.id == _customer.id,
        );
        if (mounted && refreshed != null) {
          setState(() => _customer = refreshed);
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              friendlyErrorMessage(
                error,
                fallbackEn: 'Could not update photo. Please try again.',
                fallbackKm: 'មិនអាចកែប្រែរូបភាពបានទេ។ សូមព្យាយាមម្ដងទៀត។',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _savingAvatar = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final staff = AuthService.instance.currentUser.value;
    final desktop = workflowDesktop(context);
    final side = desktop ? 32.0 : 16.0;
    return WorkflowScaffold(
      section: 2,
      body: FutureBuilder<List<LoanEntity>>(
        future: _history,
        builder: (context, snapshot) {
          final loans = snapshot.data ?? const <LoanEntity>[];
          final profile = _CustomerHeading(
            customer: _customer,
            onNewLoan: _startNewLoan,
            onEditAvatar: staff?.id == _customer.officerId ? _editAvatar : null,
            savingAvatar: _savingAvatar,
            staff: staff,
            desktop: desktop,
          );
          final history = WorkflowPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (snapshot.connectionState == ConnectionState.waiting &&
                    loans.isEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Text('loan_history_loading'.tr),
                  )
                else if (snapshot.hasError) ...[
                  Semantics(
                    liveRegion: true,
                    child: Text('loan_history_error'.tr),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: WorkflowButton('retry'.tr, onPressed: _refresh),
                  ),
                ] else ...[
                  _HistorySummary(loans: loans),
                  const SizedBox(height: 12),
                  if (loans.isEmpty) Text('loan_history_empty'.tr),
                  for (final loan in loans) ...[
                    _LoanHistoryEntry(key: ValueKey(loan.id), loan: loan),
                    const SizedBox(height: 8),
                  ],
                  if (Get.isRegistered<HomeController>())
                    Obx(() {
                      final home = Get.find<HomeController>();
                      final applications = home.applications
                          .where(
                            (app) =>
                                app.customerId == _customer.id &&
                                home.loanForApplication(app.id) == null,
                          )
                          .toList();
                      if (applications.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 12),
                          Text(
                            'applications'.tr,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          WorkflowTable(
                            minimumWidth: 290,
                            headers: [
                              workflowText('Reference', 'លេខយោង'),
                              'application_principal'.tr,
                              workflowText('Status', 'ស្ថានភាព'),
                            ],
                            rows: [
                              for (final app in applications)
                                [
                                  app.reference,
                                  explicitMoney(
                                    app.requestedPrincipal,
                                    app.currency,
                                  ),
                                  applicationStatusText(app.status),
                                ],
                            ],
                          ),
                          for (final app in applications)
                            if (app.officerId == staff?.id &&
                                app.currency == LoanCurrency.khr &&
                                (app.status == ApplicationStatus.draft ||
                                    app.status ==
                                        ApplicationStatus.changesRequested))
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: () => Get.to<void>(
                                    () => ApplicationFormPage(
                                      existingCustomer: _customer,
                                      guided: true,
                                      draft: app,
                                    ),
                                  ),
                                  child: Text(
                                    '${workflowText('Continue draft', 'បន្តពាក្យព្រាង')} • ${app.reference} →',
                                  ),
                                ),
                              ),
                        ],
                      );
                    }),
                ],
                if (desktop)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: WorkflowButton(
                      'repeat_loan'.tr,
                      primary: true,
                      onPressed: _startNewLoan,
                    ),
                  ),
              ],
            ),
          );
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(side, 16, side, 32),
              children: [
                WorkflowHeader(
                  title: workflowText('Customer profile', 'ប្រវត្តិអតិថិជន'),
                  caption: 'Customer profile',
                  action: IconButton(
                    tooltip: 'loan_history_refresh'.tr,
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ),
                const SizedBox(height: 16),
                WorkflowColumns(
                  weights: const [36, 64],
                  breakpoint: desktop ? 675 : double.infinity,
                  children: [profile, history],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CustomerHeading extends StatelessWidget {
  const _CustomerHeading({
    required this.customer,
    required this.onNewLoan,
    required this.onEditAvatar,
    required this.savingAvatar,
    required this.staff,
    required this.desktop,
  });

  final CustomerEntity customer;
  final VoidCallback onNewLoan;
  final VoidCallback? onEditAvatar;
  final bool savingAvatar;
  final StaffUserEntity? staff;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return WorkflowPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CustomerPortrait(customer, size: 80),
              if (onEditAvatar != null)
                PositionedDirectional(
                  end: 0,
                  bottom: 0,
                  child: IconButton.filledTonal(
                    key: const ValueKey('edit-customer-avatar'),
                    tooltip: 'Change profile photo',
                    onPressed: savingAvatar ? null : onEditAvatar,
                    icon: savingAvatar
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_a_photo_outlined, size: 20),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            container: true,
            header: true,
            child: Text(
              customer.fullName,
              style: theme.textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 4),
          if (desktop) ...[
            Text(customer.id, style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 12),
            Text(
              workflowText('Personal information', 'ព័ត៌មានផ្ទាល់ខ្លួន'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
          ],
          Text(
            '${'application_gender'.tr} • ${'gender_${customer.gender.toLowerCase()}'.tr}',
          ),
          Text(
            '${workflowDate(customer.dateOfBirth)} • ${customer.ageOn(DateTime.now())} ${workflowText('years', 'ឆ្នាំ')}',
          ),
          Text(customer.placeOfBirth),
          Text(portfolioPhone(customer, staff)),
          if (customer.address.trim().isNotEmpty) Text(customer.address),
          if (!desktop) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onNewLoan,
              icon: const Icon(Icons.add),
              label: Text('repeat_loan'.tr),
            ),
          ],
        ],
      ),
    );
  }
}

class _HistorySummary extends StatelessWidget {
  const _HistorySummary({required this.loans});

  final List<LoanEntity> loans;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outstanding = <LoanCurrency, double>{};
    for (final loan in loans) {
      outstanding.update(
        loan.currency,
        (value) => value + loan.outstandingPrincipal,
        ifAbsent: () => loan.outstandingPrincipal,
      );
    }
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        Semantics(
          header: true,
          container: true,
          child: Text(
            '${'customer_loan_history'.tr} (${loans.length})',
            style: theme.textTheme.titleMedium,
          ),
        ),
        for (final entry in outstanding.entries)
          Text(
            '${'outstanding_principal'.tr} · ${money(entry.value, entry.key)}',
            style: theme.textTheme.bodyMedium,
          ),
      ],
    );
  }
}

class _LoanHistoryEntry extends StatelessWidget {
  const _LoanHistoryEntry({super.key, required this.loan});

  final LoanEntity loan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final today = DateTime.now();
    return Card.outlined(
      margin: EdgeInsets.zero,
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey(loan.id),
        title: Text(loan.reference, style: theme.textTheme.titleMedium),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${loan.productName} · ${loan.frequency.name.tr}'),
            Text(
              'loan_disbursed_on'.trParams({
                'date': savedLoanDate(loan.disbursedAt),
              }),
            ),
            Text(
              'loan_principal'.trParams({
                'amount': money(loan.principal, loan.currency),
              }),
            ),
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusChip(
                  (loan.isSettled ? 'loan_settled' : 'loan_open').tr,
                  color: loan.isSettled ? colors.primary : colors.tertiary,
                ),
                Text(
                  'loan_installment_count'.trParams({'count': '${loan.term}'}),
                ),
              ],
            ),
          ],
        ),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () =>
                  Get.toNamed<void>(AppRoutes.loanDetail, arguments: loan),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: Text('schedule_pdf'.tr),
            ),
          ),
          const SizedBox(height: 8),
          if (loan.installments.isEmpty) Text('loan_schedule_empty'.tr),
          for (final item in loan.installments)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SavedLoanInstallment(
                item: item,
                currency: loan.currency,
                reportDate: today,
              ),
            ),
        ],
      ),
    );
  }
}
