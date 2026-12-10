import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import 'config.dart';
import 'core/app_state.dart';
import 'core/library.dart';
import 'core/settings.dart';
import 'core/storage.dart';
import 'ui/library_page.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  await AppDirs.init();
  final storage = await Storage.open(AppDirs.dataFile);
  final settings = Settings(storage);
  final library = Library(storage);
  runApp(PyFolioApp(app: AppState(storage: storage, settings: settings, library: library)));
}

class PyFolioApp extends StatefulWidget {
  const PyFolioApp({super.key, required this.app});
  final AppState app;

  @override
  State<PyFolioApp> createState() => _PyFolioAppState();
}

class _PyFolioAppState extends State<PyFolioApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Écriture immédiate quand l'appli passe en arrière-plan (Android peut la tuer ensuite).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      widget.app.storage.flush();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.app.settings;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => MaterialApp(
        title: 'PyFolio',
        debugShowCheckedModeBanner: false,
        themeMode: s.theme == 'light' ? ThemeMode.light : ThemeMode.dark,
        theme: buildTheme(AppPalette.light, Brightness.light),
        darkTheme: buildTheme(AppPalette.dark, Brightness.dark),
        // « Taille du texte » des réglages : 10 pt = 100 %.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(s.fontSize / 10)),
          child: child!,
        ),
        home: LibraryPage(app: widget.app),
      ),
    );
  }
}
