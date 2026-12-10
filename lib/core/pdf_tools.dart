import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:pdf/pdf.dart' as pdfw;
import 'package:pdf/widgets.dart' as pw;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../config.dart';

/// Le PDF est protégé et aucun mot de passe (ou un mauvais) n'a été fourni.
class NeedsPassword implements Exception {
  const NeedsPassword();
  @override
  String toString() => 'NeedsPassword';
}

bool looksLikePasswordError(Object e) => e.toString().toLowerCase().contains('password');

/// Ouvre un PDF avec PDFium (via pdfrx). PDFium ne fait que rendre les pages :
/// aucun JavaScript du document n'est exécuté.
Future<PdfDocument> openDocument(String path, {PdfPasswordProvider? passwordProvider}) {
  return PdfDocument.openFile(path, passwordProvider: passwordProvider, firstAttemptByEmptyPassword: true);
}

/// Nombre de pages, ou 0 si le PDF est protégé ou illisible.
Future<int> pageCount(String path) async {
  PdfDocument? doc;
  try {
    doc = await PdfDocument.openFile(path, passwordProvider: () => null);
    return doc.pages.length;
  } catch (_) {
    return 0;
  } finally {
    await doc?.dispose();
  }
}

File coverFile(String path) =>
    File(p.join(AppDirs.covers.path, '${md5.convert(utf8.encode(path))}_400.png'));

/// Génère la couverture si besoin. Renvoie son fichier, ou null (protégé, vide, illisible).
Future<File?> makeCover(String path) async {
  final f = coverFile(path);
  if (await f.exists()) return f;
  PdfDocument? doc;
  try {
    doc = await PdfDocument.openFile(path, passwordProvider: () => null);
    if (doc.pages.isEmpty) return null;
    final page = doc.pages.first;
    final z = 400 / page.height;
    final w = math.max(1, (page.width * z).round());
    final img = await page.render(width: w, height: 400, backgroundColor: 0xFFFFFFFF);
    if (img == null) return null;
    try {
      final ui.Image u = await img.createImage();
      final bytes = await u.toByteData(format: ui.ImageByteFormat.png);
      u.dispose();
      if (bytes == null) return null;
      await f.parent.create(recursive: true);
      await f.writeAsBytes(bytes.buffer.asUint8List());
    } finally {
      img.dispose();
    }
    return f;
  } catch (_) {
    return null;
  } finally {
    await doc?.dispose();
  }
}

Future<void> clearCoverCache() async {
  if (!await AppDirs.covers.exists()) return;
  await for (final e in AppDirs.covers.list()) {
    if (e is File && e.path.endsWith('.png')) {
      try {
        await e.delete();
      } catch (_) {}
    }
  }
}

/// Copie un PDF choisi dans le sélecteur de fichiers vers le dossier privé de l'appli
/// (le chemin donné par le sélecteur est un cache temporaire). Dédoublonne par nom + taille.
Future<String> copyIntoLibrary(String src) async {
  final name = p.basename(src);
  var dst = File(p.join(AppDirs.books.path, name));
  if (await dst.exists()) {
    if (await dst.length() == await File(src).length()) return dst.path;
    dst = File(p.join(AppDirs.books.path, '${DateTime.now().millisecondsSinceEpoch}_$name'));
  }
  await File(src).copy(dst.path);
  return dst.path;
}

/// Équivalent de pdf_tools.clean_copy() (PyMuPDF `scrub`), version mobile.
///
/// Chaque page est rendue en image puis réécrite dans un PDF neuf : le résultat ne peut
/// contenir ni JavaScript, ni pièce jointe, ni action automatique (OpenAction, AA), ni formulaire,
/// ni lien, ni métadonnées du document d'origine. Contrepartie : le texte n'est plus sélectionnable.
///
/// Lève [NeedsPassword] si le PDF est protégé et que le mot de passe manque ou est faux.
Future<Uint8List> cleanCopy(String src, {String? password, int dpi = 150, String title = ''}) async {
  PdfDocument? doc;
  try {
    doc = await PdfDocument.openFile(src, passwordProvider: () => password, firstAttemptByEmptyPassword: true);
  } catch (e) {
    if (looksLikePasswordError(e)) throw const NeedsPassword();
    rethrow;
  }
  try {
    final out = pw.Document(compress: true, title: title, producer: 'PyFolio');
    for (final page in doc.pages) {
      final w = math.max(1, (page.width * dpi / 72).round());
      final h = math.max(1, (page.height * dpi / 72).round());
      final img = await page.render(width: w, height: h, backgroundColor: 0xFFFFFFFF);
      if (img == null) continue;
      Uint8List png;
      try {
        final ui.Image u = await img.createImage();
        final bytes = await u.toByteData(format: ui.ImageByteFormat.png);
        u.dispose();
        if (bytes == null) continue;
        png = bytes.buffer.asUint8List();
      } finally {
        img.dispose();
      }
      final mem = pw.MemoryImage(png);
      out.addPage(pw.Page(
        pageFormat: pdfw.PdfPageFormat(page.width, page.height),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(mem, fit: pw.BoxFit.fill),
      ));
    }
    return await out.save();
  } finally {
    await doc.dispose();
  }
}
