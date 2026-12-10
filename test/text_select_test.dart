import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pyfolio/core/settings.dart';
import 'package:pyfolio/core/text_select.dart';

void main() {
  test('mot sous le doigt', () {
    const t = "Don't say well-known things, ok?";
    expect(wordRangeAt(t, 2), (0, 5)); // Don't
    expect(wordRangeAt(t, 15), (10, 20)); // well-known
    expect(wordRangeAt(t, 5), isNull); // espace
    expect(wordRangeAt(t, 26), (21, 27)); // things
  });

  test('phrase autour de la sélection', () {
    const t = 'He made up the story. Then she left.';
    final c = buildContext(t, 3, 10); // « made up »
    expect(c.selection, 'made up');
    expect(c.marked, 'He [made up] the story.');
    expect(c.plain, 'He made up the story.');
    expect(c.coversSentence, false);
  });

  test('les abréviations ne coupent pas la phrase', () {
    const t = 'Dr. Smith went home. He left.';
    final c = buildContext(t, 10, 14); // « went »
    expect(c.marked, 'Dr. Smith [went] home.');
  });

  test('mots coupés en fin de ligne', () {
    expect(normalizeText('inter-\nnational  law\nfirm'), 'international law firm');
  });

  test('sélection = phrase entière', () {
    const t = 'Hello world. Bye.';
    expect(buildContext(t, 0, 11).coversSentence, true);
  });

  test('caractère le plus proche', () {
    final rects = [const Rect.fromLTWH(0, 0, 10, 10), const Rect.fromLTWH(10, 0, 10, 10)];
    expect(nearestChar(rects, const Offset(12, 5)), 1);
    expect(nearestChar(rects, const Offset(200, 200)), isNull);
  });

  test('réglages de traduction : valeurs par défaut et validation', () {
    final s = sanitize({'translate_from': 'xx', 'translate_to': 'es'});
    expect(s['translate_from'], 'en');
    expect(s['translate_to'], 'es');
    expect(s['translate_enabled'], true);
  });
}
