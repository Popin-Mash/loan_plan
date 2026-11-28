import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../routes/app_routes.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class CustomersPage extends GetView<HomeController> {
  const CustomersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final query = ''.obs;
    final colors = Theme.of(context).colorScheme;
    return Obx(() {
      final search = query.value.trim().toLowerCase();
      final customers = controller.customers
          .where(
            (item) =>
                '${item.fullName} ${item.phone}'.toLowerCase().contains(search),
          )
          .toList();
      final today = DateTime.now();
      final staff = controller.auth.currentUser.value;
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
                                  CustomerPortrait(customer, size: 48),
                                  const SizedBox(width: 8),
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
