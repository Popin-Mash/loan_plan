import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../data/loan_repository.dart';
import '../models/entities.dart';
import '../routes/app_routes.dart';
import '../widgets/common.dart';
import '../widgets/saved_loan_installment.dart';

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

  @override
  void initState() {
    super.initState();
    _history = _repository.loansForCustomer(widget.customer.id);
  }

  Future<void> _refresh() async {
    final request = _repository.loansForCustomer(widget.customer.id);
    setState(() {
      _history = request;
    });
    // The FutureBuilder displays a retry state when this request fails.
    await request.then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }

  Future<void> _startNewLoan() async {
    await Get.toNamed<void>(
      AppRoutes.applicationForm,
      arguments: widget.customer,
    );
    if (mounted) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      backgroundColor: colors.surfaceContainerLowest,
      appBar: AppBar(
        title: Text(
          'customer_loan_history'.tr,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'loan_history_refresh'.tr,
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<LoanEntity>>(
          future: _history,
          builder: (context, snapshot) {
            final loans = snapshot.data ?? const <LoanEntity>[];
            final loading = snapshot.connectionState == ConnectionState.waiting;
            final showLoans = loans.isNotEmpty && !snapshot.hasError;
            return LayoutBuilder(
              builder: (context, constraints) {
                final side =
                    16 +
                    (constraints.maxWidth - 940).clamp(0, double.infinity) / 2;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.symmetric(
                      horizontal: side,
                      vertical: 16,
                    ),
                    itemCount: showLoans ? loans.length + 2 : 2,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return _CustomerHeading(
                          customer: widget.customer,
                          onNewLoan: _startNewLoan,
                        );
                      }
                      if (index == 1) {
                        if (loading && loans.isEmpty) {
                          return Semantics(
                            liveRegion: true,
                            child: Text('loan_history_loading'.tr),
                          );
                        }
                        if (snapshot.hasError) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                liveRegion: true,
                                child: Text('loan_history_error'.tr),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: _refresh,
                                child: Text('retry'.tr),
                              ),
                            ],
                          );
                        }
                        if (loans.isEmpty) return Text('loan_history_empty'.tr);
                        return _HistorySummary(loans: loans);
                      }
                      final loan = loans[index - 2];
                      return _LoanHistoryEntry(
                        key: ValueKey(loan.id),
                        loan: loan,
                      );
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _CustomerHeading extends StatelessWidget {
  const _CustomerHeading({required this.customer, required this.onNewLoan});

  final CustomerEntity customer;
  final VoidCallback onNewLoan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card.outlined(
      margin: EdgeInsets.zero,
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CustomerPortrait(customer, size: 80),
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
            Text(customer.phone),
            if (customer.address.trim().isNotEmpty) Text(customer.address),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onNewLoan,
              icon: const Icon(Icons.add),
              label: Text('repeat_loan'.tr),
            ),
          ],
        ),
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
