import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pyfolio/core/library.dart';
import 'package:pyfolio/core/reader_state.dart';
import 'package:pyfolio/core/settings.dart';
import 'package:pyfolio/core/storage.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('pyfolio_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('Storage', () {
    test('lit un data.json de la version bureau', () async {
      final f = File('${tmp.path}/data.json');
      f.writeAsStringSync(jsonEncode({
        'settings': {'night': false, 'fit': false, 'zoom': 99, 'click_zone': 3, 'rtl': 'oui'},
        'books': {'/x/a.pdf': {'title': 'A', 'page': 4, 'pages': 10, 'last_opened': 12.5}},
      }));
      final st = await Storage.open(f);
      final s = Settings(st);
      expect(s.theme, 'light'); // migration night -> theme
      expect(s.fitMode, 'zoom'); // migration fit -> fit_mode
      expect(s.zoom, 6.0); // borné
      expect(s.clickZone, 10); // borné
      expect(s.rtl, false); // type invalide -> défaut
      final lib = Library(st);
      expect(lib.info('/x/a.pdf')['page'], 4);
    });

    test('un fichier illisible est mis de côté, pas écrasé', () async {
      final f = File('${tmp.path}/data.json')..writeAsStringSync('{pas du json');
      final st = await Storage.open(f);
      expect(st.recoveredFrom, isNotNull);
      expect(st.recoveredFrom!.existsSync(), true);
      expect(f.existsSync(), false);
    });

    test('flush écrit un JSON relisible', () async {
      final f = File('${tmp.path}/data.json');
      final st = await Storage.open(f);
      Settings(st).set('theme', 'light');
      await st.flush();
      final back = jsonDecode(f.readAsStringSync()) as Map;
      expect((back['settings'] as Map)['theme'], 'light');
    });
  });

  group('Library', () {
    test('progression : page 1 = nouveau', () {
      expect(progressFraction({'pages': 10, 'page': 0}), 0);
      expect(progressFraction({'pages': 10, 'page': 4}), 0.5);
      expect(progressFraction({'pages': 0, 'page': 4}), 0);
    });
  });

  group('ReaderState', () {
    test('double page : la couverture reste seule', () {
      final r = ReaderState(pageCount: 10, isDouble: true);
      expect(r.spread(), [0]);
      r.go(2);
      expect(r.page, 1);
      expect(r.spread(), [1, 2]);
      expect(r.nextIndex(), 3);
      r.go(99);
      expect(r.page, 9);
      expect(r.spread(), [9]);
      expect(r.hasNext, false);
    });

    test('échelle et plafond de pixels', () {
      expect(computeScale('zoom', 1.5, 100, 100, 50, 50), 1.5);
      expect(computeScale('width', 1, 118, 100, 50, 50), 2.0);
      expect(limitDpr(2, 1, 1000, 1000, 1000000), lessThan(2));
      expect(limitDpr(2, 1, 100, 100, 1000000), 2);
    });
  });
}
