import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../config.dart';
import 'storage.dart';

/// Fraction lue (0 si le livre n'est pas commencé : page 1 = « nouveau »).
double progressFraction(Map<String, dynamic> info) {
  final n = (info['pages'] as num?)?.toInt() ?? 0;
  final page = (info['page'] as num?)?.toInt() ?? 0;
  return n > 0 && page > 0 ? (page + 1) / n : 0.0;
}

Map<String, dynamic> _cleanEntry(String path, dynamic raw) {
  final m = raw is Map ? raw : const {};
  num numOf(String key) {
    final v = m[key];
    return v is num && v.isFinite && v >= 0 ? v : 0;
  }

  final title = m['title'];
  return {
    'title': title is String && title.trim().isNotEmpty ? title : p.basenameWithoutExtension(path),
    'page': numOf('page').toInt(),
    'pages': numOf('pages').toInt(),
    'last_opened': numOf('last_opened').toDouble(),
  };
}

typedef BookEntry = MapEntry<String, Map<String, dynamic>>;

/// Livres, progression, recherche. Port de core/library.py.
class Library extends ChangeNotifier {
  Library(this._storage) {
    final raw = _storage.data['books'] as Map<String, dynamic>;
    _books = raw;
    for (final k in raw.keys.toList()) {
      raw[k] = _cleanEntry(k, raw[k]);
    }
  }

  final Storage _storage;
  late final Map<String, dynamic> _books;
  final Map<String, bool> _exists = {};

  /// Incrémenté quand une couverture est (re)générée : sert de clé d'image.
  int coverVersion = 0;

  Map<String, dynamic> _entry(String path) => _books[path] as Map<String, dynamic>;

  // --- présence des fichiers (mise en cache) ---
  bool _present(String path) => _exists.putIfAbsent(path, () => File(path).existsSync());

  void rescan() => _exists.clear();

  List<String> missing() => _books.keys.where((k) => !_present(k)).toList();

  int pruneMissing() {
    final gone = missing();
    for (final k in gone) {
      _books.remove(k);
      _exists.remove(k);
    }
    if (gone.isNotEmpty) {
      _storage.scheduleSave();
      notifyListeners();
    }
    return gone.length;
  }

  // --- lecture ---
  bool contains(String path) => _books.containsKey(path);
  Map<String, dynamic> info(String path) => _entry(path);
  String title(String path) => (_entry(path)['title'] as String?) ?? p.basenameWithoutExtension(path);
  int count() => _books.keys.where(_present).length;

  List<BookEntry> entries({int sort = sortRecent, String text = ''}) {
    final q = text.trim().toLowerCase();
    final list = <BookEntry>[
      for (final e in _books.entries)
        if (_present(e.key) && title(e.key).toLowerCase().contains(q))
          MapEntry(e.key, e.value as Map<String, dynamic>),
    ];
    if (sort == sortTitle) {
      list.sort((a, b) => title(a.key).toLowerCase().compareTo(title(b.key).toLowerCase()));
    } else if (sort == sortProgress) {
      list.sort((a, b) => progressFraction(b.value).compareTo(progressFraction(a.value)));
    } else {
      list.sort((a, b) => ((b.value['last_opened'] as num).toDouble())
          .compareTo((a.value['last_opened'] as num).toDouble()));
    }
    return list;
  }

  String? lastOpened() {
    String? best;
    double bestT = 0;
    for (final e in _books.entries) {
      final t = (e.value['last_opened'] as num).toDouble();
      if (t > bestT && _present(e.key)) {
        bestT = t;
        best = e.key;
      }
    }
    return best;
  }

  // --- écriture ---
  /// Ajoute un livre sans l'ouvrir (le nombre de pages est complété ensuite).
  String register(String path, {int pages = 0}) {
    path = File(path).absolute.path;
    if (!_books.containsKey(path)) {
      _books[path] = {
        'title': p.basenameWithoutExtension(path),
        'page': 0,
        'pages': pages,
        'last_opened': 0.0,
      };
      _exists[path] = true;
      _storage.scheduleSave();
      notifyListeners();
    }
    return path;
  }

  void setPages(String path, int pages) {
    if (_books.containsKey(path) && pages > 0 && _entry(path)['pages'] != pages) {
      _entry(path)['pages'] = pages;
      _storage.scheduleSave();
      notifyListeners();
    }
  }

  void remove(String path) {
    _books.remove(path);
    _exists.remove(path);
    _storage.scheduleSave();
    notifyListeners();
  }

  void rename(String path, String title) {
    _entry(path)['title'] = title;
    _storage.scheduleSave();
    notifyListeners();
  }

  void resetProgress(String path) {
    setPage(path, 0);
    notifyListeners();
  }

  void setPage(String path, int page) {
    if (_books.containsKey(path)) {
      _entry(path)['page'] = page;
      _storage.scheduleSave();
    }
  }

  void markOpened(String path, int pages) {
    final info = _entry(path);
    info['pages'] = pages;
    info['last_opened'] = DateTime.now().millisecondsSinceEpoch / 1000.0;
    _storage.scheduleSave();
  }

  void bumpCovers() {
    coverVersion++;
    notifyListeners();
  }
}
