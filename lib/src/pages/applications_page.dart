import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controllers/home_controller.dart';
import '../models/entities.dart';
import '../routes/app_routes.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/workflow.dart';
import 'application_form_page.dart';
import 'application_review_page.dart';
import 'loan_products_page.dart';

class ApplicationsPage extends GetView<HomeController> {
  const ApplicationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final query = ''.obs;
    final status = Rxn<ApplicationStatus>();
    return Obx(() {
      final items = controller.applications.where((app) {
        final customer = controller.customers.firstWhereOrNull(
          (item) => item.id == app.customerId,
        );
        return (status.value == null || app.status == status.value) &&
            (query.value.isEmpty ||
                '${app.reference} ${customer?.fullName ?? ''} ${customer?.phone ?? ''}'
                    .toLowerCase()
                    .contains(query.value.toLowerCase()));
      }).toList();
      return AsyncBody(
        loading: controller.loading.value && items.isEmpty,
        error: controller.error.value,
        onRetry: controller.load,
        child: RefreshIndicator(
          onRefresh: controller.load,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
              MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
              MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
              96,
            ),
            children: [
              WorkflowHeader(
                title: 'applications'.tr,
                caption: 'Loans',
                subtitle:
                    '${items.length} records • Review and disbursement workflow',
                action: FilledButton.icon(
                  onPressed: () async {
                    await Get.toNamed(AppRoutes.applicationForm);
                    controller.load();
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
                      onChanged: (value) => query.value = value,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(
                          Icons.search,
                          color: AppColors.muted,
                        ),
                        hintText: 'search'.tr,
                      ),
                    ),
                  ),
                  WorkflowButton(
                    workflowText('Loan products', 'ផលិតផលឥណទាន'),
                    onPressed: () =>
                        Get.to<void>(() => const LoanProductsPage()),
                  ),
                  if (controller.auth.currentUser.value?.role ==
                      StaffRole.manager)
                    WorkflowButton(
                      workflowText('Approval review', 'អនុម័តពាក្យស្នើសុំ'),
                      onPressed: () => controller.selectedTab.value = 5,
                    ),
                  SizedBox(
                    width: 280,
                    child: DropdownButtonFormField<ApplicationStatus?>(
                      initialValue: status.value,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('All statuses'),
                        ),
                        ...ApplicationStatus.values.map(
                          (item) => DropdownMenuItem(
                            value: item,
                            child: Text(applicationStatusText(item), overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ],
                      onChanged: (value) => status.value = value,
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
  }

  Widget _card(BuildContext context, LoanApplicationEntity app) {
    final customer = controller.customers.firstWhereOrNull(
      (item) => item.id == app.customerId,
    );
    final product = controller.products.firstWhereOrNull(
      (item) => item.id == app.productId,
    );
    final loan = controller.loanForApplication(app.id);
    final rate =
        loan?.periodicRatePercent ??
        app.periodicRatePercent ??
        product?.periodicRatePercent;
    final isManager =
        AuthService.instance.currentUser.value?.role == StaffRole.manager;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          leading: customer == null || isManager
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
                    '${product?.name ?? ''}\n${app.term} installments · ${product?.frequency.label ?? ''}\nCreated ${DateFormat.yMMMd().format(app.createdAt)}',
                  ),
                ),
              ],
            ),
            if (rate != null)
              Text(
                'interest_rate_value'.trParams({
                  'rate': PeriodicInterestRate.format(rate),
                }),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (customer != null &&
                    app.officerId == controller.auth.currentUser.value?.id &&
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
                    onPressed: () => controller.selectedTab.value = 5,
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
                    label: const Text('Record disbursement'),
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
                if (loan != null)
                  OutlinedButton.icon(
                    onPressed: () =>
                        Get.toNamed(AppRoutes.loanDetail, arguments: loan),
                    icon: const Icon(Icons.calendar_month),
                    label: Text('schedule_pdf'.tr),
                  ),
              ],
            ),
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
