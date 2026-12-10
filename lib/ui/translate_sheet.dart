import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../core/app_state.dart';
import '../core/text_select.dart';
import '../core/translator.dart';
import 'theme.dart';

/// Petite fenêtre de traduction (feuille en bas de l'écran) pour une sélection.
Future<void> showTranslateSheet(BuildContext context, AppState app, SelectionContext sel) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _TranslateSheet(app: app, sel: sel),
  );
}

enum _Kind { ok, needsModel, error }

class _Outcome {
  const _Outcome(this.kind, {this.translation, this.missing = const [], this.message = ''});
  final _Kind kind;
  final Translation? translation;
  final List<String> missing;
  final String message;
}

class _TranslateSheet extends StatefulWidget {
  const _TranslateSheet({required this.app, required this.sel});
  final AppState app;
  final SelectionContext sel;

  @override
  State<_TranslateSheet> createState() => _TranslateSheetState();
}

class _TranslateSheetState extends State<_TranslateSheet> {
  late Future<_Outcome> _future;
  bool _downloading = false;

  @override
  void initState() {
    super.initState();
    _future = _run();
  }

  Future<_Outcome> _run() async {
    final s = widget.app.settings;
    final from = s.translateFrom, to = s.translateTo;
    if (from == to) {
      return const _Outcome(_Kind.error,
          message: 'La langue du livre et la langue cible sont identiques. Change-les dans les réglages.');
    }
    try {
      final missing = await widget.app.translator.missingModels(from, to);
      if (missing.isNotEmpty) return _Outcome(_Kind.needsModel, missing: missing);
      final t = await widget.app.translator.translate(widget.sel, from: from, to: to);
      return _Outcome(_Kind.ok, translation: t);
    } catch (e) {
      return _Outcome(_Kind.error, message: 'Traduction impossible : $e');
    }
  }

  Future<void> _download(List<String> codes) async {
    setState(() => _downloading = true);
    var ok = true;
    for (final c in codes) {
      try {
        ok = await widget.app.translator.download(c) && ok;
      } catch (_) {
        ok = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _downloading = false;
      _future = ok
          ? _run()
          : Future.value(const _Outcome(_Kind.error,
              message: 'Téléchargement impossible. Vérifie ta connexion puis réessaie.'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppPalette.of(context);
    final s = widget.app.settings;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewPaddingOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '« ${widget.sel.selection} »',
                style: TextStyle(color: pal.sub, fontSize: 15, fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 10),
              FutureBuilder<_Outcome>(
                future: _future,
                builder: (context, snap) {
                  if (_downloading) return _loading('Téléchargement du modèle…');
                  if (snap.connectionState != ConnectionState.done) return _loading('Traduction…');
                  final o = snap.data!;
                  switch (o.kind) {
                    case _Kind.ok:
                      return _result(context, pal, o.translation!);
                    case _Kind.needsModel:
                      return _needsModel(context, pal, o.missing);
                    case _Kind.error:
                      return Text(o.message, style: TextStyle(color: Theme.of(context).colorScheme.error));
                  }
                },
              ),
              const SizedBox(height: 12),
              Text(
                '${translateLanguages[s.translateFrom]} → ${translateLanguages[s.translateTo]} · traduction sur l\'appareil',
                style: TextStyle(color: pal.sub, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loading(String label) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 12),
          Text(label),
        ]),
      );

  Widget _needsModel(BuildContext context, AppPalette pal, List<String> codes) {
    final names = codes.map((c) => translateLanguages[c] ?? c).join(' et ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pour traduire hors ligne, il faut télécharger le modèle de langue ($names, quelques dizaines de Mo). '
            'C\'est le seul moment où l\'appli utilise Internet.'),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => _download(codes),
          icon: const Icon(Icons.download),
          label: const Text('Télécharger'),
        ),
      ],
    );
  }

  Widget _result(BuildContext context, AppPalette pal, Translation t) {
    final base = Theme.of(context).textTheme.bodyMedium!.copyWith(color: pal.text, height: 1.4);
    final sel = widget.sel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SelectableText(
                t.word,
                style: TextStyle(color: pal.accent, fontSize: 24, fontWeight: FontWeight.w700, height: 1.25),
              ),
            ),
            IconButton(
              tooltip: 'Copier',
              icon: const Icon(Icons.copy, size: 20),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: t.word));
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('Copié.'), duration: Duration(seconds: 1)));
              },
            ),
          ],
        ),
        Text(
          t.contextual ? 'Traduit d\'après la phrase' : 'Traduit seul : le contexte n\'a pas pu être appliqué',
          style: TextStyle(color: pal.sub, fontSize: 12),
        ),
        if (!sel.coversSentence) ...[
          const Divider(height: 28),
          Text.rich(TextSpan(style: base, children: [
            TextSpan(text: sel.before),
            TextSpan(text: sel.selection, style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: sel.after),
          ])),
          const SizedBox(height: 8),
          Text.rich(TextSpan(style: base.copyWith(color: pal.sub), children: _sentenceSpans(t))),
        ],
      ],
    );
  }

  List<InlineSpan> _sentenceSpans(Translation t) {
    final a = t.spanStart, b = t.spanEnd;
    if (a == null || b == null || a >= b || b > t.sentence.length) return [TextSpan(text: t.sentence)];
    return [
      TextSpan(text: t.sentence.substring(0, a)),
      TextSpan(text: t.sentence.substring(a, b), style: const TextStyle(fontWeight: FontWeight.w700)),
      TextSpan(text: t.sentence.substring(b)),
    ];
  }
}
