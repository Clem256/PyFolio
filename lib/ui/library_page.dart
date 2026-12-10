import 'dart:io';

import 'package:flutter/material.dart';

import '../config.dart';
import '../core/app_state.dart';
import '../core/library.dart';
import '../core/pdf_tools.dart' as pdf_tools;
import 'actions.dart';
import 'settings_page.dart';
import 'theme.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key, required this.app});
  final AppState app;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _search = TextEditingController();
  String _query = '';

  AppState get app => widget.app;

  @override
  void initState() {
    super.initState();
    app.library.rescan();
    // Les livres déjà présents mais sans couverture (import interrompu) sont repris en tâche de fond.
    for (final e in app.library.entries()) {
      if (!pdf_tools.coverFile(e.key).existsSync()) app.jobs.enqueue(e.key);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (app.storage.recoveredFrom != null) {
        snack(context, 'data.json était illisible : il a été mis de côté (${app.storage.recoveredFrom!.path.split('/').last}).');
      }
      final last = app.library.lastOpened();
      if (app.settings.reopenLast && last != null) {
        await openBook(context, app, last);
        if (mounted) setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(String path) async {
    await openBook(context, app, path);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pal = AppPalette.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.library, app.settings]),
      builder: (context, _) {
        final entries = app.library.entries(sort: app.settings.sort, text: _query);
        final total = app.library.count();
        return Scaffold(
          appBar: AppBar(
            title: const Text('PyFolio', style: TextStyle(fontWeight: FontWeight.w700)),
            actions: [
              IconButton(
                tooltip: 'Réglages',
                icon: const Icon(Icons.tune),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => SettingsPage(app: app)),
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => addBooks(context, app),
            icon: const Icon(Icons.add),
            label: const Text('Ajouter un PDF'),
          ),
          body: total == 0
              ? _empty(pal)
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: TextField(
                        controller: _search,
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Rechercher un livre…',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Row(
                        children: [
                          for (final (v, label) in const [
                            (sortRecent, 'Récents'),
                            (sortTitle, 'Titre'),
                            (sortProgress, 'Progression'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(label),
                                selected: app.settings.sort == v,
                                showCheckmark: false,
                                onSelected: (_) => app.settings.set('sort', v),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: entries.isEmpty
                          ? Center(child: Text('Aucun résultat.', style: TextStyle(color: pal.sub)))
                          : GridView.builder(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 190,
                                mainAxisExtent: 300,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                              ),
                              itemCount: entries.length,
                              itemBuilder: (_, i) => _BookCard(
                                app: app,
                                path: entries[i].key,
                                info: entries[i].value,
                                onOpen: () => _open(entries[i].key),
                              ),
                            ),
                    ),
                  ],
                ),
        );
      },
    );
  }

  Widget _empty(AppPalette pal) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.menu_book_outlined, size: 72, color: pal.sub),
              const SizedBox(height: 16),
              Text('Ta bibliothèque est vide', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                'Ajoute un PDF depuis ton téléphone. Il est copié dans le stockage privé de l\'appli.',
                textAlign: TextAlign.center,
                style: TextStyle(color: pal.sub),
              ),
            ],
          ),
        ),
      );
}

class _BookCard extends StatelessWidget {
  const _BookCard({required this.app, required this.path, required this.info, required this.onOpen});

  final AppState app;
  final String path;
  final Map<String, dynamic> info;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final pal = AppPalette.of(context);
    final frac = progressFraction(info);
    final pages = info['pages'] as int;
    final page = info['page'] as int;
    final cover = pdf_tools.coverFile(path);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: Material(
                  color: pal.canvas,
                  elevation: 3,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onOpen,
                    child: cover.existsSync()
                        ? Image.file(
                            cover,
                            key: ValueKey('$path-${app.library.coverVersion}'),
                            fit: BoxFit.cover,
                            cacheWidth: 400,
                            gaplessPlayback: true,
                            errorBuilder: (_, __, ___) => Icon(Icons.picture_as_pdf_outlined, color: pal.sub, size: 40),
                          )
                        : Center(child: Icon(Icons.picture_as_pdf_outlined, color: pal.sub, size: 40)),
                  ),
                ),
              ),
              if (pages > 0 && page == 0)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: pal.accent, borderRadius: BorderRadius.circular(10)),
                    child: Text('Nouveau', style: TextStyle(color: pal.onAccent, fontSize: 11, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                app.library.title(path),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            SizedBox(
              width: 32,
              height: 24,
              child: PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                iconSize: 20,
                tooltip: 'Options',
                onSelected: (v) => _menu(context, v),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Renommer')),
                  PopupMenuItem(value: 'reset', child: Text('Remettre à zéro')),
                  PopupMenuItem(value: 'clean', child: Text('Exporter une copie nettoyée')),
                  PopupMenuItem(value: 'remove', child: Text('Retirer de la bibliothèque')),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: frac, minHeight: 4, backgroundColor: pal.border, color: pal.accent),
        ),
        const SizedBox(height: 4),
        Text(
          pages == 0
              ? 'Analyse…'
              : frac > 0
                  ? '${(frac * 100).round()} % · p. ${page + 1} / $pages'
                  : '$pages pages',
          style: TextStyle(color: pal.sub, fontSize: 12),
        ),
      ],
    );
  }

  Future<void> _menu(BuildContext context, String action) async {
    switch (action) {
      case 'rename':
        final ctrl = TextEditingController(text: app.library.title(path));
        final name = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Renommer'),
            content: TextField(controller: ctrl, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
              FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('OK')),
            ],
          ),
        );
        if (name != null && name.trim().isNotEmpty) app.library.rename(path, name.trim());
      case 'reset':
        app.library.resetProgress(path);
      case 'clean':
        await exportCleanCopy(context, app, path);
      case 'remove':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Retirer ce livre ?'),
            content: Text('« ${app.library.title(path)} » sera supprimé de cet appareil.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Retirer')),
            ],
          ),
        );
        if (ok == true) await removeBook(app, path);
    }
  }
}
