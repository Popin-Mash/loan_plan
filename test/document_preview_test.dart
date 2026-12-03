import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/widgets/document_preview.dart';
import 'package:loan_plan/src/widgets/pdf_schedule_pages.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

void main() {
  testWidgets(
    'schedule download works without raster support on Android',
    (tester) async {
      const downloads = MethodChannel('com.loanplan.loan_plan/pdf_download');
      const printing = MethodChannel('net.nfet.printing');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final requests = <MethodCall>[];
      messenger.setMockMethodCallHandler(printing, (_) async => {});
      messenger.setMockMethodCallHandler(downloads, (call) async {
        requests.add(call);
        return requests.length > 1;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(printing, null);
        messenger.setMockMethodCallHandler(downloads, null);
      });
      final bytes = Uint8List.fromList('%PDF-1.4'.codeUnits);
      await tester.pumpWidget(
        MaterialApp(
          home: DocumentPreview(
            title: 'Repayment schedule PDF',
            fileName: 'LN-001-schedule.pdf',
            format: PdfPageFormat.a4.landscape,
            load: () async => bytes,
            enablePageZoom: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Could not display the PDF preview.'), findsOneWidget);
      final download = find.text('Download PDF');
      await tester.tap(download);
      await tester.pumpAndSettle();
      expect(find.text('PDF saved.'), findsNothing);
      await tester.tap(download);
      await tester.pumpAndSettle();

      expect(find.text('PDF saved.'), findsOneWidget);
      expect(requests, hasLength(2));
      for (final request in requests) {
        expect(request.method, 'savePdf');
        expect(request.arguments['name'], 'LN-001-schedule.pdf');
        expect(request.arguments['bytes'], bytes);
      }
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets('schedule zoom resets and returns to the same page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 440);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    const page = PdfPreviewPageData(
      image: AssetImage('assets/branding/cash_loan_logo.png'),
      width: 1240,
      height: 877,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: PdfSchedulePages(pages: [page, page, page])),
      ),
    );
    final last = find.text('Page 3');
    await tester.scrollUntilVisible(last, 180);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zoom').hitTestable().last);
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);

    final controller = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    final center = tester.getCenter(find.byType(InteractiveViewer));
    final left = await tester.startGesture(center - const Offset(50, 0));
    final right = await tester.startGesture(center + const Offset(50, 0));
    await left.moveBy(const Offset(-35, 0));
    await right.moveBy(const Offset(35, 0));
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    final pinched = controller.value.getMaxScaleOnAxis();
    expect(pinched, greaterThan(1));

    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(pinched));
    await tester.tap(find.byTooltip('Fit page'));
    await tester.pumpAndSettle();
    expect(controller.value.getMaxScaleOnAxis(), 1);
    await tester.tap(find.byTooltip('Close zoom'));
    await tester.pumpAndSettle();
    expect(last.hitTestable(), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('PDF can be shared when the preview cannot render', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    const channel = MethodChannel('net.nfet.printing');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final shareCalls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'printingInfo') {
        return {'canShare': true, 'canPrint': true, 'canRaster': false};
      }
      if (call.method == 'sharePdf') {
        shareCalls.add(call);
        if (shareCalls.length == 1) throw PlatformException(code: 'offline');
        return 1;
      }
      throw MissingPluginException();
    });

    final pdf = Uint8List.fromList('%PDF-1.4'.codeUnits);
    var documents = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DocumentPreview(
          title: 'Loan application PDF',
          fileName: 'test-draft.pdf',
          format: PdfPageFormat.a4,
          load: () async {
            documents++;
            return pdf;
          },
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not display the PDF preview.'), findsOneWidget);
    final share = find.text('Share PDF');
    await tester.tap(share);
    await tester.pumpAndSettle();
    expect(find.text('Could not share the PDF.'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(share);
    await tester.pumpAndSettle();
    expect(shareCalls, hasLength(2));
    expect(shareCalls.last.arguments['name'], 'test-draft.pdf');
    expect(shareCalls.last.arguments['doc'], pdf);
    expect(shareCalls.last.arguments['w'], greaterThan(0));
    expect(documents, 1);
    expect(tester.takeException(), isNull);
  });
}
