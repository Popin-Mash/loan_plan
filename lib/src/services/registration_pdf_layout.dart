part of 'pdf_service.dart';

class _RegistrationPdfLayout {
  _RegistrationPdfLayout(
    this.customer,
    this.details,
    this.generatedAt, {
    required this.status,
  });

  static const _blue = PdfColor.fromInt(0xff4e79a3);
  static const _margin = 28.0;
  static const _inset = 7.0;
  static const _gap = 5.0;

  final CustomerEntity customer;
  final RegistrationPdfDetails details;
  final DateTime generatedAt;
  final ApplicationStatus status;

  (String, String) get _statusLabel => switch (status) {
    ApplicationStatus.draft => ('ព្រាង', 'DRAFT'),
    ApplicationStatus.submitted => ('បានដាក់ស្នើ', 'SUBMITTED'),
    ApplicationStatus.underReview => ('កំពុងពិនិត្យ', 'UNDER REVIEW'),
    ApplicationStatus.changesRequested => (
      'ស្នើសុំកែប្រែ',
      'CHANGES REQUESTED',
    ),
    ApplicationStatus.approved => ('អនុម័ត', 'APPROVED'),
    ApplicationStatus.rejected => ('បដិសេធ', 'REJECTED'),
  };

  double get _width => PdfPageFormat.a4.width - 2 * _margin;
  double get _inside => _width - 2 * _inset;

  Future<pw.Widget> _text(
    String text,
    double width, {
    double size = 8,
    double height = 17,
    bool bold = false,
    pw.Alignment alignment = pw.Alignment.centerLeft,
  }) async {
    if (text.trim().isEmpty) {
      return pw.SizedBox(width: width, height: height);
    }
    return pw.SizedBox(
      width: width,
      height: height,
      child: pw.FittedBox(
        fit: pw.BoxFit.scaleDown,
        alignment: alignment,
        child: await PdfService._label(
          text,
          size: size,
          bold: bold,
          maxWidth: width - 1,
        ),
      ),
    );
  }

  (String, String, int) _field(
    RegistrationField field, [
    int weight = 1,
    String? label,
    String fallback = '',
  ]) => (label ?? field.khmer, details.fields[field] ?? fallback, weight);

  Future<pw.Widget> _row(
    List<(String, String, int)> fields, {
    double? width,
    double height = 17,
  }) async {
    final total = fields.fold(0, (sum, field) => sum + field.$3);
    final space = (width ?? _inside) - (fields.length - 1) * _gap;
    return pw.Row(
      children: await Future.wait([
        for (final (index, (label, value, weight)) in fields.indexed) ...[
          if (index > 0) Future.value(pw.SizedBox(width: _gap)),
          _line(label, value, space * weight / total, height),
        ],
      ]),
    );
  }

  Future<pw.Widget> _line(
    String label,
    String value,
    double width,
    double height,
  ) async => pw.CustomPaint(
    painter: (canvas, bounds) {
      canvas
        ..setStrokeColor(PdfColors.grey600)
        ..setLineWidth(.45)
        ..setLineDashPattern([.55, 1.55])
        ..drawLine(1, 2, bounds.x - 1, 2)
        ..strokePath()
        ..setLineDashPattern([]);
    },
    child: await _text(
      value.isEmpty ? label : '$label  $value',
      width,
      height: height,
    ),
  );

  Future<pw.Widget> _address(RegistrationAddress type, String title) {
    final parts = details.addresses[type] ?? const {};
    return _row([
      for (final (index, part) in RegistrationAddressPart.values.indexed)
        (
          index == 0 ? '$title  ${part.khmer}' : part.khmer,
          parts[part] ?? '',
          [30, 14, 18, 18, 20][index],
        ),
    ]);
  }

  pw.Widget _box(double width, double height, List<pw.Widget> children) =>
      pw.Container(
        width: width,
        height: height,
        padding: const pw.EdgeInsets.all(_inset),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: _blue, width: .7),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: children,
        ),
      );

  Future<pw.Widget> _heading(String title, double width) => _text(
    title,
    width,
    size: 10,
    height: 20,
    bold: true,
    alignment: pw.Alignment.center,
  );

  String _khmerGender(String value) => switch (value.trim().toLowerCase()) {
    'female' => 'ស្រី',
    'male' => 'ប្រុស',
    'other' => 'ផ្សេងទៀត',
    _ => value,
  };

  String get _borrowerGender => _khmerGender(customer.gender);

  String get _coBorrowerGender =>
      _khmerGender(details.fields[RegistrationField.coGender] ?? '');

  String get _extraCurrentAddress {
    final text = customer.address.trim();
    if (text.isEmpty) return '';
    final composed = details.composedAddress(RegistrationAddress.current);
    if (composed.isNotEmpty && text == composed) return '';
    return text;
  }

  Future<pw.Widget> _borrowers() async => _box(
    _width,
    181,
    await Future.wait([
      _row([
        ('១. ឈ្មោះអ្នកខ្ចី', customer.fullName, 25),
        ('ភេទ', _borrowerGender, 8),
        (
          'ថ្ងៃខែឆ្នាំកំណើត',
          DateFormat('dd/MM/yyyy').format(customer.dateOfBirth),
          21,
        ),
        _field(RegistrationField.borrowerId, 26),
        ('លេខទូរស័ព្ទ', customer.phone, 20),
      ]),
      _address(RegistrationAddress.borrowerBirth, 'ទីកន្លែងកំណើត'),
      _text(customer.placeOfBirth, _inside, size: 7.5, height: 11),
      _row([
        _field(RegistrationField.coName, 25, '២. ឈ្មោះអ្នករួមខ្ចី'),
        (RegistrationField.coGender.khmer, _coBorrowerGender, 8),
        _field(RegistrationField.coBirthDate, 21),
        _field(RegistrationField.coId, 26),
        _field(RegistrationField.relationship, 20),
      ]),
      _address(RegistrationAddress.coBorrowerBirth, 'ទីកន្លែងកំណើត'),
      _address(RegistrationAddress.current, 'អាសយដ្ឋានបច្ចុប្បន្ន'),
      _extraCurrentAddress.isEmpty
          ? Future.value(pw.SizedBox(width: _inside, height: 11))
          : _text(_extraCurrentAddress, _inside, size: 7.5, height: 11),
      _row([
        _field(RegistrationField.borrowerJob, 35),
        _field(RegistrationField.borrowerIncome, 20),
        _field(RegistrationField.borrowerExpenses, 20),
        _field(RegistrationField.borrowerNet, 25),
      ]),
      _row([
        _field(RegistrationField.coJob, 35),
        _field(RegistrationField.coIncome, 20),
        _field(RegistrationField.coExpenses, 20),
        _field(RegistrationField.coNet, 25),
      ]),
      _row([
        _field(RegistrationField.requestedAmount, 28),
        _field(RegistrationField.requestedWords, 21),
        _field(RegistrationField.requestedDuration, 16),
        _field(RegistrationField.purpose, 35),
      ], height: 22),
    ]),
  );

  Future<pw.Widget> _collateralAndSketch() async {
    const height = 177.0;
    final collateralWidth = (_width - _gap) * .52;
    final sketchWidth = _width - collateralWidth - _gap;
    final inner = collateralWidth - 2 * _inset;
    final sketchInner = sketchWidth - 2 * _inset;
    final panels = await Future.wait([
      _heading('ទ្រព្យដាក់ធានា', inner),
      _row(
        [
          _field(RegistrationField.assetType1, 4, '១. ប្រភេទទ្រព្យ'),
          _field(RegistrationField.assetNumber1, 3),
          _field(RegistrationField.assetDate1, 3),
        ],
        width: inner,
        height: 20,
      ),
      _row(
        [
          _field(RegistrationField.assetType2, 4, '២. ប្រភេទទ្រព្យ'),
          _field(RegistrationField.assetNumber2, 3),
          _field(RegistrationField.assetDate2, 3),
        ],
        width: inner,
        height: 20,
      ),
      _text(
        'ព័ត៌មានទ្រព្យដែលបានរៀបរាប់ខាងលើ សម្រាប់បញ្ជាក់ក្នុងពាក្យស្នើសុំនេះ។',
        inner,
        height: 25,
      ),
      _text('ស្នាមមេដៃអ្នកខ្ចី', inner / 2, alignment: pw.Alignment.center),
      _text('ស្នាមមេដៃអ្នករួមខ្ចី', inner / 2, alignment: pw.Alignment.center),
      _row([
        ('ឈ្មោះ៖', customer.fullName, 1),
        _field(RegistrationField.coName, 1, 'ឈ្មោះ៖'),
      ], width: inner),
      _heading('គំនូសប្លង់', sketchInner),
      _text('ជើង', 33, alignment: pw.Alignment.center),
    ]);
    final sketchBytes = details.sketch;
    image.Image? sketch;
    if (sketchBytes != null) {
      try {
        sketch = image.decodeImage(sketchBytes);
      } catch (_) {
        sketch = null;
      }
    }
    return pw.Row(
      children: [
        _box(collateralWidth, height, [
          ...panels.take(4),
          pw.Row(children: [panels[4], panels[5]]),
          pw.Spacer(),
          panels[6],
        ]),
        pw.SizedBox(width: _gap),
        _box(sketchWidth, height, [
          panels[7],
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              children: [
                panels[8],
                pw.CustomPaint(
                  size: const PdfPoint(12, 10),
                  painter: (canvas, size) {
                    canvas
                      ..setFillColor(_blue)
                      ..moveTo(0, 4)
                      ..lineTo(6, 10)
                      ..lineTo(12, 4)
                      ..lineTo(8, 4)
                      ..lineTo(8, 0)
                      ..lineTo(4, 0)
                      ..lineTo(4, 4)
                      ..closePath()
                      ..fillPath();
                  },
                ),
              ],
            ),
          ),
          if (sketch != null)
            pw.Expanded(
              child: pw.Center(
                child: pw.Image(
                  pw.MemoryImage(image.encodeJpg(sketch, quality: 88)),
                  width: sketchInner,
                  fit: pw.BoxFit.contain,
                ),
              ),
            ),
        ]),
      ],
    );
  }

  Future<pw.Widget> _clause(RegistrationField field, double height) async {
    final value = details.fields[field] ?? '';
    if (value.trim().isNotEmpty) {
      return _text(
        value,
        _inside,
        height: height,
        alignment: pw.Alignment.topLeft,
      );
    }
    return pw.SizedBox(
      height: height,
      child: pw.Column(
        children: List.generate(
          (height / 14).floor(),
          (_) => pw.SizedBox(
            height: 14,
            child: pw.Divider(color: PdfColors.grey400, thickness: .4),
          ),
        ),
      ),
    );
  }

  Future<pw.Widget> _agreement() async => _box(
    _width,
    200,
    await Future.wait([
      _heading('កិច្ចសន្យាខ្ចីប្រាក់', _inside),
      _text('ប្រការ ១.  លក្ខខណ្ឌរួម', _inside, height: 15, bold: true),
      _clause(RegistrationField.generalTerms, 32),
      _row([
        _field(RegistrationField.contractAmount, 26),
        _field(RegistrationField.contractWords, 34),
        _field(RegistrationField.contractRate, 19),
        _field(RegistrationField.contractDuration, 21),
      ], height: 16),
      _row([
        _field(RegistrationField.adminFee, 1),
        _field(RegistrationField.servicePayment, 1),
        _field(RegistrationField.collateralPayment, 1),
      ], height: 16),
      _text('ប្រការ ២.  លក្ខខណ្ឌពិសេស', _inside, height: 16, bold: true),
      _clause(RegistrationField.specialTerms, 51),
      _row([_field(RegistrationField.contractDate)], height: 17),
    ]),
  );

  Future<pw.Widget> _signatures() async {
    final markColumn = _width * .16;
    final staffColumn = (_width - markColumn * 3) / 2;
    Future<pw.Widget> mark(String title, String name) async => pw.SizedBox(
      width: markColumn,
      child: pw.Column(
        children: [
          await _text(
            title,
            markColumn,
            height: 22,
            alignment: pw.Alignment.center,
          ),
          pw.SizedBox(height: 5),
          pw.Container(
            width: 68,
            height: 68,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _blue, width: .7),
            ),
          ),
          pw.SizedBox(height: 11),
          await _line('ឈ្មោះ៖', name, markColumn - 5, 19),
        ],
      ),
    );
    Future<pw.Widget> staff(RegistrationField date, String label) async =>
        pw.SizedBox(
          width: staffColumn,
          child: pw.Column(
            children: [
              await _line(
                'កាលបរិច្ឆេទ៖',
                details.fields[date] ?? '',
                staffColumn - 12,
                22,
              ),
              await _text(
                label,
                staffColumn,
                height: 24,
                alignment: pw.Alignment.center,
              ),
            ],
          ),
        );
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: await Future.wait([
        mark('ស្នាមមេដៃអ្នកខ្ចី', customer.fullName),
        mark(
          'ស្នាមមេដៃអ្នករួមខ្ចី',
          details.fields[RegistrationField.coName] ?? '',
        ),
        mark(
          'ស្នាមមេដៃអ្នកធានា/សាក្សី',
          details.fields[RegistrationField.witness] ?? '',
        ),
        staff(RegistrationField.preparedDate, 'ហត្ថលេខាមន្ត្រីរៀបចំ'),
        staff(RegistrationField.approvedDate, 'ហត្ថលេខា និងត្រាអ្នកអនុម័ត'),
      ]),
    );
  }

  Future<pw.Widget> _title() async {
    final (khmer, english) = _statusLabel;
    final labels = await Future.wait([
      _text(
        'ពាក្យស្នើសុំឥណទាន',
        _width,
        size: 19,
        height: 34,
        bold: true,
        alignment: pw.Alignment.center,
      ),
      _text(
        '$khmer / $english',
        150,
        height: 22,
        bold: true,
        alignment: pw.Alignment.centerRight,
      ),
    ]);
    return pw.Stack(
      children: [
        labels[0],
        pw.Positioned(right: 0, bottom: 0, child: labels[1]),
      ],
    );
  }

  Future<Uint8List> build() async {
    final fonts = await (PdfService._fonts ??= PdfService._loadFonts());
    final parts = await Future.wait([
      _title(),
      _row(
        [
          ('១. ព័ត៌មានអ្នកខ្ចី', '', 4),
          _field(
            RegistrationField.date,
            4,
            'ថ្ងៃទី',
            DateFormat('dd/MM/yyyy').format(generatedAt),
          ),
          _field(RegistrationField.code, 5),
        ],
        width: _width,
        height: 23,
      ),
      _borrowers(),
      _collateralAndSketch(),
      _agreement(),
      _signatures(),
    ]);
    final document = pw.Document(
      title: '${_statusLabel.$2} - Loan application - ${customer.fullName}',
      author: 'Cash Loan',
      subject: 'Saved loan application form',
    );
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(_margin, 23, _margin, 25),
        theme: pw.ThemeData.withFont(
          base: pw.Font.ttf(fonts.regular),
          bold: pw.Font.ttf(fonts.bold),
        ),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            parts[0],
            pw.Container(width: _width, height: .7, color: _blue),
            for (final section in parts.skip(1)) ...[
              pw.SizedBox(height: _gap),
              section,
            ],
          ],
        ),
      ),
    );
    return document.save();
  }
}
