import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../controllers/home_controller.dart';
import '../models/entities.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/workflow.dart';

enum _PaymentStage { entry, invalid, confirmation, saving, failed, receipt }

class PaymentWorkflowPage extends StatefulWidget {
  const PaymentWorkflowPage({
    super.key,
    required this.loan,
    required this.installment,
    required this.customer,
    this.receipt,
  });

  final LoanEntity loan;
  final LoanInstallmentEntity installment;
  final CustomerEntity customer;
  final LoanPaymentEntity? receipt;

  @override
  State<PaymentWorkflowPage> createState() => _PaymentWorkflowPageState();
}

class _PaymentWorkflowPageState extends State<PaymentWorkflowPage> {
  late final TextEditingController _amount;
  late final TextEditingController _reference;
  late final double _previouslyPaid;
  late DateTime _date;
  late _PaymentStage _stage;
  LoanPaymentEntity? _receipt;
  String? _requestId;
  String? _error;
  double get _value =>
      double.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
  double get _open =>
      (widget.installment.totalDue - _previouslyPaid).clamp(0, double.infinity);
  double get _remaining =>
      (_open - (_receipt?.amount ?? _value)).clamp(0, _open);
  String _money(double amount) => explicitMoney(amount, widget.loan.currency);
  bool get _valid =>
      _value.isFinite &&
      _value > 0 &&
      _value <= _open &&
      _value ==
          double.parse(_value.toStringAsFixed(widget.loan.currency.decimals));
  TextStyle? get _heading => Theme.of(context).textTheme.headlineLarge;
  TextStyle? get _muted =>
      Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted);

  @override
  void initState() {
    super.initState();
    _receipt = widget.receipt;
    _previouslyPaid = (widget.installment.paid - (_receipt?.amount ?? 0)).clamp(
      0,
      widget.installment.totalDue,
    );
    _date = _receipt?.paymentDate ?? DateTime.now();
    _amount = TextEditingController(
      text: (_receipt?.amount ?? _open).toStringAsFixed(
        widget.loan.currency.decimals,
      ),
    );
    _reference = TextEditingController(
      text:
          _receipt?.reference ??
          'FIELD-${const Uuid().v4().substring(0, 8).toUpperCase()}',
    );
    _stage = _receipt == null ? _PaymentStage.entry : _PaymentStage.receipt;
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  void _show(_PaymentStage stage) => setState(() => _stage = stage);

  Future<void> _save() async {
    if (_stage != _PaymentStage.confirmation && _stage != _PaymentStage.failed)
      return;
    final home = Get.find<HomeController>();
    final id = _requestId ??= const Uuid().v4();
    _show(_PaymentStage.saving);
    try {
      final receipt = await home.repository.recordPayment(
        loanId: widget.loan.id,
        amount: _value,
        paymentDate: _date,
        requestId: id,
        reference: _reference.text.trim(),
      );
      await home.load();
      if (mounted) {
        _receipt = receipt;
        _show(_PaymentStage.receipt);
      }
    } catch (error) {
      if (mounted) {
        _error = error.toString();
        _show(_PaymentStage.failed);
      }
    }
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  @override
  Widget build(BuildContext context) {
    final (english, khmer) = switch (_stage) {
      _PaymentStage.entry => ('Record payment', 'កត់ត្រាការទូទាត់'),
      _PaymentStage.invalid => (
        'Payment amount validation',
        'ពិនិត្យចំនួនប្រាក់',
      ),
      _PaymentStage.confirmation => ('Confirm payment', 'បញ្ជាក់ការទូទាត់'),
      _PaymentStage.saving => ('Payment loading', 'កំពុងកត់ត្រាការទូទាត់'),
      _PaymentStage.failed => ('Payment failed', 'មិនអាចកត់ត្រាទូទាត់'),
      _PaymentStage.receipt => ('Payment receipt', 'បង្កាន់ដៃទូទាត់'),
    };
    return PopScope(
      canPop: _stage != _PaymentStage.saving,
      child: WorkflowPage(
        section: 3,
        title: workflowText(english, khmer),
        caption: english,
        children: switch (_stage) {
          _PaymentStage.entry => [_entry()],
          _PaymentStage.invalid => [_invalid()],
          _PaymentStage.confirmation => _confirmation(),
          _PaymentStage.saving => [
            _message(
              workflowText('Recording payment…', 'កំពុងរក្សាទុក…'),
              '${_money(_value)} • ${_reference.text.trim()}\nPlease wait while the payment is recorded.',
              AppColors.teal,
              progress: true,
            ),
          ],
          _PaymentStage.failed => [
            _message(
              workflowText(
                'Payment could not be confirmed',
                'ការទូទាត់បានបរាជ័យ',
              ),
              'Receipt status is unconfirmed. Your payment details are preserved.\n${_error ?? ''}',
              AppColors.danger,
              background: AppColors.dangerBackground,
              actions: [
                WorkflowButton('retry'.tr, primary: true, onPressed: _save),
              ],
            ),
          ],
          _PaymentStage.receipt => _receiptPage(),
        },
      ),
    );
  }

  String get _customerLine =>
      '${widget.customer.fullName} • ${widget.loan.reference} • Installment ${widget.installment.number.toString().padLeft(2, '0')}';

  int get _daysLate => widget.installment.daysLate(_date);

  Widget _entry() => WorkflowColumns(
    weights: const [64, 36],
    children: [
      WorkflowPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'record_payment'.tr,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(_customerLine, style: _muted),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: workflowText(
                  'Amount received *',
                  'ចំនួនប្រាក់ទទួល *',
                ),
                prefixText: '${widget.loan.currency.code} ',
              ),
            ),
            const SizedBox(height: 10),
            if (_valid)
              Text(
                '✓ Amount is within the outstanding ${_money(_open)}.',
                style: const TextStyle(color: AppColors.success, fontSize: 13),
              ),
            const SizedBox(height: 12),
            WorkflowColumns(
              breakpoint: 450,
              children: [
                OutlinedButton(
                  onPressed: _pickDate,
                  child: Text(
                    '${workflowText('Payment date', 'ថ្ងៃទូទាត់')} • ${workflowDate(_date)}',
                  ),
                ),
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: workflowText('Payment method', 'វិធីទូទាត់'),
                  ),
                  child: Text(workflowText('Cash', 'សាច់ប្រាក់')),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reference,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: workflowText('Receipt reference *', 'លេខយោង *'),
              ),
            ),
            if (_valid && _remaining > 0) ...[
              const SizedBox(height: 12),
              const Text(
                'This records a partial payment.',
                style: TextStyle(color: AppColors.warning),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                WorkflowButton(
                  workflowText('Cancel', 'បោះបង់'),
                  onPressed: Get.back,
                ),
                WorkflowButton(
                  workflowText('Review payment →', 'ពិនិត្យការទូទាត់ →'),
                  primary: true,
                  onPressed: _reference.text.trim().isEmpty
                      ? null
                      : () => _show(
                          _valid
                              ? _PaymentStage.confirmation
                              : _PaymentStage.invalid,
                        ),
                ),
              ],
            ),
          ],
        ),
      ),
      WorkflowPanel(
        color: AppColors.tealBackground,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              workflowText('Payment summary', 'សង្ខេបការទូទាត់'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              'Original installment\n${_money(widget.installment.totalDue)}\n\nPreviously collected\n${_money(_previouslyPaid)}\n\nNew payment\n${_money(_value.isFinite ? _value : 0)}',
            ),
            const SizedBox(height: 12),
            Text('remaining_amount'.tr, style: _muted),
            Text(_money(_valid ? _remaining : _open), style: _heading),
            if (_daysLate > 0)
              Text(
                'days_overdue'.trParams({'count': '$_daysLate'}),
                style: const TextStyle(color: AppColors.danger),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _invalid() => _message(
    workflowText('Amount received *', 'ចំនួនប្រាក់ទទួល *'),
    '${_money(_value.isFinite ? _value : 0)}\nEnter a valid payment up to ${_money(_open)}.',
    AppColors.danger,
    actions: [
      WorkflowButton(
        workflowText('Edit amount', 'កែចំនួនប្រាក់'),
        primary: true,
        onPressed: () => _show(_PaymentStage.entry),
      ),
    ],
  );

  List<Widget> _confirmation() => [
    _message(
      workflowText('Review before confirming', 'ពិនិត្យមុនពេលបញ្ជាក់'),
      '$_customerLine\n\nAmount received: ${_money(_value)}\nPayment date: ${workflowDate(_date)}\nPayment method: Cash\nReference: ${_reference.text.trim()}\n\nRemaining after payment: ${_money(_remaining)}'
      '${_remaining > 0 && _daysLate > 0 ? '\n! Still $_daysLate days overdue.' : ''}',
      AppColors.ink,
    ),
    const SizedBox(height: 24),
    Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        WorkflowButton(
          workflowText('Edit', 'កែសម្រួល'),
          onPressed: () => _show(_PaymentStage.entry),
        ),
        WorkflowButton(
          workflowText('Confirm payment ✓', 'បញ្ជាក់ការទូទាត់ ✓'),
          primary: true,
          onPressed: _save,
        ),
        WorkflowButton(workflowText('Cancel', 'បោះបង់'), onPressed: Get.back),
      ],
    ),
  ];

  List<Widget> _receiptPage() {
    final receipt = _receipt!;
    final paid = _previouslyPaid + receipt.amount;
    return [
      WorkflowPanel(
        padding: 40,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              workflowText('✓ Payment recorded', '✓ បានកត់ត្រាការទូទាត់'),
              style: _heading?.copyWith(color: AppColors.success),
            ),
            const SizedBox(height: 12),
            Text(
              '${workflowText('Receipt', 'បង្កាន់ដៃ')}  /  ${receipt.reference}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              '$_customerLine\n${workflowDate(receipt.paymentDate)}',
              style: _muted,
            ),
            const SizedBox(height: 14),
            WorkflowColumns(
              breakpoint: 685,
              children: [
                _receiptMetric(
                  workflowText('Received', 'បានទទួល'),
                  receipt.amount,
                  AppColors.canvas,
                  AppColors.success,
                ),
                _receiptMetric(
                  workflowText('Total collected', 'សរុបបានបង់'),
                  paid,
                  AppColors.canvas,
                  AppColors.ink,
                ),
                _receiptMetric(
                  'remaining_amount'.tr,
                  _remaining,
                  _remaining > 0
                      ? AppColors.dangerBackground
                      : AppColors.canvas,
                  _remaining > 0 ? AppColors.danger : AppColors.ink,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Original amount due: ${_money(widget.installment.totalDue)} • ${workflowDate(widget.installment.dueDate)}\n'
              '${_money(_previouslyPaid)} previous + ${_money(receipt.amount)} received = ${_money(paid)} collected',
            ),
            if (_remaining > 0) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                children: [
                  const StatusChip('Partially Paid', color: AppColors.warning),
                  if (_daysLate > 0)
                    StatusChip('overdue'.tr, color: AppColors.danger),
                ],
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 24),
      Align(
        alignment: Alignment.centerLeft,
        child: WorkflowButton(
          workflowText('Back to collections', 'ត្រឡប់ទៅការប្រមូល'),
          primary: true,
          onPressed: Get.back,
        ),
      ),
    ];
  }

  Widget _receiptMetric(
    String label,
    double amount,
    Color background,
    Color color,
  ) => WorkflowPanel(
    color: background,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: _muted),
        const SizedBox(height: 10),
        Text(_money(amount), style: _heading?.copyWith(color: color)),
      ],
    ),
  );

  Widget _message(
    String title,
    String body,
    Color color, {
    Color background = Colors.white,
    List<Widget> actions = const [],
    bool progress = false,
  }) => WorkflowPanel(
    color: background,
    padding: 40,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (progress) ...[
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(title, style: _heading?.copyWith(color: color)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(body, style: Theme.of(context).textTheme.bodyLarge),
        for (final button in actions) ...[const SizedBox(height: 12), button],
      ],
    ),
  );
}
