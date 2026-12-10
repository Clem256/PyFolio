import 'library.dart';
import 'pdf_tools.dart' as pdf_tools;
import 'settings.dart';
import 'storage.dart';
import 'translator.dart';

/// Tâches de fond (nombre de pages, couvertures) exécutées une par une,
/// comme le thread unique de la version bureau.
class BackgroundJobs {
  BackgroundJobs(this.library);

  final Library library;
  Future<void> _tail = Future.value();

  void enqueue(String path) {
    _tail = _tail.then((_) => _process(path)).catchError((Object _) {});
  }

  Future<void> _process(String path) async {
    final n = await pdf_tools.pageCount(path);
    if (n > 0) library.setPages(path, n);
    await pdf_tools.makeCover(path);
    library.bumpCovers();
  }
}

class AppState {
  AppState({required this.storage, required this.settings, required this.library})
      : jobs = BackgroundJobs(library);

  final Storage storage;
  final Settings settings;
  final Library library;
  final BackgroundJobs jobs;
  final TranslatorService translator = TranslatorService();
}
