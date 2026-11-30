import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../models/entities.dart';
import '../routes/app_routes.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/workflow.dart';

class CustomersPage extends GetView<HomeController> {
  const CustomersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final query = ''.obs;
    final ascending = true.obs;
    final page = 0.obs;
    final colors = Theme.of(context).colorScheme;
    return Obx(() {
      final search = query.value.trim().toLowerCase();
      final customers = controller.customers
          .where(
            (item) => '${item.fullName} ${item.phone} ${item.id}'
                .toLowerCase()
                .contains(search),
          )
          .toList();
      final today = DateTime.now();
      final staff = controller.auth.currentUser.value;
      final desktop = workflowDesktop(context);
      final manager = staff?.role == StaffRole.manager;
      final summaries = <String, (String, Color)>{};
      for (final loan in controller.loans) {
        final overdue = loan.installments
            .where((item) => !item.isPaid && item.daysLate(today) > 0)
            .fold<double>(0, (total, item) => total + item.balance);
        if (overdue > 0 && summaries[loan.customerId]?.$2 != colors.error) {
          summaries[loan.customerId] = (
            '${explicitMoney(overdue, loan.currency)} • ${'overdue'.tr}',
            colors.error,
          );
        } else {
          summaries.putIfAbsent(
            loan.customerId,
            () => (
              '${explicitMoney(loan.outstandingPrincipal, loan.currency)} • '
                  '${(loan.isSettled ? 'loan_settled' : 'loan_open').tr}',
              AppColors.teal,
            ),
          );
        }
      }
      for (final app in controller.applications) {
        summaries.putIfAbsent(
          app.customerId,
          () => (
            '${explicitMoney(app.requestedPrincipal, app.currency)} • '
                '${applicationStatusText(app.status)}',
            AppColors.teal,
          ),
        );
      }
      void open(CustomerEntity customer) =>
          Get.toNamed<void>(AppRoutes.customerLoanHistory, arguments: customer);
      final sorted = customers.toList()
        ..sort(
          (a, b) => ascending.value
              ? a.fullName.compareTo(b.fullName)
              : b.fullName.compareTo(a.fullName),
        );
      final pageCount = (sorted.length / 5).ceil();
      final currentPage = page.value.clamp(
        0,
        pageCount > 0 ? pageCount - 1 : 0,
      );
      final visible = sorted.skip(currentPage * 5).take(5).toList();
      final selected = visible.firstOrNull;
      if (desktop)
        return AsyncBody(
          loading: controller.loading.value && controller.customers.isEmpty,
          error: controller.error.value,
          onRetry: controller.load,
          child: RefreshIndicator(
            onRefresh: controller.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
              children: [
                WorkflowHeader(title: 'customers'.tr, caption: 'Customers'),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: (MediaQuery.sizeOf(context).width - 504)
                          .clamp(260, 760)
                          .toDouble(),
                      child: TextField(
                        onChanged: (value) {
                          query.value = value;
                          page.value = 0;
                        },
                        decoration: InputDecoration(
                          labelText: workflowText(
                            'Search customers',
                            'ស្វែងរកអតិថិជន',
                          ),
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          hintText: workflowText(
                            'Search by name or customer ID…',
                            'ស្វែងរកតាមឈ្មោះ ឬលេខសម្គាល់…',
                          ),
                        ),
                      ),
                    ),
                    WorkflowButton(
                      '${'add_borrower'.tr} +',
                      primary: true,
                      onPressed: () =>
                          Get.toNamed<void>(AppRoutes.borrowerForm),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                if (manager) ...[
                  WorkflowPanel(
                    color: AppColors.tealBackground,
                    padding: 16,
                    child: Text(
                      workflowText(
                        '▫ Manager view • phone numbers are masked, and portraits and precise locations are protected.',
                        '▫ Manager view • លេខទូរស័ព្ទត្រូវបានលាក់។ រូបថត និងទីតាំងពិតត្រូវបានការពារ។',
                      ),
                      style: const TextStyle(
                        color: AppColors.teal,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
                WorkflowPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      WorkflowTable(
                        headers: [
                          '${'customers'.tr} ${ascending.value ? '↑' : '↓'}',
                          workflowText('Customer ID', 'លេខសម្គាល់'),
                          'application_phone'.tr,
                          workflowText('Active loans', 'ឥណទានសកម្ម'),
                          workflowText('Status', 'ស្ថានភាព'),
                        ],
                        rows: [
                          for (final customer in visible)
                            [
                              customer.fullName,
                              customer.id,
                              portfolioPhone(customer, staff),
                              '${controller.loans.where((loan) => loan.customerId == customer.id && !loan.isSettled).length}',
                              summaries[customer.id]?.$1 ??
                                  workflowText(
                                    'No active loans',
                                    'គ្មានឥណទានសកម្ម',
                                  ),
                            ],
                        ],
                        onSort: () {
                          ascending.toggle();
                          page.value = 0;
                        },
                        onSelect: (index) => open(visible[index]),
                      ),
                      if (selected != null) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: 180,
                          child: TextButton(
                            onPressed: () => open(selected),
                            child: Text(
                              '${workflowText('Open', 'បើក')} ${selected.fullName} →',
                            ),
                          ),
                        ),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Showing ${currentPage * 5 + 1}–${currentPage * 5 + visible.length} of ${sorted.length} customers',
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 13,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Previous page',
                              icon: const Icon(Icons.chevron_left),
                              onPressed: currentPage == 0
                                  ? null
                                  : () => page.value = currentPage - 1,
                            ),
                            Text('${currentPage + 1} / $pageCount'),
                            IconButton(
                              tooltip: 'Next page',
                              icon: const Icon(Icons.chevron_right),
                              onPressed: currentPage + 1 >= pageCount
                                  ? null
                                  : () => page.value = currentPage + 1,
                            ),
                          ],
                        ),
                      ] else
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text('empty'.tr),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      return AsyncBody(
        loading: controller.loading.value && controller.customers.isEmpty,
        error: controller.error.value,
        onRetry: controller.load,
        child: RefreshIndicator(
          onRefresh: controller.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
              MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
              MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
              96,
            ),
            children: [
              PageHeading(
                title: 'customers'.tr,
                subtitle: staff?.name ?? 'staff'.tr,
              ),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: TextField(
                  onChanged: (value) => query.value = value,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(
                      Icons.search,
                      color: AppColors.muted,
                    ),
                    labelText: 'search'.tr,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${customers.length} ${'customers'.tr}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              if (customers.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text('empty'.tr)),
                ),
              for (final customer in customers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Get.toNamed<void>(
                          AppRoutes.customerLoanHistory,
                          arguments: customer,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  if (!manager) ...[
                                    CustomerPortrait(customer, size: 48),
                                    const SizedBox(width: 8),
                                  ],
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          customer.fullName,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleMedium,
                                        ),
                                        Text(
                                          portfolioPhone(customer, staff),
                                          style: const TextStyle(
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              if (summaries[customer.id] case final summary?)
                                Text(
                                  summary.$1,
                                  style: TextStyle(
                                    color: summary.$2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Align(
                                alignment: Alignment.center,
                                child: TextButton.icon(
                                  onPressed: () => Get.toNamed<void>(
                                    AppRoutes.customerLoanHistory,
                                    arguments: customer,
                                  ),
                                  iconAlignment: IconAlignment.end,
                                  icon: const Icon(
                                    Icons.arrow_forward,
                                    size: 18,
                                  ),
                                  label: Text('view_history'.tr),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              FilledButton.icon(
                onPressed: () => Get.toNamed<void>(AppRoutes.borrowerForm),
                icon: const Icon(Icons.add),
                label: Text('add_borrower'.tr),
              ),
            ],
          ),
        ),
      );
    });
  }
}
