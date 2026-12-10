import 'package:flutter/foundation.dart';

import '../config.dart';
import 'storage.dart';

dynamic _coerce(String key, dynamic value, Object def) {
  dynamic v = value;
  if (def is bool) {
    return v is bool ? v : def;
  }
  if (def is String) {
    v = v is String ? v : def;
  } else if (def is num) {
    if (v is! num || !v.isFinite) return def;
    v = def is double ? v.toDouble() : v.toInt();
  }
  final allowed = choices[key];
  if (allowed != null && !allowed.contains(v)) return def;
  final r = ranges[key];
  if (r != null) {
    final c = (v as num).clamp(r[0], r[1]);
    v = def is double ? c.toDouble() : c.toInt();
  }
  return v;
}

/// Réglages complets et valides (clés inconnues ou anciennes écartées).
Map<String, dynamic> sanitize(Map<dynamic, dynamic> raw) {
  return {
    for (final e in defaultSettings.entries) e.key: _coerce(e.key, raw[e.key], e.value),
  };
}

class Settings extends ChangeNotifier {
  Settings(this._storage) {
    final raw = _storage.data['settings'];
    _d = sanitize(raw is Map ? raw : <String, dynamic>{});
    _storage.data['settings'] = _d;
  }

  final Storage _storage;
  late final Map<String, dynamic> _d;

  dynamic operator [](String key) => _d[key];

  void set(String key, Object value, {bool notify = true}) {
    if (_d[key] == value) return;
    _d[key] = value;
    _storage.scheduleSave();
    if (notify) notifyListeners();
  }

  void reset(Iterable<String> keys) {
    for (final k in keys) {
      _d[k] = defaultSettings[k];
    }
    _storage.scheduleSave();
    notifyListeners();
  }

  // Accès typés
  String get theme => _d['theme'] as String;
  bool get isDouble => _d['double'] as bool;
  String get fitMode => _d['fit_mode'] as String;
  String get readingMode => _d['reading_mode'] as String;
  double get zoom => (_d['zoom'] as num).toDouble();
  int get sort => _d['sort'] as int;
  int get fontSize => _d['font_size'] as int;
  bool get shadow => _d['shadow'] as bool;
  bool get rtl => _d['rtl'] as bool;
  bool get clickNav => _d['click_nav'] as bool;
  int get clickZone => _d['click_zone'] as int;
  bool get wheelTurns => _d['wheel_turns'] as bool;
  int get zoomStep => _d['zoom_step'] as int;
  bool get hideChromeOnOpen => _d['hide_chrome_on_open'] as bool;
  bool get reopenLast => _d['reopen_last'] as bool;
  bool get translateEnabled => _d['translate_enabled'] as bool;
  String get translateFrom => _d['translate_from'] as String;
  String get translateTo => _d['translate_to'] as String;
}
