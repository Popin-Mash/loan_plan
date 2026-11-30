import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controllers/home_controller.dart';
import '../models/entities.dart';
import '../routes/app_routes.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/workflow.dart';

class DashboardPage extends GetView<HomeController> {
  const DashboardPage({super.key});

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
    controller.startDate.value = range.start;
    controller.endDate.value = range.end;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final secondaryText = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final focusStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      side: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? BorderSide(color: colors.primary, width: 2)
            : BorderSide(color: colors.outline),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = workflowDesktop(context);
        final tablet = !wide && constraints.maxWidth >= 680;
        final gutter = wide ? 32.0 : 16.0;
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
                vertical: 16,
              ),
              children: [
                if (wide || tablet)
                  WorkflowHeader(
                    title: 'dashboard'.tr,
                    caption: 'Dashboard',
                    subtitle: 'Dashboard • ${workflowDate(through)}',
                    action: WorkflowButton(
                      '${'new_application'.tr} +',
                      primary: true,
                      onPressed: () =>
                          Get.toNamed<void>(AppRoutes.borrowerForm),
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: PageHeading(
                          title: (wide ? 'dashboard' : 'home_title').tr,
                          subtitle: staff,
                        ),
                      ),
                      IconButton(
                        tooltip:
                            (error == null ? 'refresh_dashboard' : 'retry').tr,
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                if (busy || error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(error ?? 'loading_dashboard'.tr),
                    ),
                  ),
                if (error == null && (!busy || counts.isNotEmpty)) ...[
                  if (!wide && !tablet) ...[
                    _Panel(
                      color: AppColors.tealBackground,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'welcome_staff'.trParams({'name': staff}),
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${dateFormat.formatMediumDate(today)} • ${'overdue_count'.trParams({'count': '${overdue.length}'})}',
                            style: secondaryText,
                          ),
                          const SizedBox(height: 8),
                          FilledButton.icon(
                            onPressed: () =>
                                Get.toNamed<void>(AppRoutes.borrowerForm),
                            icon: const Icon(Icons.add),
                            label: Text('add_borrower'.tr),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (wide)
                    WorkflowColumns(
                      breakpoint: 700,
                      children: [
                        _DesktopFilter(
                          'report_period'.tr,
                          '$start – $end ▾',
                          onTap: () => _selectPeriod(context),
                        ),
                        _DesktopFilter('currency'.tr, 'KHR · Cambodian riel'),
                        _DesktopFilter(
                          workflowText('Staff', 'មន្ត្រីឥណទាន'),
                          staff,
                        ),
                        PopupMenuButton<RepaymentFrequency?>(
                          tooltip: 'frequency'.tr,
                          onSelected: (value) =>
                              controller.frequencyFilter.value = value,
                          itemBuilder: (_) => [
                            PopupMenuItem(child: Text('all_frequencies'.tr)),
                            for (final item in RepaymentFrequency.values)
                              PopupMenuItem(
                                value: item,
                                child: Text(item.name.tr),
                              ),
                          ],
                          child: _DesktopFilter(
                            'frequency'.tr,
                            '${frequency?.name.tr ?? 'all_frequencies'.tr} ▾',
                          ),
                        ),
                      ],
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
                                style: focusStyle,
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
                  SizedBox(height: wide ? 24 : 16),
                  _DashboardGrid(
                    minItemWidth: tablet ? 250 : 215,
                    maxColumns: tablet ? 2 : 4,
                    children: [
                      _MetricCard(
                        title: 'total_disbursed'.tr,
                        caption: '$start – $end',
                        amounts: totals.disbursed,
                        currencies: currencies,
                      ),
                      _MetricCard(
                        title: 'outstanding_principal'.tr,
                        caption: end,
                        amounts: totals.outstanding,
                        currencies: currencies,
                      ),
                      _MetricCard(
                        title: 'collected_on_report_date'.tr,
                        caption: end,
                        amounts: totals.collectedToday,
                        currencies: currencies,
                      ),
                      _MetricCard(
                        title: 'overdue_amount'.tr,
                        caption: end,
                        amounts: totals.overdue,
                        currencies: currencies,
                      ),
                    ],
                  ),
                  SizedBox(height: wide ? 24 : 16),
                  WorkflowColumns(
                    weights: const [63, 37],
                    breakpoint: 680,
                    children: [
                      _TrendCard(
                        trend: chart,
                        currency: chartCurrency,
                        bars: wide,
                      ),
                      _Panel(
                        color: wide
                            ? AppColors.tealBackground
                            : AppColors.warningBackground,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'needs_attention'.tr,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'overdue_count'.trParams({
                                'count': '${overdue.length}',
                              }),
                            ),
                            if (firstOverdue != null && borrower != null)
                              Text(
                                '${borrower.fullName} • ${explicitMoney(firstOverdue.$2.balance, firstOverdue.$1.currency)}',
                              ),
                            const SizedBox(height: 8),
                            Text('due_on_report_date'.tr, style: secondaryText),
                            for (final currency in currencies)
                              Text(
                                explicitMoney(
                                  totals.dueToday[currency] ?? 0,
                                  currency,
                                ),
                              ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: WorkflowButton(
                                '${'view_collections'.tr} →',
                                primary: true,
                                onPressed: () =>
                                    controller.selectedTab.value = 3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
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
                              onPressed: () => controller.selectedTab.value = 3,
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
            ),
          );
        });
      },
    );
  }
}

class _DesktopFilter extends StatelessWidget {
  const _DesktopFilter(this.label, this.value, {this.onTap});
  final String label;
  final String value;
  final VoidCallback? onTap;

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
            Text(value, style: const TextStyle(fontSize: 16)),
          ],
        ),
      ),
    ),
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
  });

  final double minItemWidth;
  final List<Widget> children;
  final int maxColumns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 12.0;
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final columns =
          ((constraints.maxWidth + gap) /
                  (minItemWidth * scale.clamp(1, 2) + gap))
              .floor()
              .clamp(1, maxColumns);
      return Column(
        children: [
          for (var start = 0; start < children.length; start += columns) ...[
            if (start > 0) const SizedBox(height: gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var column = 0; column < columns; column++) ...[
                    if (column > 0) const SizedBox(width: gap),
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
  const _Panel({required this.child, this.color});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: color ?? colors.surface,
      child: Padding(padding: const EdgeInsets.all(20), child: child),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.caption,
    required this.amounts,
    required this.currencies,
  });

  final String title;
  final String caption;
  final Map<LoanCurrency, double> amounts;
  final List<LoanCurrency> currencies;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.muted),
          ),
          for (final (index, currency) in currencies.indexed) ...[
            const SizedBox(height: 12),
            Text(
              explicitMoney(amounts[currency] ?? 0, currency),
              style:
                  (index == 0
                          ? theme.textTheme.titleLarge
                          : theme.textTheme.titleMedium)
                      ?.copyWith(
                        color: index == 0 ? AppColors.ink : AppColors.teal,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            caption,
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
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
  });

  final List<_TrendPoint> trend;
  final LoanCurrency currency;
  final bool bars;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final caption = theme.bodySmall?.copyWith(color: AppColors.muted);
    final format = DateFormat('dd MMM');
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('collection_trend'.tr, style: theme.titleMedium).asHeading(),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(currency.code, style: caption),
              for (final (label, color) in [
                ('scheduled_amount', AppColors.navy),
                ('collected_amount', AppColors.teal),
              ])
                Text('▬ ${label.tr}', style: caption?.copyWith(color: color)),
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
