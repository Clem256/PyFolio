import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import 'text_select.dart';

class Translation {
  const Translation({required this.word, required this.sentence, this.spanStart, this.spanEnd, required this.contextual});

  /// Traduction de la sélection.
  final String word;

  /// Traduction de la phrase entière.
  final String sentence;

  /// Position de la sélection dans `sentence` (si on a pu la retrouver).
  final int? spanStart, spanEnd;

  /// Vrai si la traduction de la sélection vient de la phrase (donc du contexte),
  /// faux si elle a été traduite seule faute de pouvoir la retrouver.
  final bool contextual;
}

final RegExp _bracket = RegExp(r'\[\s*([^\[\]]+?)\s*\]');

/// Traduction sur l'appareil avec ML Kit. Les modèles de langue (quelques dizaines de Mo)
/// sont téléchargés une fois, avec l'accord de l'utilisateur ; ensuite tout se fait hors ligne.
class TranslatorService {
  final OnDeviceTranslatorModelManager _manager = OnDeviceTranslatorModelManager();

  TranslateLanguage _lang(String code) =>
      TranslateLanguage.values.firstWhere((l) => l.bcpCode == code, orElse: () => TranslateLanguage.english);

  Future<bool> isDownloaded(String code) => _manager.isModelDownloaded(code);

  /// Codes des modèles manquants pour la paire `from` -> `to`.
  Future<List<String>> missingModels(String from, String to) async {
    final out = <String>[];
    for (final c in {from, to}) {
      if (!await _manager.isModelDownloaded(c)) out.add(c);
    }
    return out;
  }

  /// Télécharge un modèle (n'impose pas le Wi-Fi : l'utilisateur vient de confirmer).
  Future<bool> download(String code) => _manager.downloadModel(code, isWifiRequired: false);

  Future<bool> delete(String code) => _manager.deleteModel(code);

  Future<String> _tr(OnDeviceTranslator t, String text) =>
      t.translateText(text).timeout(const Duration(seconds: 25));

  /// Traduit la sélection d'après sa phrase.
  /// 1. On traduit la phrase avec la sélection entre crochets : « He [made up] the story ».
  /// 2. On retrouve les crochets dans le résultat : « Il a [inventé] l'histoire ».
  /// 3. Si le traducteur les a perdus, on traduit la sélection seule (et on le dit).
  Future<Translation> translate(SelectionContext c, {required String from, required String to}) async {
    final t = OnDeviceTranslator(sourceLanguage: _lang(from), targetLanguage: _lang(to));
    try {
      if (c.coversSentence) {
        final r = await _tr(t, c.selection);
        return Translation(word: r, sentence: r, contextual: true);
      }
      final out = await _tr(t, c.marked);
      final m = _bracket.firstMatch(out);
      if (m != null) {
        final word = m.group(1)!.trim();
        final head = out.substring(0, m.start);
        final raw = '$head$word${out.substring(m.end)}';
        final lead = raw.length - raw.trimLeft().length;
        final start = (head.length - lead).clamp(0, raw.trim().length).toInt();
        return Translation(
          word: word,
          sentence: raw.trim(),
          spanStart: start,
          spanEnd: (start + word.length).clamp(0, raw.trim().length).toInt(),
          contextual: true,
        );
      }
      final word = await _tr(t, c.selection);
      final sentence = await _tr(t, c.plain);
      return Translation(word: word, sentence: sentence, contextual: false);
    } finally {
      await t.close();
    }
  }
}
