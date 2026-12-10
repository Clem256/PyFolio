import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../config.dart';
import '../core/app_state.dart';
import '../core/pdf_tools.dart' as pdf_tools;
import 'reader_page.dart';

void snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<String?> askPassword(BuildContext context, {bool retry = false}) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('PDF protégé'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (retry)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Mot de passe incorrect.', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
            ),
          TextField(
            controller: ctrl,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Mot de passe'),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Ouvrir')),
      ],
    ),
  );
}

/// Ouvre un livre : mot de passe si besoin, vérifications, puis lecteur.
Future<void> openBook(BuildContext context, AppState app, String path) async {
  final nav = Navigator.of(context);
  var tries = 0;
  PdfDocument doc;
  try {
    doc = await pdf_tools.openDocument(path, passwordProvider: () async {
      if (!context.mounted) return null;
      return askPassword(context, retry: tries++ > 0);
    });
  } catch (e) {
    if (context.mounted) {
      snack(context, pdf_tools.looksLikePasswordError(e)
          ? 'Mot de passe incorrect ou saisie annulée.'
          : 'Impossible d\'ouvrir le fichier : $e');
    }
    return;
  }
  if (doc.pages.isEmpty) {
    await doc.dispose();
    if (context.mounted) snack(context, 'Ce PDF ne contient aucune page.');
    return;
  }
  final reg = app.library.register(path);
  app.library.markOpened(reg, doc.pages.length);
  if (!context.mounted) {
    await doc.dispose();
    return;
  }
  await nav.push(MaterialPageRoute<void>(
    builder: (_) => ReaderPage(app: app, path: reg, document: doc),
  ));
  app.library.rescan();
}

/// Sélecteur de fichiers (Storage Access Framework sur Android, Fichiers sur iOS),
/// copie dans le dossier privé de l'appli, puis ajout à la bibliothèque.
Future<void> addBooks(BuildContext context, AppState app) async {
  final res = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['pdf'],
    allowMultiple: true,
  );
  if (res == null) return;
  var added = 0;
  for (final f in res.files) {
    final src = f.path;
    if (src == null) continue;
    try {
      final dst = await pdf_tools.copyIntoLibrary(src);
      final isNew = !app.library.contains(File(dst).absolute.path);
      app.library.register(dst);
      app.jobs.enqueue(File(dst).absolute.path);
      if (isNew) added++;
    } catch (_) {}
  }
  if (context.mounted) {
    snack(context, added == 0 ? 'Aucun nouveau livre.' : (added == 1 ? '1 livre ajouté.' : '$added livres ajoutés.'));
  }
}

/// Retire le livre de la bibliothèque et supprime sa copie privée et sa couverture.
Future<void> removeBook(AppState app, String path) async {
  app.library.remove(path);
  try {
    final cover = pdf_tools.coverFile(path);
    if (await cover.exists()) await cover.delete();
    if (p.isWithin(AppDirs.books.path, path) && await File(path).exists()) await File(path).delete();
  } catch (_) {}
}

/// Copie nettoyée (JavaScript, pièces jointes, actions automatiques, métadonnées retirés).
Future<void> exportCleanCopy(BuildContext context, AppState app, String path) async {
  String? password;
  Uint8List? bytes;
  try {
    bytes = await _withProgress(context, () => pdf_tools.cleanCopy(path, title: app.library.title(path)));
  } on pdf_tools.NeedsPassword {
    bytes = null; // on demande le mot de passe ci-dessous
  } catch (e) {
    if (context.mounted) snack(context, 'Erreur : $e');
    return;
  }
  while (bytes == null) {
    if (!context.mounted) return;
    final pwd = await askPassword(context, retry: password != null);
    if (pwd == null) return;
    password = pwd;
    if (!context.mounted) return;
    try {
      bytes = await _withProgress(context, () => pdf_tools.cleanCopy(path, password: password, title: app.library.title(path)));
    } on pdf_tools.NeedsPassword {
      bytes = null;
    } catch (e) {
      if (context.mounted) snack(context, 'Erreur : $e');
      return;
    }
  }
  final stem = p.basenameWithoutExtension(path);
  final out = await FilePicker.platform.saveFile(
    dialogTitle: 'Enregistrer la copie nettoyée',
    fileName: '${stem}_clean.pdf',
    bytes: bytes,
    type: FileType.custom,
    allowedExtensions: const ['pdf'],
  );
  if (out != null && context.mounted) {
    snack(context, 'Copie nettoyée enregistrée (JavaScript, pièces jointes, actions automatiques et métadonnées retirés).');
  }
}

Future<T> _withProgress<T>(BuildContext context, Future<T> Function() task) async {
  final nav = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
  ));
  try {
    return await task();
  } finally {
    nav.pop();
  }
}
