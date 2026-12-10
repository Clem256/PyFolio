import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/pdf_tools.dart' as pdf_tools;
import '../config.dart';
import 'actions.dart';
import 'theme.dart';

/// Mêmes réglages que settings_dialog.py, regroupés par section.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final s = app.settings;
    final pal = AppPalette.of(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Réglages')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _section(context, 'Apparence'),
            _choice(context, 'Thème', s.theme, const {'light': 'Clair', 'dark': 'Sombre'}, (v) => s.set('theme', v)),
            _stepper(context, 'Taille du texte', s.fontSize, 8, 16, ' pt', (v) => s.set('font_size', v)),
            _switch('Ombre sous la page', s.shadow, (v) => s.set('shadow', v)),
            _section(context, 'Lecture'),
            _choice(context, 'Mode de lecture', s.readingMode,
                const {'paged': 'Pages (toucher)', 'webtoon': 'Webtoon (défilement)'}, (v) => s.set('reading_mode', v)),
            _choice(context, 'Ajustement', s.fitMode,
                const {'page': 'Page', 'width': 'Largeur', 'zoom': 'Zoom'}, (v) => s.set('fit_mode', v)),
            _switch('Double page', s.isDouble, (v) => s.set('double', v)),
            _switch('Lecture droite vers gauche (mangas)', s.rtl, (v) => s.set('rtl', v)),
            _stepper(context, 'Pas du zoom', s.zoomStep, 5, 50, ' %', (v) => s.set('zoom_step', v)),
            _switch('Masquer les barres à l\'ouverture', s.hideChromeOnOpen, (v) => s.set('hide_chrome_on_open', v)),
            _section(context, 'Navigation'),
            _switch('Toucher les bords pour tourner la page', s.clickNav, (v) => s.set('click_nav', v)),
            _stepper(context, 'Largeur des zones tactiles', s.clickZone, 10, 45, ' %', (v) => s.set('click_zone', v),
                enabled: s.clickNav),
            _switch('La molette tourne les pages', s.wheelTurns, (v) => s.set('wheel_turns', v)),
            _section(context, 'Traduction'),
            _switch('Appui long sur un mot pour le traduire', s.translateEnabled, (v) => s.set('translate_enabled', v)),
            _choice(context, 'Langue du livre', s.translateFrom, translateLanguages, (v) => s.set('translate_from', v)),
            _choice(context, 'Traduire vers', s.translateTo, translateLanguages, (v) => s.set('translate_to', v)),
            _ModelTile(app: app, code: s.translateFrom),
            if (s.translateTo != s.translateFrom) _ModelTile(app: app, code: s.translateTo),
            _section(context, 'Général'),
            _switch('Rouvrir le dernier livre au lancement', s.reopenLast, (v) => s.set('reopen_last', v)),
            ListTile(
              title: const Text('Vider le cache des couvertures'),
              onTap: () async {
                await pdf_tools.clearCoverCache();
                for (final e in app.library.entries()) {
                  app.jobs.enqueue(e.key);
                }
                if (context.mounted) snack(context, 'Cache des couvertures vidé.');
              },
            ),
            ListTile(
              title: const Text('Retirer les livres introuvables'),
              subtitle: Text('Supprime de la bibliothèque les livres dont le fichier n\'existe plus.',
                  style: TextStyle(color: pal.sub)),
              onTap: () {
                app.library.rescan();
                final n = app.library.pruneMissing();
                snack(context, n > 0 ? '$n livre(s) introuvable(s) retiré(s).' : 'Aucun livre introuvable.');
              },
            ),
            ListTile(
              title: const Text('Réinitialiser les réglages'),
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Réinitialiser'),
                    content: const Text('Rétablir tous les réglages par défaut ?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Réinitialiser')),
                    ],
                  ),
                );
                if (ok == true) {
                  s.reset(const ['theme', 'font_size', 'shadow', 'reading_mode', 'fit_mode', 'double', 'rtl', 'zoom_step',
                    'hide_chrome_on_open', 'click_nav', 'click_zone', 'wheel_turns', 'reopen_last']);
                }
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.lock_outline, size: 16, color: pal.sub),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Les pages sont rendues en images : aucun script du PDF n\'est exécuté.',
                      style: TextStyle(color: pal.sub, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(t, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
      );

  Widget _switch(String label, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(title: Text(label), value: value, onChanged: onChanged);

  Widget _choice(BuildContext context, String label, String value, Map<String, String> items, ValueChanged<String> onChanged) =>
      ListTile(
        title: Text(label),
        trailing: DropdownButton<String>(
          value: value,
          underline: const SizedBox.shrink(),
          items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      );

  Widget _stepper(BuildContext context, String label, int value, int lo, int hi, String suffix,
          ValueChanged<int> onChanged, {bool enabled = true}) =>
      ListTile(
        enabled: enabled,
        title: Text(label),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.remove),
              onPressed: enabled && value > lo ? () => onChanged(value - 1) : null,
            ),
            SizedBox(width: 56, child: Text('$value$suffix', textAlign: TextAlign.center)),
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: enabled && value < hi ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
      );
}

/// État d'un modèle de langue (téléchargé ou non), avec téléchargement et suppression.
class _ModelTile extends StatefulWidget {
  const _ModelTile({required this.app, required this.code});
  final AppState app;
  final String code;

  @override
  State<_ModelTile> createState() => _ModelTileState();
}

class _ModelTileState extends State<_ModelTile> {
  bool _busy = false;
  int _rev = 0;

  Future<void> _toggle(bool downloaded) async {
    final name = translateLanguages[widget.code] ?? widget.code;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(downloaded ? 'Supprimer le modèle $name ?' : 'Télécharger le modèle $name ?'),
        content: Text(downloaded
            ? 'La traduction depuis ou vers cette langue ne marchera plus hors ligne.'
            : 'Quelques dizaines de Mo. L\'appli utilise Internet uniquement pour ce téléchargement.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(downloaded ? 'Supprimer' : 'Télécharger')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      if (downloaded) {
        await widget.app.translator.delete(widget.code);
      } else {
        final done = await widget.app.translator.download(widget.code);
        if (!done && mounted) snack(context, 'Téléchargement impossible. Vérifie ta connexion.');
      }
    } catch (e) {
      if (mounted) snack(context, 'Erreur : $e');
    }
    if (mounted) setState(() {
      _busy = false;
      _rev++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppPalette.of(context);
    final name = translateLanguages[widget.code] ?? widget.code;
    return FutureBuilder<bool>(
      key: ValueKey('${widget.code}-$_rev'),
      future: widget.app.translator.isDownloaded(widget.code).catchError((Object _) => false),
      builder: (context, snap) {
        final downloaded = snap.data == true;
        return ListTile(
          title: Text('Modèle $name'),
          subtitle: Text(
            snap.connectionState != ConnectionState.done ? '…' : (downloaded ? 'Téléchargé (hors ligne)' : 'Non téléchargé'),
            style: TextStyle(color: pal.sub),
          ),
          trailing: _busy
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(downloaded ? Icons.delete_outline : Icons.download),
          onTap: _busy || snap.connectionState != ConnectionState.done ? null : () => _toggle(downloaded),
        );
      },
    );
  }
}
