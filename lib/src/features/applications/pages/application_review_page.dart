import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../../controllers/home_controller.dart';
import '../../../models/entities.dart';
import '../../../routes/app_routes.dart';
import '../../../services/error_messages.dart';
import '../../../services/schedule_engine.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/workflow.dart';
import '../../../widgets/workflow_schedule.dart';

Color applicationStatusColor(ApplicationStatus status) => switch (status) {
  ApplicationStatus.approved => AppColors.success,
  ApplicationStatus.rejected => AppColors.danger,
  ApplicationStatus.draft => AppColors.muted,
  _ => AppColors.warning,
};

class ApplicationReviewPage extends StatefulWidget {
  const ApplicationReviewPage({super.key});

  @override
  State<ApplicationReviewPage> createState() => _ApplicationReviewPageState();
}

class _ApplicationReviewPageState extends State<ApplicationReviewPage> {
  final _home = HomeController.ensure();
  final _reason = TextEditingController();
  ApplicationStatus? _filter;
  String? _selected;
  String? _error;
  bool _busy = false;
  static const _reviewable = [
    ApplicationStatus.submitted,
    ApplicationStatus.underReview,
  ];

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _decide(
    LoanApplicationEntity app,
    ApplicationStatus decision,
  ) async {
    if (_busy) return;
    final reason = _reason.text.trim();
    if (decision != ApplicationStatus.approved && reason.isEmpty) {
      setState(
        () => _error = workflowText(
          'Reason is required for Reject or Request Changes.',
          'តម្រូវឱ្យបញ្ជាក់មូលហេតុសម្រាប់ការបដិសេធ ឬស្នើសុំកែប្រែ។',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (decision == ApplicationStatus.changesRequested) {
        await _home.repository.requestApplicationChanges(app.id, reason);
      } else {
        await _home.repository.reviewApplication(
          app.id,
          approve: decision == ApplicationStatus.approved,
          reason: reason,
        );
      }
      await _home.load();
      if (!mounted) return;
      final updated = _home.applications.firstWhereOrNull(
        (item) => item.id == app.id,
      );
      if (updated == null || updated.status != decision) {
        setState(
          () => _error =
              _home.error.value ??
              workflowText(
                'Could not refresh the application.',
                'មិនអាចផ្ទុកព័ត៌មានពាក្យស្នើសុំឡើងវិញបានទេ។',
              ),
        );
        return;
      }
      _reason.clear();
      if (decision == ApplicationStatus.approved) {
        await Get.to<void>(() => DisbursementPage(application: updated));
      } else {
        await Get.to<void>(() => ApplicationDecisionPage(application: updated));
      }
    } catch (error) {
      if (mounted) setState(() => _error = friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final user = _home.auth.currentUser.value;
    if (user?.role != StaffRole.manager) return const SizedBox.shrink();
    final apps = _home.applications
        .where(
          (app) => _filter == null
              ? _reviewable.contains(app.status) ||
                    app.status == ApplicationStatus.changesRequested
              : app.status == _filter,
        )
        .toList();
    final open =
        apps.firstWhereOrNull((app) => app.id == _selected) ?? apps.firstOrNull;
    final customers = {
      for (final customer in _home.customers) customer.id: customer,
    };
    final side = workflowDesktop(context) ? 32.0 : 16.0;
    return AsyncBody(
      loading: _home.loading.value && apps.isEmpty && !_busy,
      error: _home.error.value,
      onRetry: _home.load,
      child: RefreshIndicator(
        onRefresh: _home.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(side, 16, side, 32),
          children: [
            WorkflowHeader(
              title: workflowText('Approval review', 'អនុម័តពាក្យស្នើសុំ'),
              caption: workflowText('Approval review', 'អនុម័តពាក្យស្នើសុំ'),
              action: IconButton(
                tooltip: workflowText('Refresh queue', 'ផ្ទុកបញ្ជីឡើងវិញ'),
                onPressed: _busy ? null : _home.load,
                icon: const Icon(Icons.refresh),
              ),
            ),
            const SizedBox(height: 16),
            WorkflowColumns(
              weights: const [45, 55],
              children: [
                WorkflowPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${workflowText('Review queue', 'ពាក្យរង់ចាំពិនិត្យ')}  ${apps.length}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<ApplicationStatus>(
                        initialValue: _filter,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: workflowText('Filter', 'តម្រង'),
                        ),
                        items: [
                          DropdownMenuItem(
                            child: Text(
                              workflowText(
                                'Review queue',
                                'ពាក្យរង់ចាំពិនិត្យ',
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final status in ApplicationStatus.values.where(
                            (status) => status != ApplicationStatus.draft,
                          ))
                            DropdownMenuItem(
                              value: status,
                              child: Text(
                                applicationStatusText(status),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (status) => setState(() {
                                _filter = status;
                                _selected = null;
                                _reason.clear();
                                _error = null;
                              }),
                      ),
                      for (final app in apps) ...[
                        const SizedBox(height: 12),
                        Material(
                          color: app.id == open?.id
                              ? AppColors.tealBackground
                              : AppColors.canvas,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _busy
                                ? null
                                : () => setState(() {
                                    _selected = app.id;
                                    _reason.clear();
                                    _error = null;
                                  }),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    customers[app.customerId]?.fullName ??
                                        app.reference,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '${explicitMoney(app.requestedPrincipal, app.currency)}  •  ${app.term} installments',
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    '${applicationStatusText(app.status)}  •  ${workflowDate(app.submittedAt ?? app.createdAt)}',
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (apps.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text('empty'.tr),
                        ),
                    ],
                  ),
                ),
                if (open != null)
                  _detail(context, open, customers[open.customerId], user),
              ],
            ),
          ],
        ),
      ),
    );
  });

  Widget _detail(
    BuildContext context,
    LoanApplicationEntity app,
    CustomerEntity? customer,
    StaffUserEntity? user,
  ) {
    final product = _home.products.firstWhereOrNull(
      (item) => item.id == app.productId,
    );
    final rate = app.periodicRatePercent ?? product?.periodicRatePercent ?? 0;
    final rows = product == null
        ? const <LoanInstallmentEntity>[]
        : _schedule(app, product, DateTime.now());
    final reviewable = _reviewable.contains(app.status);
    final loan = _home.loanForApplication(app.id);
    return WorkflowPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (customer != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CustomerPortrait(customer, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        customer.fullName,
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${app.reference}  •  ${portfolioPhone(customer, user)}',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                      if (customer.address.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          customer.address,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ] else ...[
            Text(
              app.reference,
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 12),
          ],
          StatusChip(
            '● ${applicationStatusText(app.status)}',
            color: applicationStatusColor(app.status),
          ),
          const SizedBox(height: 12),
          Text(
            '${explicitMoney(app.requestedPrincipal, app.currency)} • ${product?.frequency.name.tr ?? ''} • ${app.term} installments',
          ),
          Text('Flat ${PeriodicInterestRate.format(rate)}% per installment'),
          if (rows.isNotEmpty) ...[
            Text('First due ${workflowDate(rows.first.dueDate)}'),
            Text(
              'Total interest ${explicitMoney(rows.fold<double>(0, (sum, row) => sum + row.interestDue), app.currency)}',
            ),
            Text(
              'Total repayable ${explicitMoney(rows.fold<double>(0, (sum, row) => sum + row.totalDue), app.currency)}',
            ),
          ],
          const SizedBox(height: 12),
          if (reviewable) ...[
            TextField(
              controller: _reason,
              enabled: !_busy,
              maxLength: 1000,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: workflowText(
                  'Reason (required for Reject / Changes)',
                  'មូលហេតុ (តម្រូវសម្រាប់បដិសេធ / កែប្រែ)',
                ),
                errorText: _error,
                errorMaxLines: 3,
                counterText: '',
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Reason is required for Reject or Request Changes.',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            WorkflowColumns(
              breakpoint: 480,
              children: [
                WorkflowButton(
                  workflowText('Approve', 'អនុម័ត'),
                  width: 0,
                  primary: true,
                  onPressed: _busy
                      ? null
                      : () => _decide(app, ApplicationStatus.approved),
                ),
                WorkflowButton(
                  workflowText('Request changes', 'ស្នើកែប្រែ'),
                  width: 0,
                  onPressed: _busy
                      ? null
                      : () => _decide(app, ApplicationStatus.changesRequested),
                ),
                WorkflowButton(
                  workflowText('Reject', 'បដិសេធ'),
                  width: 0,
                  color: AppColors.danger,
                  onPressed: _busy
                      ? null
                      : () => _decide(app, ApplicationStatus.rejected),
                ),
              ],
            ),
          ] else if (loan != null)
            WorkflowButton(
              'schedule_pdf'.tr,
              primary: true,
              onPressed: () =>
                  Get.toNamed<void>(AppRoutes.loanDetail, arguments: loan),
            )
          else if (app.status == ApplicationStatus.approved)
            WorkflowButton(
              workflowText('Record disbursement', 'កត់ត្រាបញ្ចេញប្រាក់'),
              primary: true,
              onPressed: () =>
                  Get.to<void>(() => DisbursementPage(application: app)),
            )
          else
            WorkflowButton(
              workflowText('View decision', 'មើលសេចក្តីសម្រេច'),
              primary: true,
              onPressed: () =>
                  Get.to<void>(() => ApplicationDecisionPage(application: app)),
            ),
        ],
      ),
    );
  }
}

class ApplicationDecisionPage extends StatelessWidget {
  const ApplicationDecisionPage({super.key, required this.application});
  final LoanApplicationEntity application;

  @override
  Widget build(BuildContext context) {
    final home = HomeController.ensure();
    final customer = home.customers.firstWhereOrNull(
      (item) => item.id == application.customerId,
    );
    final isManager = home.auth.currentUser.value?.role == StaffRole.manager;
    final rejected = application.status == ApplicationStatus.rejected;
    final caption = rejected ? 'Application rejected' : 'Changes requested';
    final title = rejected ? 'បដិសេធពាក្យស្នើសុំ' : 'ស្នើសុំកែប្រែ';
    final reviewed = application.reviewedAt;
    final color = applicationStatusColor(application.status);
    return WorkflowPage(
      section: isManager ? 5 : 1,
      title: workflowText(caption, title),
      caption: caption,
      children: [
        WorkflowPanel(
          padding: 40,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                workflowText(caption, 'បាន$title'),
                style: Theme.of(
                  context,
                ).textTheme.headlineLarge?.copyWith(color: color),
              ),
              const SizedBox(height: 12),
              Text(
                '${application.reference} • ${customer?.fullName ?? ''}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              StatusChip(
                '● ${applicationStatusText(application.status)}',
                color: color,
              ),
              const SizedBox(height: 14),
              Text(workflowText('Reason', 'មូលហេតុ')),
              Text(application.rejectionReason ?? '—'),
              const SizedBox(height: 14),
              Text(
                '${reviewed == null ? '' : '${workflowText('Decision recorded', 'កត់ត្រាការសម្រេចនៅ')} ${DateFormat('dd MMM yyyy, HH:mm', 'en_US').format(reviewed)} • ${workflowText('Manager', 'អ្នកគ្រប់គ្រង')}\n'}'
                '${workflowText('Borrower record retained. No loan has been disbursed.', 'កំណត់ត្រាអតិថិជនត្រូវបានរក្សាទុក ដោយមិនទាន់បញ្ចេញប្រាក់ឡើយ។')}',
                style: const TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              WorkflowButton(
                isManager
                    ? workflowText(
                        'Back to review queue',
                        'ត្រឡប់ទៅបញ្ជីពិនិត្យ',
                      )
                    : workflowText(
                        'Back to applications',
                        'ត្រឡប់ទៅពាក្យស្នើសុំ',
                      ),
                onPressed: Get.back,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class DisbursementPage extends StatefulWidget {
  const DisbursementPage({super.key, required this.application});
  final LoanApplicationEntity application;

  @override
  State<DisbursementPage> createState() => _DisbursementPageState();
}

class _DisbursementPageState extends State<DisbursementPage> {
  final _home = HomeController.ensure();
  DateTime _date = DateTime.now();
  bool _confirmed = false;
  bool _busy = false;
  String? _error;

  Future<void> _disburse() async {
    if (!_confirmed ||
        _busy ||
        _home.auth.currentUser.value?.role != StaffRole.manager) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final app = widget.application;
      final loan = await _home.repository.disburse(app.id, _date);
      await _home.load();
      if (mounted) Get.offNamed<void>(AppRoutes.loanDetail, arguments: loan);
    } catch (error) {
      await _home.load();
      if (!mounted) return;
      final loan = _home.loanForApplication(widget.application.id);
      if (loan != null) {
        Get.offNamed<void>(AppRoutes.loanDetail, arguments: loan);
      } else {
        setState(() {
          _error = friendlyErrorMessage(error);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.application;
    final customer = _home.customers.firstWhereOrNull(
      (item) => item.id == app.customerId,
    );
    final product = _home.products.firstWhereOrNull(
      (item) => item.id == app.productId,
    );
    final rows = product == null
        ? const <LoanInstallmentEntity>[]
        : _schedule(app, product, _date);
    return WorkflowPage(
      section: 1,
      title: workflowText('Awaiting disbursement', 'រង់ចាំបញ្ចេញប្រាក់'),
      caption: 'Awaiting disbursement',
      children: [
        WorkflowPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  StatusChip('● Approved', color: AppColors.success),
                  StatusChip(
                    '● Awaiting Disbursement',
                    color: AppColors.warning,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '${customer?.fullName ?? ''}  •  ${app.reference}',
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 12),
              if (app.reviewedAt case final reviewed?)
                Text(
                  'Approved ${DateFormat('dd MMM yyyy, HH:mm', 'en_US').format(reviewed)} • Manager',
                ),
              Text(
                'Outstanding principal before disbursement: ${explicitMoney(0, app.currency)}',
              ),
              const SizedBox(height: 12),
              WorkflowColumns(
                breakpoint: 480,
                children: [
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Disbursement amount',
                    ),
                    child: Text(
                      explicitMoney(app.requestedPrincipal, app.currency),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: _date,
                              firstDate: DateTime(2000),
                              lastDate: DateTime.now(),
                            );
                            if (date != null && mounted) {
                              setState(() => _date = date);
                            }
                          },
                    child: Text('Disbursement date • ${workflowDate(_date)}'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (rows.isNotEmpty)
                Text(
                  'Schedule: ${rows.length} × ${explicitMoney(rows.first.totalDue, app.currency)} • first due ${workflowDate(rows.first.dueDate)}',
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _confirmed,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _confirmed = value == true),
                title: const Text(
                  'Confirm beneficiary identity and receipt of funds.',
                ),
              ),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            WorkflowButton(
              workflowText('Record disbursement', 'កត់ត្រាបញ្ចេញប្រាក់'),
              primary: true,
              onPressed: _confirmed && !_busy ? _disburse : null,
            ),
            WorkflowButton(
              workflowText('View schedule', 'មើលកាលវិភាគ'),
              onPressed: rows.isEmpty
                  ? null
                  : () => Get.to<void>(
                      () => WorkflowPage(
                        section: 1,
                        title: 'schedule_preview'.tr,
                        caption: workflowText(
                          'Schedule preview',
                          'តារាងសងប្រាក់ជាមុន',
                        ),
                        children: [
                          WorkflowSchedule(items: rows, currency: app.currency),
                          const SizedBox(height: 16),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: WorkflowButton(
                              workflowText('Back', 'ត្រឡប់ក្រោយ'),
                              onPressed: Get.back,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            WorkflowButton(
              workflowText('Cancel', 'បោះបង់'),
              onPressed: _busy ? null : Get.back,
            ),
          ],
        ),
      ],
    );
  }
}

List<LoanInstallmentEntity> _schedule(
  LoanApplicationEntity app,
  LoanProductEntity product,
  DateTime date,
) => ScheduleEngine.generate(
  principal: app.requestedPrincipal,
  term: app.term,
  periodicRatePercent: app.periodicRatePercent ?? product.periodicRatePercent,
  frequency: product.frequency,
  currency: app.currency,
  disbursedAt: date,
);
