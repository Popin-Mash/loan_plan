import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controllers/home_controller.dart';
import '../models/entities.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class CollectionsPage extends GetView<HomeController> {
  const CollectionsPage({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    initialIndex: 1,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
            MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
            MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
            16,
          ),
          child: Obx(
            () => PageHeading(
              title: 'collections'.tr,
              subtitle: controller.auth.currentUser.value?.name ?? 'staff'.tr,
            ),
          ),
        ),
        Container(
          margin: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
          ),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const _CollectionTabs(),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Obx(() {
            final now = DateTime.now();
            final entries = <(LoanEntity, LoanInstallmentEntity)>[
              for (final loan in controller.loans)
                for (final installment in loan.installments)
                  (loan, installment),
            ];
            final due = entries
                .where(
                  (e) =>
                      e.$2.stateOn(now) == InstallmentState.dueToday ||
                      (e.$2.stateOn(now) == InstallmentState.partial &&
                          _sameDay(e.$2.dueDate, now)),
                )
                .toList();
            final overdue = entries
                .where(
                  (e) =>
                      (e.$2.stateOn(now) == InstallmentState.overdue ||
                          e.$2.stateOn(now) == InstallmentState.partial) &&
                      e.$2.dueDate.isBefore(
                        DateTime(now.year, now.month, now.day),
                      ),
                )
                .toList();
            final paid = entries
                .where(
                  (e) =>
                      e.$2.fullyPaidAt != null &&
                      _sameDay(e.$2.fullyPaidAt!, now),
                )
                .toList();
            overdue.sort((a, b) => a.$2.dueDate.compareTo(b.$2.dueDate));
            final customers = {
              for (final item in controller.customers) item.id: item,
            };
            final staff = controller.auth.currentUser.value;
            return AsyncBody(
              loading: controller.loading.value && entries.isEmpty,
              error: controller.error.value,
              onRetry: controller.load,
              child: TabBarView(
                children: [
                  _list(context, due, customers, staff, now, 'due_today'),
                  _list(context, overdue, customers, staff, now, 'overdue'),
                  _list(context, paid, customers, staff, now, 'paid_today'),
                ],
              ),
            );
          }),
        ),
      ],
    ),
  );

  Widget _list(
    BuildContext context,
    List<(LoanEntity, LoanInstallmentEntity)> items,
    Map<String, CustomerEntity> customers,
    StaffUserEntity? staff,
    DateTime now,
    String section,
  ) {
    final totals = <LoanCurrency, double>{};
    for (final (loan, item) in items) {
      final amount = section == 'paid_today' ? item.paid : item.balance;
      totals.update(
        loan.currency,
        (total) => total + amount,
        ifAbsent: () => amount,
      );
    }
    return RefreshIndicator(
      onRefresh: controller.load,
      child: ListView(
        key: PageStorageKey(section),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
          16,
          MediaQuery.sizeOf(context).width >= 680 ? 32 : 16,
          96,
        ),
        children: [
          if (totals.isNotEmpty)
            Card(
              color: AppColors.navy,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${section.tr} • ${DateFormat.yMMMd().format(now)}',
                      style: const TextStyle(color: Colors.white),
                    ),
                    for (final currency in [LoanCurrency.khr, LoanCurrency.usd])
                      if (totals[currency] case final total?)
                        Text(
                          explicitMoney(total, currency),
                          style: Theme.of(
                            context,
                          ).textTheme.titleLarge?.copyWith(color: Colors.white),
                        ),
                  ],
                ),
              ),
            ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(48),
              child: Center(child: Text('empty'.tr)),
            ),
          ...items.map((entry) {
            final loan = entry.$1,
                item = entry.$2,
                customer = customers[loan.customerId];
            final daysLate = item.daysLate(now);
            return Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (customer != null) ...[
                        CustomerPortrait(customer, size: 56),
                        const SizedBox(height: 8),
                        Text(
                          customer.fullName,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          portfolioPhone(customer, staff),
                          style: const TextStyle(color: AppColors.teal),
                        ),
                        const SizedBox(height: 8),
                      ],
                      StatusChip(
                        daysLate > 0 && !item.isPaid
                            ? 'days_overdue'.trParams({'count': '$daysLate'})
                            : section.tr,
                        color: daysLate > 0 && !item.isPaid
                            ? AppColors.danger
                            : AppColors.teal,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${loan.reference} · #${item.number} · ${DateFormat.yMMMd().format(item.dueDate)}',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${'scheduled_amount'.tr} ${explicitMoney(item.totalDue, loan.currency)}',
                      ),
                      Text(
                        '${'collected_amount'.tr} ${explicitMoney(item.paid, loan.currency)}',
                      ),
                      Text(
                        '${'remaining_amount'.tr} ${explicitMoney(item.balance, loan.currency)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: daysLate > 0 && !item.isPaid
                              ? AppColors.danger
                              : AppColors.ink,
                        ),
                      ),
                      if (!item.isPaid)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () =>
                                  _paymentDialog(context, loan, item.balance),
                              icon: const Icon(Icons.add_card),
                              label: Text('record_payment'.tr),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _paymentDialog(
    BuildContext context,
    LoanEntity loan,
    double suggested,
  ) async {
    final amount = TextEditingController(
      text: suggested.toStringAsFixed(loan.currency.decimals),
    );
    final receipt = TextEditingController(
      text:
          'RCP-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}',
    );
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record collection'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Amount (${loan.currency.code})',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: receipt,
              decoration: const InputDecoration(labelText: 'Receipt reference'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: Get.back, child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final value = double.tryParse(amount.text);
              if (value == null || value <= 0) return;
              Get.back();
              await controller.pay(loan, value, receipt.text.trim());
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _CollectionTabs extends StatelessWidget {
  const _CollectionTabs();

  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    const labels = ['due_today', 'overdue', 'paid_today'];
    final media = MediaQuery.of(context);
    final vertical =
        media.size.width < 680 &&
        media.size.height > 580 &&
        media.textScaler.scale(16) <= 20;
    if (!vertical) {
      return TabBar(
        isScrollable: media.textScaler.scale(16) > 20,
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: AppColors.teal,
          borderRadius: BorderRadius.circular(8),
        ),
        labelColor: Colors.white,
        unselectedLabelColor: AppColors.ink,
        tabs: [for (final label in labels) Tab(text: label.tr)],
      );
    }
    return ListenableBuilder(
      listenable: tabs,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, label) in labels.indexed)
            Semantics(
              selected: tabs.index == index,
              child: tabs.index == index
                  ? FilledButton(
                      onPressed: () => tabs.animateTo(index),
                      child: Text(label.tr),
                    )
                  : TextButton(
                      onPressed: () => tabs.animateTo(index),
                      child: Text(label.tr),
                    ),
            ),
        ],
      ),
    );
  }
}
