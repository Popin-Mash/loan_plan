import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../data/loan_repository.dart';
import '../features/applications/models/loan_application_form_data.dart';
import '../features/applications/models/registration_pdf_details.dart';
import '../models/entities.dart';
import '../services/pdf_permissions.dart';
import '../services/pdf_service.dart';
import 'common.dart';
import 'pdf_schedule_pages.dart';
import 'workflow.dart';

Future<void> openWorkflowPdf(
  BuildContext context,
  LoanEntity loan,
  CustomerEntity customer,
) {
  final locale = Get.locale ?? const Locale('km', 'KH');
  return _openPreview(
    context,
    title: workflowText('Repayment schedule PDF', 'តារាងសងប្រាក់ PDF'),
    fileName: '${loan.reference}-schedule.pdf',
    format: PdfPageFormat.a4.landscape,
    enablePageZoom: true,
    load: () => PdfService.schedule(loan, customer, locale: locale),
  );
}

Future<void> openSavedApplicationPdf(
  BuildContext context, {
  required LoanRepository repository,
  required StaffUserEntity? user,
  required LoanApplicationEntity application,
  CustomerEntity? customer,
  LoanProductEntity? product,
}) async {
  if (user == null ||
      (user.role != StaffRole.manager && user.id != application.officerId)) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          workflowText(
            'You do not have access to this application.',
            'អ្នកមិនមានសិទ្ធិមើលពាក្យស្នើសុំនេះទេ។',
          ),
        ),
      ),
    );
    return;
  }

  final safeReference = application.reference.replaceAll(
    RegExp(r'[^A-Za-z0-9_-]'),
    '-',
  );
  await _openPreview(
    context,
    title: 'customer_registration_pdf'.tr,
    fileName: '$safeReference-loan-application.pdf',
    format: PdfPageFormat.a4,
    enablePageZoom: true,
    allowExport: canGenerateApplicationPdf(
      user: user,
      status: application.status,
    ),
    load: () async {
      final borrower = customer?.id == application.customerId
          ? customer
          : (await repository.customers()).firstWhereOrNull(
              (item) => item.id == application.customerId,
            );
      if (borrower == null) {
        throw StateError('The saved borrower could not be loaded.');
      }
      final saved = await repository.applicationFormDetails(application.id);
      return _buildSavedApplicationPdf(application, borrower, saved, product);
    },
  );
}

Future<Uint8List> _buildSavedApplicationPdf(
  LoanApplicationEntity application,
  CustomerEntity borrower,
  RegistrationPdfDetails? saved,
  LoanProductEntity? product,
) {
  final rate = application.periodicRatePercent ?? product?.periodicRatePercent;
  final dateFormat = DateFormat('dd/MM/yyyy');
  final borrowerNet = saved == null
      ? null
      : LoanApplicationFormData.remainingIncome(saved, coBorrower: false);
  final coBorrowerNet = saved == null
      ? null
      : LoanApplicationFormData.remainingIncome(saved, coBorrower: true);
  final details = RegistrationPdfDetails(
    fields: {
      RegistrationField.date: dateFormat.format(application.createdAt),
      RegistrationField.code: application.reference,
      if (rate != null)
        RegistrationField.contractRate:
            '${PeriodicInterestRate.format(rate)}% / វគ្គបង់',
      ...?saved?.fields,
      RegistrationField.requestedAmount: money(
        application.requestedPrincipal,
        application.currency,
      ),
      RegistrationField.requestedDuration: '${application.term} វគ្គបង់',
      if (application.status == ApplicationStatus.approved &&
          application.reviewedAt != null)
        RegistrationField.approvedDate: dateFormat.format(
          application.reviewedAt!,
        ),
      if (borrowerNet != null)
        RegistrationField.borrowerNet: money(
          borrowerNet.toDouble(),
          LoanCurrency.khr,
        ),
      if (coBorrowerNet != null)
        RegistrationField.coNet: money(
          coBorrowerNet.toDouble(),
          LoanCurrency.khr,
        ),
    },
    addresses: saved?.addresses ?? const {},
    sketch: saved?.sketch,
  );
  return PdfService.customerRegistration(
    borrower,
    details: details,
    generatedAt: application.createdAt,
    status: application.status,
  );
}

Future<void> _openPreview(
  BuildContext context, {
  required String title,
  required String fileName,
  required PdfPageFormat format,
  required Future<Uint8List> Function() load,
  bool enablePageZoom = false,
  bool allowExport = true,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => DocumentPreview(
      title: title,
      fileName: fileName,
      format: format,
      load: load,
      enablePageZoom: enablePageZoom,
      allowExport: allowExport,
    ),
  ),
);

class DocumentPreview extends StatefulWidget {
  const DocumentPreview({
    super.key,
    required this.title,
    required this.fileName,
    required this.format,
    required this.load,
    this.enablePageZoom = false,
    this.allowExport = true,
  });

  final String title;
  final String fileName;
  final PdfPageFormat format;
  final Future<Uint8List> Function() load;
  final bool enablePageZoom;
  final bool allowExport;

  @override
  State<DocumentPreview> createState() => _DocumentPreviewState();
}

class _DocumentPreviewState extends State<DocumentPreview> {
  late Future<Uint8List> _document;
  late Future<PrintingInfo> _capabilities;
  int _previewAttempt = 0;
  bool _acting = false;
  static const _downloads = MethodChannel(
    'com.loanplan.loan_plan/pdf_download',
  );

  bool get _androidDownload =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      widget.enablePageZoom;

  @override
  void initState() {
    super.initState();
    _document = Future.sync(widget.load);
    _capabilities = _printingInfo();
  }

  Future<PrintingInfo> _printingInfo() {
    final info = Printing.info().onError((_, _) => PrintingInfo.unavailable);
    return kIsWeb
        ? info.timeout(
            const Duration(seconds: 8),
            onTimeout: () => PrintingInfo.unavailable,
          )
        : info;
  }

  void _retryPreview() => setState(() {
    _capabilities = _printingInfo();
    _previewAttempt++;
  });

  Future<Uint8List> _buildDocument(PdfPageFormat _) => _document;

  Future<void> _runAction(
    Future<bool> Function() action,
    String errorMessage, {
    String? successMessage,
  }) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      if (await action() && mounted && successMessage != null) {
        _showMessage(successMessage);
      }
    } catch (_) {
      if (mounted) _showMessage(errorMessage);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<Uint8List>(
          future: _document,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return _loading();
            }
            if (snapshot.hasError) {
              return _issue(
                workflowText(
                  'Could not create the PDF.',
                  'មិនអាចបង្កើត PDF បានទេ។',
                ),
                () => setState(() {
                  _document = Future.sync(widget.load);
                }),
              );
            }
            final bytes = snapshot.data;
            if (bytes == null) return _loading();
            return FutureBuilder<PrintingInfo>(
              future: _capabilities,
              builder: (context, support) {
                final info = support.connectionState == ConnectionState.done
                    ? support.data
                    : null;
                final canDownload =
                    widget.allowExport && (kIsWeb || _androidDownload);
                final canShare =
                    widget.allowExport && !kIsWeb && info?.canShare == true;
                final canPrint =
                    widget.allowExport && (kIsWeb || info?.canPrint == true);
                return Column(
                  children: [
                    Expanded(
                      child: switch (info) {
                        null => _loading(),
                        PrintingInfo(canRaster: true) => PdfPreviewCustom(
                          key: ValueKey(_previewAttempt),
                          build: _buildDocument,
                          pageFormat: widget.format,
                          maxPageWidth: widget.format.width,
                          dpi: widget.enablePageZoom ? 120 : null,
                          pagesBuilder: widget.enablePageZoom
                              ? (_, pages) => PdfSchedulePages(pages: pages)
                              : null,
                          scrollViewDecoration: BoxDecoration(
                            color: colors.surfaceContainer,
                          ),
                          loadingWidget: _loading(),
                          onError: (_, _) => _previewIssue(),
                        ),
                        _ => _previewIssue(),
                      },
                    ),
                    if (canDownload || canShare || canPrint)
                      Material(
                        color: colors.surface,
                        elevation: 2,
                        child: SizedBox(
                          width: double.infinity,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 12,
                              runSpacing: 8,
                              children: [
                                if (canDownload)
                                  FilledButton.icon(
                                    onPressed: _acting
                                        ? null
                                        : () => _download(bytes),
                                    icon: const Icon(Icons.download_outlined),
                                    label: Text(
                                      workflowText('Download PDF', 'ទាញយក PDF'),
                                    ),
                                  ),
                                if (canShare)
                                  Builder(
                                    builder: (buttonContext) =>
                                        OutlinedButton.icon(
                                          onPressed: _acting
                                              ? null
                                              : () => _share(
                                                  buttonContext,
                                                  bytes,
                                                ),
                                          icon: const Icon(
                                            Icons.share_outlined,
                                          ),
                                          label: Text(
                                            workflowText(
                                              'Share PDF',
                                              'ចែករំលែក PDF',
                                            ),
                                          ),
                                        ),
                                  ),
                                if (canPrint)
                                  OutlinedButton.icon(
                                    onPressed: _acting
                                        ? null
                                        : () => _print(bytes),
                                    icon: const Icon(Icons.print_outlined),
                                    label: Text(
                                      workflowText('Print', 'បោះពុម្ព'),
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
          },
        ),
      ),
    );
  }

  Future<void> _download(Uint8List bytes) => _runAction(
    () async {
      if (kIsWeb) {
        return Printing.sharePdf(bytes: bytes, filename: widget.fileName);
      }
      return await _downloads.invokeMethod<bool>('savePdf', {
            'name': widget.fileName,
            'bytes': bytes,
          }) ??
          false;
    },
    workflowText('Could not download the PDF.', 'មិនអាចទាញយក PDF បានទេ។'),
    successMessage: _androidDownload
        ? workflowText('PDF saved.', 'បានរក្សាទុក PDF។')
        : null,
  );

  Future<void> _share(BuildContext buttonContext, Uint8List bytes) {
    final button = buttonContext.findRenderObject() as RenderBox?;
    final bounds = button == null
        ? null
        : button.localToGlobal(Offset.zero) & button.size;
    return _runAction(
      () => Printing.sharePdf(
        bytes: bytes,
        filename: widget.fileName,
        bounds: bounds,
      ),
      workflowText('Could not share the PDF.', 'មិនអាចចែករំលែក PDF បានទេ។'),
    );
  }

  Future<void> _print(Uint8List bytes) => _runAction(
    () => Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: widget.fileName,
      format: widget.format,
      dynamicLayout: false,
    ),
    workflowText('Could not print the PDF.', 'មិនអាចបោះពុម្ព PDF បានទេ។'),
  );

  Widget _loading() => Center(
    child: CircularProgressIndicator(
      semanticsLabel: workflowText('Preparing PDF', 'កំពុងរៀបចំ PDF'),
    ),
  );

  Widget _previewIssue() => _issue(
    workflowText(
      'Could not display the PDF preview.',
      'មិនអាចបង្ហាញ PDF ជាមុនបានទេ។',
    ),
    _retryPreview,
  );

  Widget _issue(String message, VoidCallback retry) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: retry, child: Text('retry'.tr)),
        ],
      ),
    ),
  );
}
