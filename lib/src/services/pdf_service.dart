import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart'
    show TextPainter, TextSpan, TextStyle, TextWidthBasis;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:image/image.dart' as image;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/entities.dart';
import '../features/applications/models/registration_pdf_details.dart';
import '../widgets/common.dart';

part 'registration_pdf_layout.dart';

abstract final class PdfService {
  static const _fontFamily = 'CashLoanPdfKantumruy';
  static const _margin = 28.0;
  static final _khmerScript = RegExp(r'[\u1780-\u17ff\u19e0-\u19ff]');
  static Future<({ByteData regular, ByteData bold})>? _fonts;

  static Future<Uint8List> schedule(
    LoanEntity loan,
    CustomerEntity customer, {
    ui.Locale locale = const ui.Locale('km', 'KH'),
  }) async {
    final fonts = await (_fonts ??= _loadFonts());
    final khmer = locale.languageCode == 'km';
    final title = khmer ? 'តារាងសងប្រាក់កម្ចី' : 'Repayment schedule';
    final frequency = switch (loan.frequency) {
      RepaymentFrequency.daily => khmer ? 'ប្រចាំថ្ងៃ' : 'Daily',
      RepaymentFrequency.weekly => khmer ? 'ប្រចាំសប្ដាហ៍' : 'Weekly',
      RepaymentFrequency.monthly => khmer ? 'ប្រចាំខែ' : 'Monthly',
    };
    final name = khmer
        ? 'ឈ្មោះអតិថិជន៖ ${customer.fullName}'
        : 'Customer: ${customer.fullName}';
    final contact = khmer
        ? 'លេខទូរស័ព្ទ៖ ${customer.phone}   •   លេខកម្ចី៖ ${loan.reference}'
        : 'Phone: ${customer.phone}   •   Loan reference: ${loan.reference}';
    final principal = money(loan.principal, loan.currency);
    final rate = PeriodicInterestRate.format(loan.periodicRatePercent);
    final terms = khmer
        ? 'ប្រាក់ដើម៖ $principal   •   បង់$frequency   •   ការប្រាក់ $rate% ក្នុងមួយវគ្គបង់   •   ចំនួនដងត្រូវបង់៖ ${loan.term}'
        : 'Principal: $principal   •   $frequency payments   •   Interest $rate% per installment   •   Installments: ${loan.term}';

    final page = PdfPageFormat.a4.landscape;
    final contentWidth = page.width - _margin * 2;
    final header = await Future.wait([
      _label(title, size: 18, bold: true, maxWidth: contentWidth),
      for (final line in [name, contact, terms])
        _label(line, size: 10, maxWidth: contentWidth),
    ]);
    final columns = khmer
        ? const [
            'ល.រ.',
            'ថ្ងៃកំណត់សង',
            'ប្រាក់ដើម',
            'ការប្រាក់',
            'សរុបត្រូវសង',
            'ប្រាក់ដើមនៅសល់',
          ]
        : const [
            'No.',
            'Due date',
            'Principal',
            'Interest',
            'Total due',
            'Remaining principal',
          ];
    final headings = await Future.wait(
      columns.map((text) => _label(text, size: 10, bold: true, maxWidth: 145)),
    );
    final pageLabel = await _label(khmer ? 'ទំព័រ' : 'Page', size: 9);
    final date = DateFormat(khmer ? 'dd/MM/yyyy' : 'dd MMM yyyy', 'en_US');
    final document = pw.Document(
      title: '$title ${loan.reference}',
      author: 'Cash Loan',
    );
    document.addPage(
      pw.MultiPage(
        pageFormat: page,
        theme: pw.ThemeData.withFont(
          base: pw.Font.ttf(fonts.regular),
          bold: pw.Font.ttf(fonts.bold),
        ),
        margin: const pw.EdgeInsets.all(_margin),
        header: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            header.first,
            pw.SizedBox(height: 4),
            ...header.skip(1),
            pw.Divider(),
          ],
        ),
        build: (_) => [
          pw.TableHelper.fromTextArray(
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 7,
              vertical: 3,
            ),
            headerPadding: const pw.EdgeInsets.symmetric(
              horizontal: 7,
              vertical: 4,
            ),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignment: pw.Alignment.centerRight,
            cellAlignments: const {
              0: pw.Alignment.center,
              1: pw.Alignment.center,
            },
            headers: headings,
            data: [
              for (final item in loan.installments)
                [
                  item.number,
                  date.format(item.dueDate),
                  money(item.principalDue, loan.currency),
                  money(item.interestDue, loan.currency),
                  money(item.totalDue, loan.currency),
                  money(item.remainingPrincipal, loan.currency),
                ],
            ],
          ),
        ],
        footer: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.end,
            children: [
              pageLabel,
              pw.SizedBox(width: 4),
              pw.Text(
                '${context.pageNumber} / ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ],
          ),
        ),
      ),
    );
    return document.save();
  }

  static Future<Uint8List> customerRegistration(
    CustomerEntity customer, {
    RegistrationPdfDetails details = const RegistrationPdfDetails(),
    DateTime? generatedAt,
    ApplicationStatus status = ApplicationStatus.draft,
  }) => _RegistrationPdfLayout(
    customer,
    details,
    generatedAt ?? DateTime.now(),
    status: status,
  ).build();

  static Future<({ByteData regular, ByteData bold})> _loadFonts() async {
    try {
      final regular = await rootBundle.load(
        'assets/fonts/Kantumruy-Pro-400.ttf',
      );
      final bold = await rootBundle.load('assets/fonts/Kantumruy-Pro-700.ttf');
      final loader = FontLoader(_fontFamily)
        ..addFont(Future.value(regular))
        ..addFont(Future.value(bold));
      await loader.load();
      return (regular: regular, bold: bold);
    } catch (_) {
      _fonts = null;
      rethrow;
    }
  }

  static Future<pw.Widget> _label(
    String text, {
    required double size,
    bool bold = false,
    double maxWidth = 200,
  }) async {
    final weight = bold ? pw.FontWeight.bold : pw.FontWeight.normal;
    if (!_khmerScript.hasMatch(text)) {
      return pw.ConstrainedBox(
        constraints: pw.BoxConstraints(maxWidth: maxWidth),
        child: pw.Text(
          text,
          style: pw.TextStyle(fontSize: size, fontWeight: weight),
        ),
      );
    }

    // Flutter shapes Khmer vowel signs and subscripts before painting. Keep
    // the source Unicode in an invisible PDF text layer for search and copy.
    const dpiScale = 4.0;
    const inset = 2.0;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: const ui.Color(0xff171d1b),
          fontFamily: _fontFamily,
          fontSize: size,
          fontWeight: bold ? ui.FontWeight.bold : ui.FontWeight.normal,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      textWidthBasis: TextWidthBasis.longestLine,
      locale: const ui.Locale('km', 'KH'),
    )..layout(maxWidth: maxWidth - inset * 2);
    try {
      final lines = [
        for (final line in painter.computeLineMetrics())
          (
            text: painter
                .getLineBoundary(
                  painter.getPositionForOffset(
                    ui.Offset(line.left, line.baseline),
                  ),
                )
                .textInside(text),
            baseline: line.baseline,
            width: line.width,
          ),
      ];
      final width = ((painter.width + inset * 2) * dpiScale).ceil();
      final height = ((painter.height + inset * 2) * dpiScale).ceil();
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(dpiScale);
      painter.paint(canvas, const ui.Offset(inset, inset));
      final picture = recorder.endRecording();
      try {
        final image = await picture.toImage(width, height);
        try {
          final pixels = await image.toByteData(format: ui.ImageByteFormat.png);
          if (pixels == null) throw StateError('Could not encode PDF text.');
          final bitmap = pw.MemoryImage(
            pixels.buffer.asUint8List(
              pixels.offsetInBytes,
              pixels.lengthInBytes,
            ),
          );
          return pw.Builder(
            builder: (context) => pw.CustomPaint(
              child: pw.Image(
                bitmap,
                width: width / dpiScale,
                height: height / dpiScale,
              ),
              foregroundPainter: (canvas, bounds) {
                final style = pw.Theme.of(context).defaultTextStyle;
                final font = (bold ? style.fontBold : style.fontNormal)!
                    .getFont(context);
                for (final line in lines) {
                  if (line.text.trim().isEmpty) continue;
                  final naturalWidth =
                      font.stringMetrics(line.text).advanceWidth * size;
                  canvas.drawString(
                    font,
                    size,
                    line.text,
                    inset,
                    bounds.y - inset - line.baseline,
                    scale: naturalWidth > 0 ? line.width / naturalWidth : 1,
                    mode: PdfTextRenderingMode.invisible,
                  );
                }
              },
            ),
          );
        } finally {
          image.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      painter.dispose();
    }
  }
}
