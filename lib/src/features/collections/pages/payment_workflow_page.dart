import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../../../controllers/home_controller.dart';
import '../../../models/entities.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/workflow.dart';

enum _PaymentStage { entry, confirmation, saving, failed, receipt }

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
  late DateTime _date;
  late _PaymentStage _stage;
  LoanPaymentEntity? _receipt;
  String? _requestId;
  bool _showAmountError = false;
  static final _khmerDigits = RegExp(r'[០-៩]');
  static final _moneySyntax = RegExp(
    r'^(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]+)?$',
  );

  double get _value {
    final text = _amount.text.trim().replaceAllMapped(
      _khmerDigits,
      (match) => (match[0]!.codeUnitAt(0) - '០'.codeUnitAt(0)).toString(),
    );
    if (!_moneySyntax.hasMatch(text)) return 0;
    return double.tryParse(text.replaceAll(',', '')) ?? 0;
  }

  double get _open => double.parse(
    widget.installment.balance
        .clamp(0, double.infinity)
        .toStringAsFixed(widget.loan.currency.decimals),
  );
  double get _remaining => (_open - _value).clamp(0, _open);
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
    if (_stage != _PaymentStage.confirmation &&
        _stage != _PaymentStage.failed) {
      return;
    }
    final home = HomeController.ensure();
    final id = _requestId ??= const Uuid().v4();
    _show(_PaymentStage.saving);
    final LoanPaymentEntity receipt;
    try {
      receipt = await home.repository.recordPayment(
        loanId: widget.loan.id,
        amount: _value,
        paymentDate: _date,
        requestId: id,
        reference: _reference.text.trim(),
      );
    } catch (_) {
      if (mounted) _show(_PaymentStage.failed);
      return;
    }
    if (mounted) {
      _receipt = receipt;
      _show(_PaymentStage.receipt);
    }
    unawaited(home.load());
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
      _PaymentStage.confirmation => ('Confirm payment', 'បញ្ជាក់ការទូទាត់'),
      _PaymentStage.saving => ('Recording payment', 'កំពុងកត់ត្រាការទូទាត់'),
      _PaymentStage.failed => ('Payment status', 'ស្ថានភាពការទូទាត់'),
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
          _PaymentStage.confirmation => _confirmation(),
          _PaymentStage.saving => [
            _message(
              workflowText('Recording payment…', 'កំពុងរក្សាទុក…'),
              '${_money(_value)} • ${_reference.text.trim()}',
              AppColors.teal,
              progress: true,
            ),
          ],
          _PaymentStage.failed => [
            _message(
              workflowText(
                'Payment could not be confirmed',
                'មិនទាន់អាចបញ្ជាក់ការទូទាត់បាន',
              ),
              '${_paymentDetails(_value, _date, _reference.text.trim())}\n\n'
              "${workflowText('Tap Retry to check the result using the same reference.', 'សូមចុចសាកល្បងម្ដងទៀត ដើម្បីពិនិត្យលទ្ធផលដោយប្រើលេខយោងដដែល។')}",
              AppColors.danger,
              background: AppColors.dangerBackground,
              actions: [
                WorkflowButton('retry'.tr, primary: true, onPressed: _save),
                WorkflowButton(
                  workflowText('Cancel', 'បោះបង់'),
                  onPressed: Get.back,
                ),
              ],
            ),
          ],
          _PaymentStage.receipt => _receiptPage(),
        },
      ),
    );
  }

  String get _customerLine =>
      '${widget.customer.fullName} • ${widget.loan.reference}';
  String get _installmentLine =>
      "${workflowText('Installment', 'វគ្គបង់')} ${widget.installment.number}";

  String get _estimatedBalance =>
      workflowText('Estimated installment balance', 'សមតុល្យវគ្គបង់ប៉ាន់ស្មាន');

  String _paymentDetails(double amount, DateTime date, String reference) => [
    _customerLine,
    "${workflowText('Received', 'បានទទួល')} • ${_money(amount)}",
    "${workflowText('Payment date', 'ថ្ងៃទូទាត់')} • ${workflowDate(date)}",
    "${workflowText('Receipt reference', 'លេខយោងបង្កាន់ដៃ')} • $reference",
  ].join('\n');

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
            Text('$_customerLine\n$_installmentLine', style: _muted),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              onChanged: (_) => setState(() {}),
              keyboardType: TextInputType.numberWithOptions(
                decimal: widget.loan.currency.decimals > 0,
              ),
              decoration: InputDecoration(
                labelText: workflowText(
                  'Amount received *',
                  'ចំនួនប្រាក់ទទួល *',
                ),
                prefixText: '${widget.loan.currency.code} ',
                errorText: _showAmountError && !_valid
                    ? workflowText(
                        'Enter a valid amount up to ${_money(_open)}.',
                        'សូមបញ្ចូលចំនួនប្រាក់ត្រឹមត្រូវ មិនលើសពី ${_money(_open)}។',
                      )
                    : null,
                errorMaxLines: 3,
              ),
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
              Text(
                workflowText('Partial payment', 'បង់ប្រាក់មួយផ្នែក'),
                style: const TextStyle(color: AppColors.warning),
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
                      : () {
                          if (_valid) {
                            _show(_PaymentStage.confirmation);
                          } else {
                            setState(() => _showAmountError = true);
                          }
                        },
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
              "${workflowText('Original installment', 'ចំនួនប្រាក់ត្រូវបង់ក្នុងវគ្គ')}\n${_money(widget.installment.totalDue)}\n\n"
              "${workflowText('Previously collected', 'បានបង់ពីមុន')}\n${_money(widget.installment.paid)}",
            ),
            const SizedBox(height: 12),
            Text(
              _valid ? _estimatedBalance : 'remaining_amount'.tr,
              style: _muted,
            ),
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

  List<Widget> _confirmation() => [
    _message(
      workflowText('Review before confirming', 'ពិនិត្យមុនពេលបញ្ជាក់'),
      '${_paymentDetails(_value, _date, _reference.text.trim())}\n\n'
      '$_installmentLine\n$_estimatedBalance • ${_money(_remaining)}',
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
          workflowText('Confirm payment', 'បញ្ជាក់ការទូទាត់'),
          primary: true,
          onPressed: _save,
        ),
        WorkflowButton(workflowText('Cancel', 'បោះបង់'), onPressed: Get.back),
      ],
    ),
  ];

  List<Widget> _receiptPage() {
    final receipt = _receipt!;
    final details = _paymentDetails(
      receipt.amount,
      receipt.paymentDate,
      receipt.reference,
    );
    return [
      _message(
        workflowText('Payment recorded', 'បានកត់ត្រាការទូទាត់'),
        details,
        AppColors.success,
      ),
      const SizedBox(height: 16),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          OutlinedButton.icon(
            onPressed: () => _copyReceipt(details),
            icon: const Icon(Icons.copy_outlined),
            label: Text(workflowText('Copy receipt', 'ចម្លងបង្កាន់ដៃ')),
          ),
          WorkflowButton(
            workflowText('Back to collections', 'ត្រឡប់ទៅការប្រមូលប្រាក់'),
            primary: true,
            onPressed: Get.back,
          ),
        ],
      ),
    ];
  }

  Future<void> _copyReceipt(String details) async {
    final title = workflowText('Payment receipt', 'បង្កាន់ដៃទូទាត់');
    var message = workflowText('Receipt copied', 'បានចម្លងបង្កាន់ដៃ');
    try {
      await Clipboard.setData(ClipboardData(text: '$title\n$details'));
    } on PlatformException {
      message = workflowText(
        'Could not copy the receipt.',
        'មិនអាចចម្លងបង្កាន់ដៃបានទេ។',
      );
    }
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Widget _message(
    String title,
    String body,
    Color color, {
    Color background = Colors.white,
    List<Widget> actions = const [],
    bool progress = false,
  }) => WorkflowPanel(
    color: background,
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
