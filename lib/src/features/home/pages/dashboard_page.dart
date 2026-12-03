import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../../controllers/home_controller.dart';
import '../../../models/entities.dart';
import '../../../routes/app_routes.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/workflow.dart';

class DashboardPage extends GetView<HomeController> {
  const DashboardPage({super.key});

  @override
  HomeController get controller => HomeController.ensure();

  Future<void> _refresh() async {
    if (!controller.loading.value) await controller.load();
  }

  Future<void> _selectPeriod(BuildContext context) async {
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 20;
    final range = await showDateRangePicker(
      context: context,
      initialEntryMode: largeText
          ? DatePickerEntryMode.inputOnly
          : DatePickerEntryMode.calendar,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035, 12, 31),
      initialDateRange: DateTimeRange(
        start: controller.startDate.value,
        end: controller.endDate.value,
      ),
      helpText: 'report_period'.tr,
      fieldStartLabelText: 'period_start'.tr,
      fieldEndLabelText: 'period_end'.tr,
    );
    if (range == null || !context.mounted) return;
    controller.setPeriod(range.start, range.end);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = workflowDesktop(context);
        final tablet = !wide && constraints.maxWidth >= 680;
        final mobile = !wide && !tablet;
        final gutter = wide
            ? 32.0
            : mobile
            ? 12.0
            : 16.0;
        final outerMargin = ((constraints.maxWidth - 1360) / 2).clamp(
          0.0,
          double.infinity,
        );
        return Obx(() {
          final busy = controller.loading.value;
          final error = controller.error.value;
          final staff = controller.auth.currentUser.value?.name ?? 'staff'.tr;
          final frequency = controller.frequencyFilter.value;
          final dateFormat = MaterialLocalizations.of(context);
          final from = controller.startDate.value;
          final through = controller.endDate.value;
          final start = dateFormat.formatShortDate(from);
          final end = dateFormat.formatShortDate(through);
          final totals = controller.totals;
          const currencies = [LoanCurrency.khr, LoanCurrency.usd];
          final counts = <RepaymentFrequency, int>{};
          final overdue = <(LoanEntity, LoanInstallmentEntity)>[];
          final today = DateUtils.dateOnly(DateTime.now());
          for (final loan in controller.loans) {
            counts.update(
              loan.frequency,
              (count) => count + 1,
              ifAbsent: () => 1,
            );
            for (final item in loan.installments) {
              if (item.balance > 0 &&
                  DateUtils.dateOnly(item.dueDate).isBefore(today)) {
                overdue.add((loan, item));
              }
            }
          }
          overdue.sort((a, b) => a.$2.dueDate.compareTo(b.$2.dueDate));
          final firstOverdue = overdue.firstOrNull;
          final borrower = controller.customers.firstWhereOrNull(
            (item) => item.id == firstOverdue?.$1.customerId,
          );
          const chartCurrency = LoanCurrency.khr;
          final chart = _collectionTrend(
            from,
            through,
            chartCurrency,
            controller.loans.where(
              (loan) =>
                  loan.currency == chartCurrency &&
                  (frequency == null || loan.frequency == frequency),
            ),
            controller.payments,
          );
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              key: const PageStorageKey('dashboard-scroll'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.symmetric(
                horizontal: gutter + outerMargin,
                vertical: mobile ? 12 : 16,
              ),
              children: [
                if (wide || tablet)
                  WorkflowHeader(
                    title: 'dashboard'.tr,
                    caption: workflowText('Dashboard', 'ផ្ទាំងសង្ខេប'),
                    subtitle: '${'dashboard'.tr} • ${workflowDate(through)}',
                    action: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip:
                              (error == null ? 'refresh_dashboard' : 'retry')
                                  .tr,
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh),
                        ),
                        const SizedBox(width: 8),
                        WorkflowButton(
                          '${'new_application'.tr} +',
                          primary: true,
                          onPressed: () =>
                              Get.toNamed<void>(AppRoutes.borrowerForm),
                        ),
                      ],
                    ),
                  )
                else
                  _MobileWelcome(
                    name: staff,
                    overdue: overdue.length,
                    onRefresh: _refresh,
                    onRegister: () => Get.toNamed<void>(AppRoutes.borrowerForm),
                  ),
                SizedBox(height: mobile ? 10 : 16),
                if (busy || error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Semantics(
                          liveRegion: true,
                          child: Text(error ?? 'loading_dashboard'.tr),
                        ),
                        if (error != null)
                          OutlinedButton.icon(
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh, size: 18),
                            label: Text('retry'.tr),
                          ),
                      ],
                    ),
                  ),
                if (error == null && (!busy || counts.isNotEmpty)) ...[
                  if (wide)
                    WorkflowColumns(
                      breakpoint: 700,
                      children: [
                        _DesktopFilter(
                          'report_period'.tr,
                          '$start – $end',
                          hasMenu: true,
                          onTap: () => _selectPeriod(context),
                        ),
                        _DesktopFilter('currency'.tr, 'KHR · Cambodian riel'),
                        _DesktopFilter(
                          workflowText('Staff', 'មន្ត្រីឥណទាន'),
                          staff,
                        ),
                        PopupMenuButton<(RepaymentFrequency?,)>(
                          tooltip: 'frequency'.tr,
                          onSelected: (selected) =>
                              controller.frequencyFilter.value = selected.$1,
                          itemBuilder: (_) => [
                            PopupMenuItem<(RepaymentFrequency?,)>(
                              value: const (null,),
                              child: Text('all_frequencies'.tr),
                            ),
                            for (final item in RepaymentFrequency.values)
                              PopupMenuItem<(RepaymentFrequency?,)>(
                                value: (item,),
                                child: Text(item.name.tr),
                              ),
                          ],
                          child: _DesktopFilter(
                            'frequency'.tr,
                            frequency?.name.tr ?? 'all_frequencies'.tr,
                            hasMenu: true,
                          ),
                        ),
                      ],
                    )
                  else if (mobile)
                    _MobileReportFilters(
                      period:
                          '${DateFormat(from.year == through.year ? 'MMM d' : 'MMM d, y').format(from)} – ${DateFormat('MMM d, y').format(through)}',
                      frequency: frequency,
                      onPeriod: () => _selectPeriod(context),
                      onFrequency: (value) =>
                          controller.frequencyFilter.value = value,
                    )
                  else
                    _Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'report_filters'.tr,
                            style: theme.textTheme.titleLarge,
                          ).asHeading(),
                          const SizedBox(height: 16),
                          _DashboardGrid(
                            minItemWidth: 232,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _selectPeriod(context),
                                icon: const Icon(Icons.date_range),
                                label: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text('report_period'.tr),
                                      Text('$start – $end'),
                                    ],
                                  ),
                                ),
                              ),
                              _ReportFilter<RepaymentFrequency>(
                                label: 'frequency'.tr,
                                value: frequency,
                                options: {
                                  null: 'all_frequencies'.tr,
                                  for (final item in RepaymentFrequency.values)
                                    item: item.name.tr,
                                },
                                onChanged: (value) =>
                                    controller.frequencyFilter.value = value,
                              ),
                              const Chip(label: Text('KHR · Cambodian riel')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  SizedBox(
                    height: wide
                        ? 24
                        : mobile
                        ? 10
                        : 16,
                  ),
                  _DashboardGrid(
                    gap: mobile ? 8 : 12,
                    minItemWidth: mobile
                        ? 138
                        : tablet
                        ? 250
                        : 215,
                    maxColumns: 2,
                    children: [
                      _MetricCard(
                        title: 'total_disbursed'.tr,
                        caption: '$start – $end',
                        amounts: totals.disbursed,
                        currencies: currencies,
                        icon: mobile
                            ? Icons.account_balance_wallet_outlined
                            : null,
                        accent: AppColors.navy,
                      ),
                      _MetricCard(
                        title: 'outstanding_principal'.tr,
                        caption: end,
                        amounts: totals.outstanding,
                        currencies: currencies,
                        icon: mobile ? Icons.trending_up : null,
                        accent: AppColors.teal,
                      ),
                      _MetricCard(
                        title: 'collected_on_report_date'.tr,
                        caption: end,
                        amounts: totals.collectedToday,
                        currencies: currencies,
                        icon: mobile ? Icons.check_circle_outline : null,
                        accent: AppColors.success,
                      ),
                      _MetricCard(
                        title: 'overdue_amount'.tr,
                        caption: end,
                        amounts: totals.overdue,
                        currencies: currencies,
                        icon: mobile ? Icons.warning_amber_rounded : null,
                        accent: AppColors.warning,
                        highlighted: mobile,
                      ),
                    ],
                  ),
                  SizedBox(
                    height: wide
                        ? 24
                        : mobile
                        ? 10
                        : 16,
                  ),
                  _TrendCard(
                    trend: chart,
                    currency: chartCurrency,
                    bars: wide,
                    compact: mobile,
                  ),
                  if (!wide && firstOverdue != null && borrower != null) ...[
                    const SizedBox(height: 16),
                    _Panel(
                      color: AppColors.warningBackground,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${workflowText('! Follow up', '! ត្រូវតាមដាន')} • '
                            '${'days_overdue'.trParams({'count': '${firstOverdue.$2.daysLate(today)}'})}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppColors.warning,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${borrower.fullName} • '
                            '${explicitMoney(firstOverdue.$2.balance, firstOverdue.$1.currency)}',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: () => controller.selectedTab.value = 3,
                            child: Text('${'view_collections'.tr} →'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (mobile) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton.icon(
                        onPressed: () => controller.selectedTab.value = 2,
                        icon: const Icon(Icons.person_search_outlined),
                        label: Text(
                          workflowText('Find customer', 'ស្វែងរកអតិថិជន'),
                        ),
                      ),
                    ),
                    if (firstOverdue == null || borrower == null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          onPressed: () => controller.selectedTab.value = 3,
                          icon: const Icon(Icons.payments_outlined),
                          label: Text('view_collections'.tr),
                        ),
                      ),
                  ],
                  if (wide) ...[
                    const SizedBox(height: 24),
                    WorkflowPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                workflowText(
                                  'Overdue installments',
                                  'ការសងហួសកំណត់',
                                ),
                                style: theme.textTheme.titleLarge,
                              ).asHeading(),
                              TextButton(
                                onPressed: () =>
                                    controller.selectedTab.value = 3,
                                child: Text(
                                  workflowText('View all →', 'មើលទាំងអស់ →'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (overdue.isEmpty)
                            Text('empty'.tr)
                          else if (wide)
                            WorkflowTable(
                              headers: [
                                'customers'.tr,
                                'applications'.tr,
                                workflowText('Due date', 'ថ្ងៃកំណត់'),
                                'remaining_amount'.tr,
                                'overdue'.tr,
                              ],
                              rows: [
                                for (final (loan, item) in overdue.take(2))
                                  [
                                    controller.customers
                                            .firstWhereOrNull(
                                              (entry) =>
                                                  entry.id == loan.customerId,
                                            )
                                            ?.fullName ??
                                        loan.customerId,
                                    loan.reference,
                                    workflowDate(item.dueDate),
                                    explicitMoney(item.balance, loan.currency),
                                    'days_overdue'.trParams({
                                      'count': '${item.daysLate(today)}',
                                    }),
                                  ],
                              ],
                            )
                          else
                            for (final (loan, item) in overdue.take(2))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: WorkflowPanel(
                                  color: AppColors.canvas,
                                  child: Text(
                                    '${controller.customers.firstWhereOrNull((entry) => entry.id == loan.customerId)?.fullName ?? loan.reference} • ${explicitMoney(item.balance, loan.currency)}',
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );
        });
      },
    );
  }
}

class _DesktopFilter extends StatelessWidget {
  const _DesktopFilter(
    this.label,
    this.value, {
    this.onTap,
    this.hasMenu = false,
  });
  final String label;
  final String value;
  final VoidCallback? onTap;
  final bool hasMenu;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: AppColors.line),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(value, style: const TextStyle(fontSize: 16)),
                ),
                if (hasMenu)
                  const Icon(
                    Icons.keyboard_arrow_down,
                    size: 18,
                    color: AppColors.muted,
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _MobileWelcome extends StatelessWidget {
  const _MobileWelcome({
    required this.name,
    required this.overdue,
    required this.onRefresh,
    required this.onRegister,
  });

  final String name;
  final int overdue;
  final VoidCallback onRefresh;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF082F5D),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: const Color(0xFF194776),
                  foregroundColor: Colors.white,
                  child: Text(
                    name.trim().characters.firstOrNull?.toUpperCase() ?? '•',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'welcome_staff'.trParams({'name': name}),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.titleMedium?.copyWith(color: Colors.white),
                      ),
                      Text(
                        'overdue_count'.trParams({'count': '$overdue'}),
                        style: theme.bodySmall?.copyWith(
                          color: const Color(0xFFFFDB88),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'refresh_dashboard'.tr,
                  onPressed: onRefresh,
                  icon: const Icon(
                    Icons.refresh,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFF3F6FB),
                foregroundColor: AppColors.navy,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: onRegister,
              icon: const Icon(Icons.person_add_alt_1, size: 18),
              label: Text('add_borrower'.tr, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileReportFilters extends StatelessWidget {
  const _MobileReportFilters({
    required this.period,
    required this.frequency,
    required this.onPeriod,
    required this.onFrequency,
  });

  final String period;
  final RepaymentFrequency? frequency;
  final VoidCallback onPeriod;
  final ValueChanged<RepaymentFrequency?> onFrequency;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact =
          constraints.maxWidth >= 300 &&
          MediaQuery.textScalerOf(context).scale(16) <= 19;
      final date = OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: const BorderSide(color: AppColors.line),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        ),
        onPressed: onPeriod,
        icon: const Icon(Icons.calendar_today_outlined, size: 15),
        label: Semantics(
          label: compact ? 'report_period'.tr : null,
          child: Text(
            compact ? period : '${'report_period'.tr}\n$period',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
        ),
      );
      if (!compact) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Keep the field label separately tappable at larger text sizes.
            OutlinedButton.icon(
              onPressed: onPeriod,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Column(children: [Text('report_period'.tr), Text(period)]),
            ),
            const SizedBox(height: 8),
            _ReportFilter<RepaymentFrequency>(
              label: 'frequency'.tr,
              value: frequency,
              options: {
                null: 'all_frequencies'.tr,
                for (final item in RepaymentFrequency.values)
                  item: item.name.tr,
              },
              onChanged: onFrequency,
            ),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 6, child: date),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: PopupMenuButton<(RepaymentFrequency?,)>(
              tooltip: 'frequency'.tr,
              initialValue: (frequency,),
              onSelected: (value) => onFrequency(value.$1),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: const (null,),
                  child: Text('all_frequencies'.tr),
                ),
                for (final item in RepaymentFrequency.values)
                  PopupMenuItem(value: (item,), child: Text(item.name.tr)),
              ],
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.filter_list,
                      size: 16,
                      color: AppColors.teal,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        (frequency?.name ?? 'all_frequencies').tr,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

extension on Text {
  Widget asHeading({int level = 2}) => Semantics(
    container: true,
    header: true,
    headingLevel: level,
    child: this,
  );
}

class _DashboardGrid extends StatelessWidget {
  const _DashboardGrid({
    required this.minItemWidth,
    required this.children,
    this.maxColumns = 3,
    this.gap = 12,
  });

  final double minItemWidth;
  final List<Widget> children;
  final int maxColumns;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final columns =
          ((constraints.maxWidth + gap) /
                  (minItemWidth * scale.clamp(1, 2) + gap))
              .floor()
              .clamp(1, maxColumns);
      return Column(
        children: [
          for (var start = 0; start < children.length; start += columns) ...[
            if (start > 0) SizedBox(height: gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var column = 0; column < columns; column++) ...[
                    if (column > 0) SizedBox(width: gap),
                    Expanded(
                      child: start + column < children.length
                          ? children[start + column]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _ReportFilter<T> extends StatelessWidget {
  const _ReportFilter({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final Map<T?, String> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DropdownButtonFormField<(T?,)>(
      initialValue: (value,),
      isExpanded: true,
      isDense: false,
      itemHeight: null,
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 2, 10, 2),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: colors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: colors.primary, width: 2),
        ),
      ),
      items: [
        for (final option in options.entries)
          DropdownMenuItem(
            value: (option.key,),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(option.value),
              ),
            ),
          ),
      ],
      onChanged: (option) => onChanged(option?.$1),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.color, this.padding = 20});

  final Widget child;
  final Color? color;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: color ?? colors.surface,
      child: Padding(padding: EdgeInsets.all(padding), child: child),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.caption,
    required this.amounts,
    required this.currencies,
    this.icon,
    required this.accent,
    this.highlighted = false,
  });

  final String title;
  final String caption;
  final Map<LoanCurrency, double> amounts;
  final List<LoanCurrency> currencies;
  final IconData? icon;
  final Color accent;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = icon != null;
    final label = Text(
      title,
      style: (compact ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium)
          ?.copyWith(
            color: AppColors.muted,
            fontWeight: compact ? FontWeight.w600 : null,
          ),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (compact)
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: accent),
              ),
              const SizedBox(width: 7),
              Expanded(child: label),
            ],
          )
        else
          label,
        for (final (index, currency) in currencies.indexed) ...[
          SizedBox(height: compact ? 6 : 12),
          Text(
            explicitMoney(amounts[currency] ?? 0, currency),
            style:
                (compact
                        ? (index == 0
                              ? theme.textTheme.titleMedium
                              : theme.textTheme.bodySmall)
                        : index == 0
                        ? theme.textTheme.titleLarge
                        : theme.textTheme.titleMedium)
                    ?.copyWith(
                      color: index == 0 ? AppColors.ink : AppColors.teal,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      fontWeight: compact ? FontWeight.w700 : null,
                    ),
          ),
        ],
        SizedBox(height: compact ? 8 : 12),
        Text(
          caption,
          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
        ),
      ],
    );
    if (!compact) return _Panel(child: content);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlighted ? AppColors.warningBackground : Colors.white,
        border: Border.all(
          color: highlighted ? const Color(0xFFE9C99C) : AppColors.line,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(padding: const EdgeInsets.all(10), child: content),
    );
  }
}

typedef _TrendPoint = ({
  DateTime start,
  DateTime end,
  double scheduled,
  double collected,
});

List<_TrendPoint> _collectionTrend(
  DateTime startDate,
  DateTime endDate,
  LoanCurrency currency,
  Iterable<LoanEntity> loans,
  Iterable<LoanPaymentEntity> payments,
) {
  DateTime day(DateTime date) => DateTime.utc(date.year, date.month, date.day);
  final start = day(startDate);
  final days = day(endDate).difference(start).inDays + 1;
  if (days <= 0) return [];
  final bucketDays = (days / 6).ceil();
  final buckets = (days / bucketDays).ceil();
  final scheduled = List<double>.filled(buckets, 0);
  final collected = List<double>.filled(buckets, 0);
  void add(List<double> series, DateTime date, double value) {
    final offset = day(date).difference(start).inDays;
    if (offset >= 0 && offset < days) series[offset ~/ bucketDays] += value;
  }

  final loanIds = <String>{};
  for (final loan in loans) {
    loanIds.add(loan.id);
    for (final installment in loan.installments) {
      add(scheduled, installment.dueDate, installment.totalDue);
    }
  }
  for (final payment in payments) {
    if (loanIds.contains(payment.loanId)) {
      add(collected, payment.paymentDate, payment.amount);
    }
  }
  double round(double value) =>
      double.parse(value.toStringAsFixed(currency.decimals));
  return [
    for (var i = 0; i < buckets; i++)
      (
        start: start.add(Duration(days: i * bucketDays)),
        end: start.add(
          Duration(days: math.min(days, (i + 1) * bucketDays) - 1),
        ),
        scheduled: round(scheduled[i]),
        collected: round(collected[i]),
      ),
  ];
}

class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.trend,
    required this.currency,
    required this.bars,
    required this.compact,
  });

  final List<_TrendPoint> trend;
  final LoanCurrency currency;
  final bool bars;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final caption = theme.bodySmall?.copyWith(color: AppColors.muted);
    final format = DateFormat('dd MMM');
    return _Panel(
      padding: compact ? 12 : 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'collection_trend'.tr,
                  style: theme.titleMedium,
                ).asHeading(),
              ),
              if (compact)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.canvas,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(currency.code, style: caption),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              if (!compact) Text(currency.code, style: caption),
              for (final (label, color) in [
                ('scheduled_amount', AppColors.navy),
                ('collected_amount', AppColors.teal),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 12,
                      height: 6,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(label.tr, style: caption?.copyWith(color: color)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (trend.isNotEmpty)
            Semantics(
              image: true,
              label: trend
                  .map(
                    (point) =>
                        '${format.format(point.start)} – ${format.format(point.end)}, '
                        '${'scheduled_amount'.tr} ${explicitMoney(point.scheduled, currency)}, '
                        '${'collected_amount'.tr} ${explicitMoney(point.collected, currency)}',
                  )
                  .join('. '),
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: bars ? 142 : 130,
                      child: CustomPaint(
                        painter: _TrendPainter(trend, bars: bars),
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final point in trend)
                          Expanded(
                            child: Text(
                              format.format(point.start),
                              textAlign: TextAlign.center,
                              style: caption,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.trend, {required this.bars});

  final List<_TrendPoint> trend;
  final bool bars;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 16.0;
    final bottom = size.height - 12;
    final height = bottom - top;
    final grid = Paint()..color = AppColors.line;
    for (var line = 0; !bars && line < 3; line++) {
      final y = top + height * line / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final maxValue = trend.fold<double>(
      1,
      (previous, point) =>
          math.max(previous, math.max(point.scheduled, point.collected)),
    );
    final slot = size.width / trend.length;
    for (final isCollected in [false, true]) {
      final color = isCollected ? AppColors.teal : AppColors.navy;
      final path = Path();
      for (final (index, point) in trend.indexed) {
        final x = slot * (index + .5);
        final value = isCollected ? point.collected : point.scheduled;
        final y = bottom - value / maxValue * height;
        if (bars && value > 0) {
          final width = math.min(30.0, slot / 4);
          final left = isCollected ? x + 2 : x - width - 2;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(left, y, left + width, bottom),
              const Radius.circular(4),
            ),
            Paint()..color = color,
          );
        } else if (!bars && trend.length == 1) {
          canvas.drawCircle(Offset(x, y), 3, Paint()..color = color);
        } else if (!bars && index == 0) {
          path.moveTo(x, y);
        } else if (!bars) {
          path.lineTo(x, y);
        }
      }
      if (!bars) {
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_TrendPainter oldDelegate) =>
      oldDelegate.trend != trend || oldDelegate.bars != bars;
}
