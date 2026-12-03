import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controllers/home_controller.dart';
import '../../../models/entities.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/workflow.dart';
import 'payment_workflow_page.dart';

typedef _Entry = (LoanEntity, LoanInstallmentEntity, CustomerEntity);

class CollectionsPage extends StatefulWidget {
  const CollectionsPage({super.key});

  @override
  State<CollectionsPage> createState() => _CollectionsPageState();
}

class _CollectionsPageState extends State<CollectionsPage> {
  final _home = HomeController.ensure();
  final _search = TextEditingController();
  int _tab = 1;
  String? _selectedId;
  bool _descending = false;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }
  static const _labels = ['due_today', 'overdue', 'paid_today'];
  static const _captions = [
    'Due today collections',
    'Overdue collections',
    'Paid collections',
  ];

  void _selectTab(int tab) => setState(() {
    _tab = tab;
    _selectedId = null;
  });

  @override
  Widget build(BuildContext context) => Obx(() {
    final today = DateUtils.dateOnly(DateTime.now());
    final staff = _home.auth.currentUser.value;
    final customers = {
      for (final customer in _home.customers) customer.id: customer,
    };
    final entries = List.generate(3, (_) => <_Entry>[]);
    final query = _query.toLowerCase();
    for (final loan in _home.loans) {
      final customer = customers[loan.customerId];
      if (customer == null ||
          !'${customer.fullName} ${loan.reference} ${portfolioPhone(customer, staff)}'
              .toLowerCase()
              .contains(query)) {
        continue;
      }
      for (final item in loan.installments) {
        final due = DateUtils.dateOnly(item.dueDate);
        final tab = item.isPaid
            ? (DateUtils.isSameDay(item.fullyPaidAt, today) ? 2 : null)
            : due.isBefore(today)
            ? 1
            : (due == today ? 0 : null);
        if (tab != null) entries[tab].add((loan, item, customer));
      }
    }
    for (final group in entries) {
      group.sort(
        (a, b) => _descending
            ? b.$3.fullName.compareTo(a.$3.fullName)
            : a.$2.dueDate.compareTo(b.$2.dueDate),
      );
    }
    final items = entries[_tab];
    final selected =
        items.firstWhereOrNull((entry) => entry.$2.id == _selectedId) ??
        items.firstOrNull;
    final wide = workflowDesktop(context);
    return AsyncBody(
      loading: _home.loading.value && _home.loans.isEmpty,
      error: _home.error.value,
      onRetry: _home.load,
      child: RefreshIndicator(
        onRefresh: _home.load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(wide ? 32 : 16, 16, wide ? 32 : 16, 32),
          children: [
            WorkflowHeader(title: 'collections'.tr, caption: _captions[_tab]),
            const SizedBox(height: 16),
            TextField(
              controller: _search,
              onChanged: (value) => setState(() => _query = value.trim()),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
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
            const SizedBox(height: 16),
            if (wide)
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  for (final (index, label) in _labels.indexed)
                    WorkflowButton(
                      '${label.tr} (${entries[index].length})',
                      primary: _tab == index,
                      onPressed: () => _selectTab(index),
                    ),
                ],
              )
            else
              WorkflowPanel(
                padding: 8,
                child: WorkflowColumns(
                  breakpoint: 540,
                  children: [
                    for (final (index, label) in _labels.indexed)
                      WorkflowButton(
                        '${label.tr} (${entries[index].length})',
                        primary: _tab == index,
                        onPressed: () => _selectTab(index),
                        width: 0,
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            if (items.isEmpty)
              _empty(context)
            else ...[
              _total(context, items, wide),
              const SizedBox(height: 24),
              if (wide)
                WorkflowColumns(
                  weights: const [64, 36],
                  children: [
                    WorkflowPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _labels[_tab].tr,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          WorkflowTable(
                            minimumWidth: 520,
                            rowHeight: 48,
                            headers: [
                              '${'customers'.tr} ${_descending ? '↓' : '↕'}',
                              'application_phone'.tr,
                              'scheduled_amount'.tr,
                              'collected_amount'.tr,
                              'remaining_amount'.tr,
                              workflowText('Days late', 'យឺត'),
                            ],
                            rows: [
                              for (final (loan, item, customer) in items)
                                [
                                  customer.fullName,
                                  portfolioPhone(customer, staff),
                                  explicitMoney(item.totalDue, loan.currency),
                                  explicitMoney(item.paid, loan.currency),
                                  explicitMoney(item.balance, loan.currency),
                                  '${item.daysLate(today)} days',
                                ],
                            ],
                            selectedIndex: items.indexOf(selected!),
                            onSelect: (index) => setState(
                              () => _selectedId = items[index].$2.id,
                            ),
                            onSort: () =>
                                setState(() => _descending = !_descending),
                          ),
                        ],
                      ),
                    ),
                    _details(context, selected, staff, today, wide: true),
                  ],
                )
              else
                for (final entry in items) ...[
                  _details(context, entry, staff, today, wide: false),
                  const SizedBox(height: 12),
                ],
            ],
          ],
        ),
      ),
    );
  });

  Widget _empty(BuildContext context) => WorkflowPanel(
    padding: 32,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _tab == 2
              ? workflowText(
                  'No paid installments',
                  'មិនមានការបង់ពេញក្នុងតម្រងនេះ',
                )
              : 'empty'.tr,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(color: AppColors.teal),
        ),
        if (_tab == 2) ...[
          const SizedBox(height: 12),
          Text(
            workflowText(
              'No fully paid installments match the selected date. Partial payments remain in Due Today or Overdue until fully paid.',
              'មិនមានការបង់ប្រាក់ពេញនៅថ្ងៃដែលបានជ្រើសរើស។ ការបង់មួយផ្នែកនៅតែមានក្នុងបញ្ជីរហូតដល់បង់ពេញ។',
            ),
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          WorkflowButton(
            'overdue'.tr,
            primary: true,
            onPressed: () => _selectTab(1),
          ),
        ],
      ],
    ),
  );

  Widget _total(BuildContext context, List<_Entry> items, bool wide) {
    final totals = <LoanCurrency, double>{};
    for (final (loan, item, _) in items) {
      totals.update(
        loan.currency,
        (value) => value + (_tab == 2 ? item.paid : item.balance),
        ifAbsent: () => _tab == 2 ? item.paid : item.balance,
      );
    }
    final color = wide
        ? (_tab == 1 ? AppColors.danger : AppColors.teal)
        : Colors.white;
    return WorkflowPanel(
      color: wide
          ? (_tab == 1 ? AppColors.dangerBackground : AppColors.tealBackground)
          : AppColors.navy,
      child: Wrap(
        spacing: 20,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(
            '${_labels[_tab].tr} • ${explicitMoney(totals[LoanCurrency.khr] ?? 0, LoanCurrency.khr)}',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(color: color),
          ),
          Text(
            '${explicitMoney(totals[LoanCurrency.usd] ?? 0, LoanCurrency.usd)} • ${items.length} installments',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }

  Widget _details(
    BuildContext context,
    _Entry entry,
    StaffUserEntity? staff,
    DateTime today, {
    required bool wide,
  }) {
    final (loan, item, customer) = entry;
    final days = item.daysLate(today);
    final late = !item.isPaid && days > 0;
    String amount(double value) => explicitMoney(value, loan.currency);
    final oldestOpen = loan.installments.firstWhereOrNull(
      (candidate) => !candidate.isPaid,
    );
    final canPay = !item.isPaid && oldestOpen?.id == item.id;
    final heading = Theme.of(context).textTheme.titleLarge;
    return WorkflowPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!wide) ...[
            CustomerPortrait(customer, size: 64),
            const SizedBox(height: 8),
          ],
          Text(customer.fullName, style: heading?.copyWith(fontSize: 26)),
          const SizedBox(height: 10),
          Text(
            '${loan.reference} • ${portfolioPhone(customer, staff)}',
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              if (item.paid > 0 && !item.isPaid)
                const StatusChip('Partially Paid', color: AppColors.warning),
              StatusChip(
                late ? 'overdue'.tr : _labels[_tab].tr,
                color: late ? AppColors.danger : AppColors.teal,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Installment ${item.number.toString().padLeft(2, '0')} • ${workflowDate(item.dueDate)}',
          ),
          Text(
            '${workflowText('Principal', 'ប្រាក់ដើម')} ${amount(item.principalDue)}',
          ),
          Text(
            '${workflowText('Interest', 'ការប្រាក់')} ${amount(item.interestDue)}',
          ),
          Text('${'scheduled_amount'.tr} ${amount(item.totalDue)}'),
          Text('${'collected_amount'.tr} ${amount(item.paid)}'),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: WorkflowPanel(
              color: late ? AppColors.dangerBackground : AppColors.canvas,
              padding: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('remaining_amount'.tr),
                  const SizedBox(height: 8),
                  Text(
                    amount(item.balance),
                    style: heading?.copyWith(
                      color: late ? AppColors.danger : AppColors.ink,
                    ),
                  ),
                  if (late)
                    Text(
                      'days_overdue'.trParams({'count': '$days'}),
                      style: const TextStyle(color: AppColors.danger),
                    ),
                ],
              ),
            ),
          ),
          if (!item.isPaid) ...[
            const SizedBox(height: 12),
            WorkflowButton(
              '${'record_payment'.tr} →',
              primary: true,
              onPressed: () {
                final target = oldestOpen;
                if (target != null) {
                  Get.to<void>(
                    () => PaymentWorkflowPage(
                      loan: loan,
                      customer: customer,
                      installment: target,
                    ),
                  );
                }
              },
            ),
            if (!canPay)
              const Text(
                'Payments apply to the oldest unpaid installment first.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
          ],
        ],
      ),
    );
  }
}
