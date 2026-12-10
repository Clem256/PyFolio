import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Dossiers de données. Même idée que config.py : un dossier par utilisateur,
/// surchargeable avec la variable d'environnement PYFOLIO_DATA_DIR (tests, bureau).
class AppDirs {
  static late Directory app;
  static late Directory covers;
  static late Directory books;
  static late File dataFile;

  static Future<void> init() async {
    final override = Platform.environment['PYFOLIO_DATA_DIR'];
    app = Directory(override != null && override.isNotEmpty
        ? override
        : p.join((await getApplicationSupportDirectory()).path, 'PyFolio'));
    covers = Directory(p.join(app.path, 'covers'));
    books = Directory(p.join(app.path, 'books')); // copies privées des PDF importés
    dataFile = File(p.join(app.path, 'data.json'));
    for (final d in [app, covers, books]) {
      await d.create(recursive: true);
    }
  }
}

// Marge autour de la page (px logiques) : plus petite que sur bureau (22).
const double pageMargin = 10;

// Plafond de pixels pour un rendu (page ou double page), adapté au mobile.
const int maxRenderPixels = 16000000;

const themeNames = ['light', 'dark'];

/// Langues proposées pour la traduction (codes ML Kit).
const translateCodes = ['en', 'fr', 'es', 'de', 'it', 'pt', 'nl', 'ru', 'ja', 'ko', 'zh', 'ar'];
const translateLanguages = <String, String>{
  'en': 'Anglais', 'fr': 'Français', 'es': 'Espagnol', 'de': 'Allemand', 'it': 'Italien', 'pt': 'Portugais',
  'nl': 'Néerlandais', 'ru': 'Russe', 'ja': 'Japonais', 'ko': 'Coréen', 'zh': 'Chinois', 'ar': 'Arabe',
};
const fitModes = ['page', 'width', 'zoom'];

const int sortRecent = 0, sortTitle = 1, sortProgress = 2;

/// Mêmes clés et mêmes valeurs par défaut que config.DEFAULTS, pour rester
/// compatible avec le data.json de la version bureau.
/// Seule différence : hide_chrome_on_open est vrai par défaut (lecture plein écran sur téléphone).
final Map<String, Object> defaultSettings = {
  'theme': 'dark',
  'double': false,
  'fit_mode': 'page',
  'reading_mode': 'paged', // paged = tap pour changer de page, webtoon = défilement vertical
  'zoom': 1.2,
  'sort': sortRecent,
  'geometry': '',
  'font_size': 10,
  'shadow': true,
  'rtl': false,
  'click_nav': true,
  'click_zone': 30,
  'wheel_turns': true,
  'zoom_step': 15,
  'hide_chrome_on_open': true,
  'reopen_last': false,
  'translate_enabled': true, // appui long sur un mot : traduction
  'translate_from': 'en',
  'translate_to': 'fr',
};

const Map<String, List<Object>> choices = {
  'theme': themeNames,
  'fit_mode': fitModes,
  'reading_mode': ['paged', 'webtoon'],
  'translate_from': translateCodes,
  'translate_to': translateCodes,
  'sort': [sortRecent, sortTitle, sortProgress],
};

const Map<String, List<double>> ranges = {
  'zoom': [0.2, 6.0],
  'zoom_step': [5, 50],
  'click_zone': [10, 45],
  'font_size': [8, 16],
};
