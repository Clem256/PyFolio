import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../core/text_select.dart';

/// Couche de sélection posée sur une page : appui long sur un mot pour le sélectionner,
/// puis glisser pour étendre la sélection à plusieurs mots. Au relâchement, `onSelected`
/// reçoit la sélection et sa phrase ; la surbrillance disparaît quand `onSelected` se termine.
///
/// Le texte et la position des caractères viennent de PDFium (loadStructuredText).
class PageTextLayer extends StatefulWidget {
  const PageTextLayer({
    super.key,
    required this.page,
    required this.size,
    required this.enabled,
    required this.onSelected,
    required this.child,
  });

  final PdfPage page;

  /// Taille d'affichage de la page en pixels logiques.
  final Size size;
  final bool enabled;
  final Future<void> Function(SelectionContext) onSelected;
  final Widget child;

  @override
  State<PageTextLayer> createState() => _PageTextLayerState();
}

class _PageTextLayerState extends State<PageTextLayer> {
  PdfPageText? _text;
  List<Rect> _rects = const [];
  Size _rectsFor = Size.zero;
  int? _a, _b; // sélection [a, b[
  int _anchorA = 0, _anchorB = 0;
  bool _pressing = false;

  Future<bool> _ensureText() async {
    if (_text != null) return true;
    try {
      _text = await widget.page.loadStructuredText();
    } catch (_) {
      return false;
    }
    return mounted;
  }

  void _ensureRects() {
    final t = _text;
    if (t == null) return;
    if (_rectsFor == widget.size && _rects.isNotEmpty) return;
    _rects = [for (final r in t.charRects) r.toRect(page: widget.page, scaledPageSize: widget.size)];
    _rectsFor = widget.size;
  }

  (int, int)? _wordAt(int i) {
    final t = _text!.fullText;
    return wordRangeAt(t, i) ?? wordRangeAt(t, i - 1) ?? wordRangeAt(t, i + 1);
  }

  Future<void> _start(LongPressStartDetails d) async {
    _pressing = true;
    if (!await _ensureText() || !_pressing) return;
    _ensureRects();
    final i = nearestChar(_rects, d.localPosition);
    if (i == null) return;
    final w = _wordAt(i);
    if (w == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _anchorA = w.$1;
      _anchorB = w.$2;
      _a = w.$1;
      _b = w.$2;
    });
  }

  void _move(LongPressMoveUpdateDetails d) {
    if (_a == null || _text == null) return;
    final i = nearestChar(_rects, d.localPosition, maxDist: 60);
    if (i == null) return;
    final w = _wordAt(i);
    if (w == null) return;
    final a = math.min(_anchorA, w.$1), b = math.max(_anchorB, w.$2);
    if (a != _a || b != _b) setState(() {
      _a = a;
      _b = b;
    });
  }

  Future<void> _end(LongPressEndDetails d) async {
    _pressing = false;
    final a = _a, b = _b, t = _text;
    if (a == null || b == null || t == null) return;
    final ctx = buildContext(t.fullText, a, b);
    if (ctx.selection.isNotEmpty) await widget.onSelected(ctx);
    if (mounted) setState(() => _a = _b = null);
  }

  void _cancel() {
    _pressing = false;
    if (_a != null) setState(() => _a = _b = null);
  }

  List<Rect> _selectionRects() {
    final a = _a, b = _b;
    if (a == null || b == null || _text == null) return const [];
    _ensureRects();
    return [
      for (var k = a; k < b && k < _rects.length; k++)
        if (!_rects[k].isEmpty) _rects[k],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selectionRects();
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onLongPressStart: widget.enabled ? _start : null,
      onLongPressMoveUpdate: widget.enabled ? _move : null,
      onLongPressEnd: widget.enabled ? _end : null,
      onLongPressCancel: widget.enabled ? _cancel : null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (sel.isNotEmpty)
            Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _SelectionPainter(sel)))),
        ],
      ),
    );
  }
}

class _SelectionPainter extends CustomPainter {
  _SelectionPainter(this.rects);
  final List<Rect> rects;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x598190FF);
    for (final r in rects) {
      canvas.drawRect(r.inflate(1), paint);
    }
  }

  @override
  bool shouldRepaint(_SelectionPainter old) => old.rects != rects;
}
