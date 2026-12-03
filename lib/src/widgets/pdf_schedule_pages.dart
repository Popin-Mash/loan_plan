import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'workflow.dart';

/// Scrollable schedule pages with a focused view for reading small table cells.
class PdfSchedulePages extends StatefulWidget {
  const PdfSchedulePages({super.key, required this.pages});

  final List<PdfPreviewPageData> pages;

  @override
  State<PdfSchedulePages> createState() => _PdfSchedulePagesState();
}

class _PdfSchedulePagesState extends State<PdfSchedulePages> {
  final _transform = TransformationController();
  final _scroll = ScrollController();
  static const _maxScale = 5.0;
  int? _selected;

  @override
  void didUpdateWidget(covariant PdfSchedulePages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selected != null && _selected! >= widget.pages.length) {
      _selected = null;
      _transform.value = Matrix4.identity();
    }
  }

  @override
  void dispose() {
    _transform.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _open(int? index) {
    _transform.value = Matrix4.identity();
    setState(() => _selected = index);
  }

  String _pageLabel(int index) =>
      workflowText('Page ${index + 1}', 'ទំព័រ ${index + 1}');

  void _scaleTo(Size viewport, double scale) {
    final next = scale.clamp(1.0, _maxScale);
    final center = viewport.center(Offset.zero);
    final anchor = _transform.toScene(center);
    final x = (center.dx - anchor.dx * next).clamp(
      viewport.width * (1 - next),
      0.0,
    );
    final y = (center.dy - anchor.dy * next).clamp(
      viewport.height * (1 - next),
      0.0,
    );
    _transform.value = Matrix4.diagonal3Values(next, next, 1)
      ..setTranslationRaw(x, y, 0);
  }

  @override
  Widget build(BuildContext context) {
    final index = _selected != null && _selected! < widget.pages.length
        ? _selected
        : null;
    return PopScope<void>(
      canPop: index == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selected != null) _open(null);
      },
      child: IndexedStack(
        index: index == null ? 0 : 1,
        sizing: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: index != null,
            child: Scrollbar(
              controller: _scroll,
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                itemCount: widget.pages.length,
                itemBuilder: (context, index) => Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(_pageLabel(index))),
                        TextButton.icon(
                          onPressed: () => _open(index),
                          icon: const Icon(Icons.zoom_in),
                          label: Text(workflowText('Zoom', 'ពង្រីក')),
                        ),
                      ],
                    ),
                    GestureDetector(
                      excludeFromSemantics: true,
                      onTap: () => _open(index),
                      child: AspectRatio(
                        aspectRatio: widget.pages[index].aspectRatio,
                        child: Image(
                          image: widget.pages[index].image,
                          fit: BoxFit.contain,
                          semanticLabel: _pageLabel(index),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
          ),
          if (index != null) _zoomedPage(index),
        ],
      ),
    );
  }

  Widget _zoomedPage(int index) => LayoutBuilder(
    builder: (context, constraints) {
      const toolbarHeight = 48.0;
      final viewport = Size(
        constraints.maxWidth,
        (constraints.maxHeight - toolbarHeight).clamp(0.0, double.infinity),
      );
      return Column(
        children: [
          SizedBox(
            height: toolbarHeight,
            child: ValueListenableBuilder<Matrix4>(
              valueListenable: _transform,
              builder: (context, matrix, _) {
                final scale = matrix.getMaxScaleOnAxis();
                return Row(
                  children: [
                    IconButton(
                      tooltip: workflowText('Close zoom', 'បិទការពង្រីក'),
                      icon: const Icon(Icons.close),
                      onPressed: () => _open(null),
                    ),
                    Expanded(
                      child: Text(
                        _pageLabel(index),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: workflowText('Zoom out', 'បង្រួម'),
                      onPressed: scale > 1.001
                          ? () => _scaleTo(viewport, scale / 1.5)
                          : null,
                      icon: const Icon(Icons.zoom_out),
                    ),
                    IconButton(
                      tooltip: workflowText('Zoom in', 'ពង្រីក'),
                      onPressed: scale < _maxScale
                          ? () => _scaleTo(viewport, scale * 1.5)
                          : null,
                      icon: const Icon(Icons.zoom_in),
                    ),
                    IconButton(
                      tooltip: workflowText('Fit page', 'សមនឹងអេក្រង់'),
                      onPressed: scale > 1.001
                          ? () => _transform.value = Matrix4.identity()
                          : null,
                      icon: const Icon(Icons.fit_screen_outlined),
                    ),
                  ],
                );
              },
            ),
          ),
          Expanded(
            child: InteractiveViewer(
              transformationController: _transform,
              minScale: 1,
              maxScale: _maxScale,
              trackpadScrollCausesScale: true,
              child: SizedBox.expand(
                child: Image(
                  image: widget.pages[index].image,
                  fit: BoxFit.contain,
                  semanticLabel: _pageLabel(index),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
