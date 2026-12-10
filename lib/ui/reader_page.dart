import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';

import '../config.dart';
import '../core/app_state.dart';
import '../core/reader_state.dart';
import '../core/settings.dart';
import '../core/text_select.dart';
import 'actions.dart';
import 'page_text_layer.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'translate_sheet.dart';

/// Lecteur : une page (ou une double page) à la fois, comme la version bureau.
///
/// - toucher le bord gauche/droit : page précédente/suivante (inversé en droite-à-gauche) ;
/// - toucher le centre : afficher/masquer les barres ; double toucher au centre : zoom x2 / page entière ;
/// - pincement : zoom ; glisser : déplacement ; balayage horizontal : tourner la page ;
/// - la page est dessinée par PDFium (pdfrx) en texture : aucun script du PDF n'est exécuté.
class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key, required this.app, required this.path, required this.document});

  final AppState app;
  final String path;
  final PdfDocument document;

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late final ReaderState _st;
  final FocusNode _focus = FocusNode();

  bool _chrome = true;
  double? _drag; // valeur du curseur pendant le glissement

  // Position (coin haut-gauche du contenu dans la zone visible) et échelle courante.
  Offset _pos = Offset.zero;
  double _curScale = 1;
  Size _vp = Size.zero;
  Size _content = Size.zero;
  String _fit = 'page';
  String _mode = 'paged';

  // Mode webtoon
  ScrollController? _webCtrl;
  List<double> _webOffsets = const [0];
  double _webW = 0;

  // Geste en cours
  Offset _f0 = Offset.zero, _lastFocal = Offset.zero, _livePan = Offset.zero;
  double _live = 1;
  bool _multi = false, _atL = true, _atR = true;
  double _swipe = 0;

  // Double toucher au centre
  Timer? _tapTimer;
  DateTime _lastTap = DateTime.fromMillisecondsSinceEpoch(0);
  Offset _lastTapPos = Offset.zero;

  // Molette
  double _wheelAcc = 0;
  DateTime _wheelLast = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _wheelFlip = DateTime.fromMillisecondsSinceEpoch(0);

  AppState get app => widget.app;
  PdfDocument get _doc => widget.document;
  bool get _webtoon => app.settings.readingMode == 'webtoon';

  @override
  void initState() {
    super.initState();
    final n = _doc.pages.length;
    final saved = (app.library.info(widget.path)['page'] as int);
    _st = ReaderState(pageCount: n, page: math.min(saved, n - 1), isDouble: app.settings.isDouble && app.settings.readingMode == 'paged');
    _fit = app.settings.fitMode;
    _mode = app.settings.readingMode;
    _chrome = !app.settings.hideChromeOnOpen;
    app.library.setPage(widget.path, _st.page);
    app.settings.addListener(_onSettings);
  }

  @override
  void dispose() {
    app.settings.removeListener(_onSettings);
    _tapTimer?.cancel();
    _webCtrl?.dispose();
    _focus.dispose();
    app.storage.flush();
    _doc.dispose();
    super.dispose();
  }

  void _onSettings() {
    if (!mounted) return;
    final s = app.settings;
    if (s.readingMode != _mode) {
      _mode = s.readingMode;
      _webCtrl?.dispose();
      _webCtrl = null;
      _pos = Offset.zero;
    }
    final wantDouble = s.isDouble && s.readingMode == 'paged';
    if (wantDouble != _st.isDouble) {
      _st.isDouble = wantDouble;
      _st.go(_st.page);
      app.library.setPage(widget.path, _st.page);
      _pos = Offset.zero;
    }
    if (s.fitMode != _fit) {
      _fit = s.fitMode;
      _pos = Offset.zero;
    }
    setState(() {});
  }

  // ---------------------------------------------------------------- navigation

  void _go(int p) {
    _st.go(p);
    app.library.setPage(widget.path, _st.page);
    if (_webtoon) {
      setState(() => _drag = null);
      _webJump(_st.page);
      return;
    }
    setState(() {
      _pos = Offset.zero;
      _live = 1;
      _drag = null;
    });
  }

  void _next() {
    if (_st.hasNext) _go(_st.nextIndex());
  }

  void _prev() {
    if (_st.hasPrev) _go(_st.prevIndex());
  }

  /// +1 = page suivante, -1 = précédente (indépendant du sens de lecture).
  void _turn(int dir) {
    if (_webtoon) {
      // Webtoon : on fait défiler d'environ un écran.
      final c = _webCtrl;
      if (c != null && c.hasClients) {
        final target = (c.offset + dir * _vp.height * 0.85).clamp(0.0, c.position.maxScrollExtent).toDouble();
        c.animateTo(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
      return;
    }
    dir > 0 ? _next() : _prev();
  }

  // ---------------------------------------------------------------- traduction

  Future<void> _onTextSelected(SelectionContext c) async {
    if (!mounted) return;
    _tapTimer?.cancel();
    await showTranslateSheet(context, app, c);
  }

  // ---------------------------------------------------------------- webtoon

  double _webOffset(int page) => _webOffsets[page.clamp(0, _webOffsets.length - 2).toInt()];

  void _webJump(int page) {
    final c = _webCtrl;
    if (c == null || !c.hasClients) return;
    c.jumpTo(math.min(_webOffset(page), c.position.maxScrollExtent));
  }

  /// Met à jour la page courante (et la progression) d'après la position de défilement.
  void _onWebScroll() {
    final c = _webCtrl;
    if (c == null || !c.hasClients || _webOffsets.length < 2) return;
    final ref = c.offset + _vp.height * 0.3;
    var lo = 0, hi = _st.pageCount - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_webOffsets[mid] <= ref) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    if (c.offset >= c.position.maxScrollExtent - 1) lo = _st.pageCount - 1;
    if (lo != _st.page) {
      _st.page = lo;
      app.library.setPage(widget.path, lo);
      setState(() {});
    }
  }

  Widget _webtoonView(Size vp, Settings s) {
    final w = vp.width;
    final pages = _doc.pages;
    final heights = [for (final p in pages) p.height * w / p.width];
    final offs = <double>[0];
    for (final h in heights) {
      offs.add(offs.last + h);
    }
    _webOffsets = offs;
    if (_webCtrl == null) {
      _webCtrl = ScrollController(initialScrollOffset: offs[_st.page]);
    } else if (_webW != 0 && (_webW - w).abs() > 0.5) {
      // Largeur modifiée (rotation) : on se replace sur la même page.
      final page = _st.page;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _webJump(page);
      });
    }
    _webW = w;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n is ScrollUpdateNotification || n is ScrollEndNotification) _onWebScroll();
        return false;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => setState(() => _chrome = !_chrome),
        child: ListView.builder(
          controller: _webCtrl,
          itemCount: pages.length,
          cacheExtent: vp.height,
          itemBuilder: (_, i) => SizedBox(
            width: w,
            height: heights[i],
            child: PageTextLayer(
              page: pages[i],
              size: Size(w, heights[i]),
              enabled: s.translateEnabled,
              onSelected: _onTextSelected,
              child: PdfPageView(
                document: _doc,
                pageNumber: i + 1,
                maximumDpi: math.max(72.0, 72.0 * (w / pages[i].width) * dpr),
                backgroundColor: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- zoom

  void _setZoomMode(double zoom) {
    final s = app.settings;
    zoom = zoom.clamp(ranges['zoom']![0], ranges['zoom']![1]).toDouble();
    s.set('zoom', zoom, notify: false);
    _fit = 'zoom'; // évite la remise à zéro de la position dans _onSettings
    if (s.fitMode != 'zoom') {
      s.set('fit_mode', 'zoom');
    } else {
      setState(() {});
    }
  }

  void _zoomBy(int dir) {
    final s = app.settings;
    final step = 1 + s.zoomStep / 100;
    final base = s.fitMode == 'zoom' ? s.zoom : _curScale;
    _setZoomMode(base * (dir > 0 ? step : 1 / step));
  }

  /// Place le contenu pour que le point `focal` (coordonnées de la zone visible) reste fixe
  /// quand la taille passe de `_content` à `_content * ratio`.
  void _keepFocal(Offset focal, double ratio, {Offset shift = Offset.zero}) {
    final old = _place(_vp, _content);
    final fx = _content.width == 0 ? 0.5 : (focal.dx - old.dx) / _content.width;
    final fy = _content.height == 0 ? 0.5 : (focal.dy - old.dy) / _content.height;
    final nw = _content.width * ratio, nh = _content.height * ratio;
    _pos = Offset(focal.dx + shift.dx - fx * nw, focal.dy + shift.dy - fy * nh);
  }

  void _doubleTap(Offset at) {
    if (app.settings.fitMode != 'zoom') {
      _keepFocal(at, 2.0);
      _setZoomMode(_curScale * 2);
    } else {
      _fit = 'page';
      app.settings.set('fit_mode', 'page');
      _pos = Offset.zero;
    }
  }

  // ---------------------------------------------------------------- gestes

  /// Position réelle du contenu : centré s'il tient dans la zone, sinon borné.
  Offset _place(Size vp, Size c) {
    double axis(double content, double view, double cur) =>
        content <= view ? (view - content) / 2 : cur.clamp(view - content, 0.0).toDouble();
    return Offset(axis(c.width, vp.width, _pos.dx), axis(c.height, vp.height, _pos.dy));
  }

  void _onTapUp(TapUpDetails d) {
    final s = app.settings;
    final x = d.localPosition.dx / math.max(1, _vp.width);
    if (s.clickNav) {
      final z = s.clickZone / 100;
      if (x < z) {
        _turn(s.rtl ? 1 : -1);
        return;
      }
      if (x > 1 - z) {
        _turn(s.rtl ? -1 : 1);
        return;
      }
    }
    final now = DateTime.now();
    if (now.difference(_lastTap) < const Duration(milliseconds: 300)) {
      _tapTimer?.cancel();
      _lastTap = DateTime.fromMillisecondsSinceEpoch(0);
      _doubleTap(_lastTapPos);
      return;
    }
    _lastTap = now;
    _lastTapPos = d.localPosition;
    _tapTimer?.cancel();
    _tapTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _chrome = !_chrome);
    });
  }

  void _onScaleStart(ScaleStartDetails d) {
    _f0 = d.localFocalPoint;
    _lastFocal = d.localFocalPoint;
    _live = 1;
    _livePan = Offset.zero;
    _multi = false;
    _swipe = 0;
    final p = _place(_vp, _content);
    _atL = _content.width <= _vp.width + 1 || p.dx >= -1;
    _atR = _content.width <= _vp.width + 1 || p.dx <= _vp.width - _content.width + 1;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount >= 2) {
      _multi = true;
      // Bornes : le zoom final doit rester dans [0.2 ; 6].
      final lo = 0.2 / _curScale, hi = 6.0 / _curScale;
      setState(() {
        _live = d.scale.clamp(lo, hi).toDouble();
        _livePan = d.localFocalPoint - _f0;
      });
    } else if (!_multi) {
      final delta = d.localFocalPoint - _lastFocal;
      _swipe += delta.dx;
      setState(() => _pos = _place(_vp, _content) + delta);
    }
    _lastFocal = d.localFocalPoint;
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_multi) {
      final ratio = _live, pan = _livePan, f0 = _f0;
      _live = 1;
      _livePan = Offset.zero;
      _multi = false;
      if ((ratio - 1).abs() > 0.02) {
        _keepFocal(f0, ratio, shift: pan);
        _setZoomMode(_curScale * ratio);
      } else {
        setState(() {});
      }
      return;
    }
    final threshold = _vp.width * 0.18;
    if (_swipe.abs() > threshold) {
      final forward = _swipe < 0; // doigt vers la gauche = page suivante (sens normal)
      final canTurn = forward ? _atR : _atL;
      if (canTurn) _turn(forward != app.settings.rtl ? 1 : -1);
    }
  }

  void _onPointerSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final s = app.settings;
    final dy = -e.scrollDelta.dy; // sens « molette vers le haut = positif », comme Qt
    if (HardwareKeyboard.instance.isControlPressed) {
      _zoomBy(dy > 0 ? 1 : -1);
      return;
    }
    final free = _content.height <= _vp.height + 1;
    if (free && s.wheelTurns) {
      final now = DateTime.now();
      if (now.difference(_wheelLast) > const Duration(milliseconds: 400)) _wheelAcc = 0;
      _wheelLast = now;
      _wheelAcc += dy;
      if (_wheelAcc.abs() >= 40 && now.difference(_wheelFlip) > const Duration(milliseconds: 300)) {
        _turn(_wheelAcc > 0 ? -1 : 1);
        _wheelAcc = 0;
        _wheelFlip = now;
      }
    } else {
      setState(() => _pos = _place(_vp, _content) + Offset(0, dy));
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final rtl = app.settings.rtl;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (k == LogicalKeyboardKey.arrowRight) {
      _turn(rtl ? -1 : 1);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _turn(rtl ? 1 : -1);
    } else if (k == LogicalKeyboardKey.pageDown || k == LogicalKeyboardKey.space) {
      _turn(1);
    } else if (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.backspace) {
      _turn(-1);
    } else if (k == LogicalKeyboardKey.home) {
      _go(0);
    } else if (k == LogicalKeyboardKey.end) {
      _go(_st.pageCount - 1);
    } else if (ctrl && (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add)) {
      _zoomBy(1);
    } else if (ctrl && k == LogicalKeyboardKey.minus) {
      _zoomBy(-1);
    } else if (k == LogicalKeyboardKey.keyT) {
      _showToc();
    } else if (k == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---------------------------------------------------------------- table des matières

  Future<void> _showToc() async {
    final pal = AppPalette.of(context);
    final outline = _doc.loadOutline().catchError((Object _) => <PdfOutlineNode>[]);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (ctx, scroll) => FutureBuilder<List<PdfOutlineNode>>(
          future: outline,
          builder: (ctx, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final flat = <(int, PdfOutlineNode)>[];
            void walk(List<PdfOutlineNode> l, int lvl) {
              for (final n in l) {
                flat.add((lvl, n));
                walk(n.children, lvl + 1);
              }
            }

            walk(snap.data ?? const [], 0);
            if (flat.isEmpty) {
              return Center(child: Text('Ce PDF n\'a pas de table des matières.', style: TextStyle(color: pal.sub)));
            }
            var cur = -1;
            for (var i = 0; i < flat.length; i++) {
              final pg = (flat[i].$2.dest?.pageNumber ?? 1) - 1;
              if (pg <= _st.page) cur = i;
            }
            return ListView.builder(
              controller: scroll,
              itemCount: flat.length,
              itemBuilder: (_, i) {
                final (lvl, node) = flat[i];
                final pg = math.max((node.dest?.pageNumber ?? 1) - 1, 0);
                final title = node.title.trim().isEmpty ? '—' : node.title.trim();
                return ListTile(
                  contentPadding: EdgeInsets.only(left: 16.0 + lvl * 16, right: 16),
                  dense: true,
                  selected: i == cur,
                  title: Text(title),
                  trailing: Text('${pg + 1}', style: TextStyle(color: pal.sub)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _go(pg);
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- interface

  @override
  Widget build(BuildContext context) {
    final pal = AppPalette.of(context);
    final s = app.settings;
    return Scaffold(
      backgroundColor: pal.canvas,
      body: SafeArea(
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Column(
            children: [
              if (_chrome) _topBar(pal),
              Expanded(key: const ValueKey('viewport'), child: LayoutBuilder(builder: (ctx, box) => _viewport(ctx, box.biggest, pal, s))),
              if (_chrome) _bottomBar(pal),
            ],
          ),
        ),
      ),
    );
  }

  Widget _viewport(BuildContext context, Size vp, AppPalette pal, Settings s) {
    _vp = vp;
    if (_webtoon) return _webtoonView(vp, s);
    final spread = _st.spread();
    final pages = [for (final i in spread) _doc.pages[i]];
    final totalW = pages.fold<double>(0, (a, p) => a + p.width);
    final maxH = pages.fold<double>(0, (a, p) => math.max(a, p.height));
    const m = pageMargin;

    final scale = computeScale(_fit, s.zoom, math.max(60, vp.width - 2 * m),
        math.max(60, vp.height - 2 * m), totalW, maxH);
    _curScale = scale;
    final content = Size(totalW * scale + 2 * m, maxH * scale + 2 * m);
    _content = content;
    final at = _place(vp, content);

    // En zoom élevé on baisse la résolution de rendu (jamais le zoom affiché) pour rester sous le plafond.
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final eff = limitDpr(dpr, scale, totalW, maxH, maxRenderPixels);
    final maxDpi = math.max(72.0, 72.0 * scale * eff);

    var order = [for (var i = 0; i < pages.length; i++) i];
    if (s.rtl && order.length > 1) order = order.reversed.toList();

    final pageWidgets = [
      for (final i in order)
        SizedBox(
          width: pages[i].width * scale,
          height: pages[i].height * scale,
          child: PageTextLayer(
            page: pages[i],
            size: Size(pages[i].width * scale, pages[i].height * scale),
            enabled: s.translateEnabled,
            onSelected: _onTextSelected,
            child: PdfPageView(
              document: _doc,
              pageNumber: spread[i] + 1,
              maximumDpi: maxDpi,
              backgroundColor: Colors.white,
              decoration: s.shadow
                  ? const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 14, offset: Offset(0, 3))])
                  : null,
            ),
          ),
        ),
    ];

    // Transformation « live » pendant un pincement (aperçu fluide, rendu net au relâchement).
    final f = _f0;
    final liveMatrix = Matrix4.translationValues(_livePan.dx, _livePan.dy, 0) *
        Matrix4.translationValues(f.dx, f.dy, 0) *
        Matrix4.diagonal3Values(_live, _live, 1) *
        Matrix4.translationValues(-f.dx, -f.dy, 0);

    return Listener(
      onPointerSignal: _onPointerSignal,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: _onTapUp,
        onScaleStart: _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onScaleEnd: _onScaleEnd,
        child: ClipRect(
          child: SizedBox.expand(
            child: Transform(
              transform: liveMatrix,
              child: RepaintBoundary(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: at.dx,
                      top: at.dy,
                      width: content.width,
                      height: content.height,
                      child: Padding(
                        padding: const EdgeInsets.all(m),
                        child: Row(mainAxisSize: MainAxisSize.min, children: pageWidgets),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(AppPalette pal) {
    final s = app.settings;
    return Material(
      color: pal.panel,
      child: Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.border))),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        height: 52,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Bibliothèque',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: Text(
                app.library.title(widget.path),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(tooltip: 'Table des matières', icon: const Icon(Icons.toc), onPressed: _showToc),
            if (!_webtoon) IconButton(tooltip: 'Zoom −', icon: const Icon(Icons.zoom_out), onPressed: () => _zoomBy(-1)),
            if (!_webtoon) IconButton(tooltip: 'Zoom +', icon: const Icon(Icons.zoom_in), onPressed: () => _zoomBy(1)),
            PopupMenuButton<String>(
              tooltip: 'Affichage',
              onSelected: (v) {
                switch (v) {
                  case 'webtoon':
                    s.set('reading_mode', s.readingMode == 'webtoon' ? 'paged' : 'webtoon');
                  case 'page':
                    s.set('fit_mode', 'page');
                  case 'width':
                    s.set('fit_mode', 'width');
                  case 'double':
                    s.set('double', !s.isDouble);
                  case 'rtl':
                    s.set('rtl', !s.rtl);
                  case 'clean':
                    exportCleanCopy(context, app, widget.path);
                  case 'settings':
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsPage(app: app)));
                }
              },
              itemBuilder: (_) => [
                CheckedPopupMenuItem(value: 'webtoon', checked: s.readingMode == 'webtoon', child: const Text('Mode webtoon (défilement)')),
                const PopupMenuDivider(),
                CheckedPopupMenuItem(value: 'page', checked: s.fitMode == 'page', child: const Text('Page entière')),
                CheckedPopupMenuItem(value: 'width', checked: s.fitMode == 'width', child: const Text('Largeur')),
                CheckedPopupMenuItem(value: 'double', checked: s.isDouble, child: const Text('Double page')),
                CheckedPopupMenuItem(value: 'rtl', checked: s.rtl, child: const Text('Droite vers gauche')),
                const PopupMenuDivider(),
                const PopupMenuItem(value: 'clean', child: Text('Exporter une copie nettoyée…')),
                const PopupMenuItem(value: 'settings', child: Text('Réglages…')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(AppPalette pal) {
    final n = _st.pageCount;
    final value = (_drag ?? (_st.page + 1).toDouble()).clamp(1.0, math.max(2, n).toDouble()).toDouble();
    final label = _drag != null
        ? '${_drag!.round()} / $n'
        : '${_st.spread().map((i) => i + 1).join(' – ')} / $n';
    return Material(
      color: pal.panel,
      child: Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: pal.border))),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        height: 52,
        child: Row(
          children: [
            IconButton(icon: const Icon(Icons.chevron_left), tooltip: 'Page précédente', onPressed: _st.hasPrev ? _prev : null),
            Expanded(
              child: Slider(
                min: 1,
                max: math.max(2, n).toDouble(),
                value: value,
                onChanged: n > 1 ? (v) => setState(() => _drag = v) : null,
                onChangeEnd: (v) => _go(v.round() - 1),
              ),
            ),
            IconButton(icon: const Icon(Icons.chevron_right), tooltip: 'Page suivante', onPressed: _st.hasNext ? _next : null),
            SizedBox(
              width: 76,
              child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: pal.sub, fontSize: 13)),
            ),
            Tooltip(
              message: 'Les pages sont rendues en images : aucun script du PDF n\'est exécuté.',
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(Icons.lock_outline, size: 18, color: pal.sub),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
