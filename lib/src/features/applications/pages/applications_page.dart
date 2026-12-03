import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../../controllers/home_controller.dart';
import '../../../models/entities.dart';
import '../../../routes/app_routes.dart';
import '../../../services/auth_service.dart';
import '../../../services/pdf_permissions.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/document_preview.dart';
import '../../../widgets/workflow.dart';
import 'application_form_page.dart';
import 'application_review_page.dart';
import '../../loans/pages/loan_products_page.dart';

class ApplicationsPage extends StatefulWidget {
  const ApplicationsPage({super.key});

  @override
  State<ApplicationsPage> createState() => _ApplicationsPageState();
}

class _ApplicationsPageState extends State<ApplicationsPage> {
  final _controller = HomeController.ensure();
  final _search = TextEditingController();
  var _query = '';
  ApplicationStatus? _status;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final search = _query.trim().toLowerCase();
    final items = _controller.applications.where((app) {
      final customer = _controller.customers.firstWhereOrNull(
        (item) => item.id == app.customerId,
      );
      return (_status == null || app.status == _status) &&
          (search.isEmpty ||
              '${app.reference} ${customer?.fullName ?? ''} ${customer?.phone ?? ''}'
                  .toLowerCase()
                  .contains(search));
    }).toList();
    return AsyncBody(
      loading: _controller.loading.value && items.isEmpty,
      error: _controller.error.value,
      onRetry: _controller.load,
      child: RefreshIndicator(
        onRefresh: _controller.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
            MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
            MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
            96,
          ),
          children: [
            WorkflowHeader(
              title: 'applications'.tr,
              caption: workflowText('Loans', 'ឥណទាន'),
              subtitle: workflowText(
                '${items.length} records • Review and disbursement workflow',
                '${items.length} កំណត់ត្រា • លំហូរពិនិត្យ និងបញ្ចេញប្រាក់',
              ),
              action: FilledButton.icon(
                onPressed: () async {
                  await Get.toNamed<void>(AppRoutes.applicationForm);
                  _controller.load();
                },
                icon: const Icon(Icons.add),
                label: Text('new_application'.tr),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 360,
                  child: TextField(
                    controller: _search,
                    onChanged: (value) => setState(() => _query = value),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(
                        Icons.search,
                        color: AppColors.muted,
                      ),
                      hintText: 'search'.tr,
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: workflowText(
                                'Clear search',
                                'សម្អាតការស្វែងរក',
                              ),
                              onPressed: () {
                                _search.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.close),
                            ),
                    ),
                  ),
                ),
                WorkflowButton(
                  workflowText('Loan products', 'ផលិតផលឥណទាន'),
                  onPressed: () => Get.to<void>(() => const LoanProductsPage()),
                ),
                if (_controller.auth.currentUser.value?.role ==
                    StaffRole.manager)
                  WorkflowButton(
                    workflowText('Approval review', 'អនុម័តពាក្យស្នើសុំ'),
                    onPressed: () => _controller.selectedTab.value = 5,
                  ),
                SizedBox(
                  width: 280,
                  child: DropdownButtonFormField<ApplicationStatus?>(
                    initialValue: _status,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: workflowText('Status', 'ស្ថានភាព'),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: null,
                        child: Text(
                          workflowText('All statuses', 'គ្រប់ស្ថានភាព'),
                        ),
                      ),
                      ...ApplicationStatus.values.map(
                        (item) => DropdownMenuItem(
                          value: item,
                          child: Text(
                            applicationStatusText(item),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) => setState(() => _status = value),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(48),
                child: Center(child: Text('empty'.tr)),
              ),
            ...items.map((app) => _card(context, app)),
          ],
        ),
      ),
    );
  });

  Widget _card(BuildContext context, LoanApplicationEntity app) {
    final customer = _controller.customers.firstWhereOrNull(
      (item) => item.id == app.customerId,
    );
    final product = _controller.products.firstWhereOrNull(
      (item) => item.id == app.productId,
    );
    final loan = _controller.loanForApplication(app.id);
    final rate =
        loan?.periodicRatePercent ??
        app.periodicRatePercent ??
        product?.periodicRatePercent;
    final currentUser = AuthService.instance.currentUser.value;
    final isManager = currentUser?.role == StaffRole.manager;
    final canPdf = canGenerateApplicationPdf(
      user: currentUser,
      status: app.status,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          leading: customer == null
              ? const Icon(Icons.article_outlined)
              : CustomerPortrait(customer, size: 40),
          title: Text(
            customer?.fullName ?? app.reference,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${app.reference} · ${explicitMoney(app.requestedPrincipal, app.currency)}',
                style: const TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 4),
              StatusChip(
                applicationStatusText(app.status),
                color: _color(app.status),
              ),
            ],
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${product?.name ?? ''}\n'
                    '${'loan_installment_count'.trParams({'count': '${app.term}'})} · ${product?.frequency.label ?? ''}\n'
                    '${workflowText('Created', 'បង្កើតនៅ')} ${DateFormat.yMMMd().format(app.createdAt)}',
                  ),
                ),
              ],
            ),
            if (rate != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'interest_rate_value'.trParams({
                    'rate': PeriodicInterestRate.format(rate),
                  }),
                ),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (customer != null &&
                    app.officerId == _controller.auth.currentUser.value?.id &&
                    app.currency == LoanCurrency.khr &&
                    (app.status == ApplicationStatus.draft ||
                        app.status == ApplicationStatus.changesRequested))
                  OutlinedButton.icon(
                    onPressed: () => Get.to<void>(
                      () => ApplicationFormPage(
                        existingCustomer: customer,
                        guided: true,
                        draft: app,
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined),
                    label: Text(
                      workflowText('Continue application', 'បន្តពាក្យព្រាង'),
                    ),
                  ),
                if (isManager &&
                    (app.status == ApplicationStatus.submitted ||
                        app.status == ApplicationStatus.underReview)) ...[
                  FilledButton.icon(
                    onPressed: () => _controller.selectedTab.value = 5,
                    icon: const Icon(Icons.check),
                    label: Text(
                      workflowText('Open review queue', 'បើកបញ្ជីពិនិត្យ'),
                    ),
                  ),
                ],
                if (isManager &&
                    app.status == ApplicationStatus.approved &&
                    loan == null)
                  FilledButton.icon(
                    onPressed: () =>
                        Get.to<void>(() => DisbursementPage(application: app)),
                    icon: const Icon(Icons.account_balance_wallet),
                    label: Text(
                      workflowText(
                        'Record disbursement',
                        'កត់ត្រាបញ្ចេញប្រាក់',
                      ),
                    ),
                  ),
                if (app.status == ApplicationStatus.rejected ||
                    app.status == ApplicationStatus.changesRequested)
                  OutlinedButton(
                    onPressed: () => Get.to<void>(
                      () => ApplicationDecisionPage(application: app),
                    ),
                    child: Text(
                      workflowText('View decision', 'មើលសេចក្តីសម្រេច'),
                    ),
                  ),
                if (customer != null && currentUser != null)
                  OutlinedButton.icon(
                    onPressed: () => openSavedApplicationPdf(
                      context,
                      repository: _controller.repository,
                      user: currentUser,
                      application: app,
                      customer: customer,
                      product: product,
                    ),
                    icon: const Icon(Icons.description_outlined),
                    label: Text('view_application_form'.tr),
                  ),
                if (loan != null && canPdf)
                  OutlinedButton.icon(
                    onPressed: () => Get.toNamed<void>(
                      AppRoutes.loanDetail,
                      arguments: loan,
                    ),
                    icon: const Icon(Icons.calendar_month),
                    label: Text('schedule_pdf'.tr),
                  ),
              ],
            ),
            if (!canPdf) ...[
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
      ),
    );
  }

  Color _color(ApplicationStatus status) => switch (status) {
    ApplicationStatus.approved => AppColors.success,
    ApplicationStatus.rejected => AppColors.danger,
    ApplicationStatus.submitted ||
    ApplicationStatus.underReview ||
    ApplicationStatus.changesRequested => AppColors.warning,
    _ => AppColors.muted,
  };
}
