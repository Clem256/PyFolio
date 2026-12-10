import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Persistance JSON, format identique à core/storage.py :
/// `{"settings": {...}, "books": {"<chemin>": {title, page, pages, last_opened}}}`.
///
/// - un fichier illisible est mis de côté (`data.json.corrupt-AAAAMMJJ-HHMMSS`), jamais écrasé ;
/// - l'écriture est différée (600 ms) puis atomique (fichier temporaire + renommage).
class Storage {
  Storage(this.file);

  static const Duration saveDelay = Duration(milliseconds: 600);

  final File file;
  final Map<String, dynamic> data = {
    'settings': <String, dynamic>{},
    'books': <String, dynamic>{},
  };

  /// Renseigné si le fichier existant était illisible.
  File? recoveredFrom;
  Object? lastError;
  Timer? _timer;

  static Future<Storage> open(File file) async {
    final s = Storage(file);
    await s._load();
    return s;
  }

  Future<void> _quarantine() async {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${n.year}${two(n.month)}${two(n.day)}-${two(n.hour)}${two(n.minute)}${two(n.second)}';
    final target = File('${file.path}.corrupt-$stamp');
    try {
      await file.rename(target.path);
      recoveredFrom = target;
    } on FileSystemException {
      recoveredFrom = file;
    }
  }

  Future<void> _load() async {
    if (!await file.exists()) return;
    try {
      final loaded = jsonDecode(await file.readAsString());
      if (loaded is! Map) throw const FormatException('unexpected JSON root');
      final st = loaded['settings'] ?? <String, dynamic>{};
      final books = loaded['books'] ?? <String, dynamic>{};
      if (st is! Map || books is! Map) {
        throw const FormatException('unexpected JSON structure');
      }
      final settings = Map<String, dynamic>.from(st);
      // Migration des anciennes clés (comme la version bureau).
      if (!settings.containsKey('theme') && settings.containsKey('night')) {
        settings['theme'] = settings['night'] == true ? 'dark' : 'light';
      }
      if (!settings.containsKey('fit_mode') && settings.containsKey('fit')) {
        settings['fit_mode'] = settings['fit'] == true ? 'page' : 'zoom';
      }
      data['settings'] = settings;
      data['books'] = Map<String, dynamic>.from(books);
    } on FormatException {
      await _quarantine();
    } on FileSystemException {
      await _quarantine();
    }
  }

  void scheduleSave() {
    _timer?.cancel();
    _timer = Timer(saveDelay, flush);
  }

  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    try {
      await file.parent.create(recursive: true);
      final tmp = File(p.setExtension(file.path, '.tmp'));
      await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
      await tmp.rename(file.path);
      lastError = null;
    } on FileSystemException catch (e) {
      // Disque plein, dossier en lecture seule… : on ne plante pas, on réessaiera.
      lastError = e;
    }
  }
}
