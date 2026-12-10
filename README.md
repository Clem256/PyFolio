# PyFolio Mobile (Flutter)

Réécriture de l'interface de PyFolio en Flutter, avec `pdfrx` (PDFium) pour le rendu.
La logique de `core/` est portée en Dart ; le format de `data.json` est conservé.

## Mise en route
```bash
flutter create . --platforms=android,ios --project-name pyfolio   # génère android/ et ios/ (ne touche pas à lib/)
flutter pub get
flutter run
flutter test
```
Android : minSdk 21 minimum (valeur par défaut des versions récentes de Flutter). Au premier build, pdfrx
télécharge les binaires PDFium : prévoir un accès réseau pour la compilation (pas pour l'exécution).

## Ce qui est conservé
| Python | Dart |
|---|---|
| `config.py` (DEFAULTS, bornes) | `lib/config.dart` |
| `core/storage.py` (data.json, quarantaine, écriture atomique) | `lib/core/storage.dart` |
| `core/settings.py` (sanitize) | `lib/core/settings.dart` |
| `core/library.py` | `lib/core/library.dart` |
| `core/reader_state.py` (double page, échelle, plafond de pixels) | `lib/core/reader_state.dart` |
| `core/pdf_tools.py` (couvertures, clean_copy) | `lib/core/pdf_tools.dart` |
| `ui/theme.py` | `lib/ui/theme.dart` |
| `ui/library_page.py`, `reader_page.py`, `settings_dialog.py`, `toc_dock.py` | `lib/ui/*.dart` |

Le `data.json` de la version bureau est lu tel quel (migrations `night` -> `theme` et `fit` -> `fit_mode` incluses).
Les chemins de livres y sont ceux du téléphone : les PDF importés sont copiés dans le stockage privé de l'appli.

## JavaScript
- Le lecteur affiche des textures rendues par PDFium (pdfrx). Il n'exécute pas le JavaScript des PDF.
- L'export « copie nettoyée » réécrit chaque page comme image dans un PDF neuf (package `pdf`) : plus de JavaScript,
  de pièces jointes, d'actions automatiques (OpenAction/AA), de formulaires, de liens ni de métadonnées.
  Contrepartie : le texte n'est plus sélectionnable. PyMuPDF `scrub()` gardait le texte ; il n'existe pas d'équivalent
  Dart qui réécrive les objets d'un PDF en conservant le texte.
- Réseau et vie privée : voir la section « Réseau et vie privée » plus bas.

## Comportement de lecture
- Toucher le bord gauche/droit : page précédente/suivante, inversé en droite-à-gauche ; largeur réglable (10 à 45 %).
- Toucher le centre : barres ; double toucher au centre : zoom x2 / retour page entière.
- Pincement : zoom (6x max) ; glisser : déplacer ; balayage : tourner la page ; double page ; molette et clavier pris en charge.
- Les réglages gardent les mêmes clés qu'en version bureau (`hide_chrome_on_open` vaut `true` par défaut sur mobile).

## Modes de lecture
Réglage `reading_mode` (`paged` par défaut) :
- `paged` : une page (ou double page) à la fois, tap sur les bords pour tourner, zoom et déplacement.
- `webtoon` : défilement vertical continu, pages à la largeur de l'écran, rendu à la demande (seules les pages visibles sont rendues),
  tap au centre pour les barres, curseur pour sauter à une page, la progression suit le défilement.
  Basculer depuis le menu ⋮ du lecteur ou les réglages. Double page, droite-à-gauche et zoom ne s'appliquent pas en webtoon.

## Traduction d'un mot ou d'une sélection (appui long)
Appui long sur un mot : il est surligné ; en glissant, la sélection s'étend à plusieurs mots. Au relâchement, une petite fenêtre
affiche la traduction d'après la phrase, puis la phrase d'origine et sa traduction (le mot sélectionné en gras).

- Le texte et la position des caractères viennent de PDFium (`loadStructuredText`) ; la traduction est faite sur l'appareil par ML Kit
  (`google_mlkit_translation`). Aucun texte de livre n'est envoyé à un serveur.
- « D'après la phrase » : la phrase est traduite avec le mot entre crochets (`He [made up] the story`), puis le mot est retrouvé dans le
  résultat. Si le traducteur perd les crochets, le mot est traduit seul et la fenêtre l'indique.
- Réglages : activer/désactiver, langue du livre (anglais par défaut), langue cible (français par défaut), gestion des modèles.
- Les modèles de langue (quelques dizaines de Mo) se téléchargent une seule fois, avec ton accord. Ce téléchargement exige la
  permission Internet, que le plugin de traduction ajoute lui-même au manifeste lors de la fusion : il n'y a rien à ajouter à la main.
- Android : le plugin demande compileSdk 36 : `sdkmanager "platforms;android-36" "build-tools;36.0.0"` si Gradle le réclame.

## Réseau et vie privée
Le code de l'appli ne fait aucun appel réseau (ni HTTP, ni socket, ni WebView, ni ouverture de lien). Seul le plugin de traduction
(ML Kit) utilise Internet, uniquement pour télécharger les modèles de langue. Aucun texte de livre n'est envoyé. Je n'ai pas pu
vérifier si ML Kit envoie des statistiques d'usage à Google quand le réseau est autorisé : c'est la raison de la variante hors ligne.

Après `flutter create . --platforms=android --project-name pyfolio`, désactive la sauvegarde automatique Android (les PDF restent
sur l'appareil) :
```bash
sed -i 's#<application#<application android:allowBackup="false"#' android/app/src/main/AndroidManifest.xml
```

**Variante par défaut (en ligne pour les modèles).** Rien à faire : la permission Internet vient du plugin. Télécharge les modèles
dans Réglages > Traduction, puis, si tu veux, coupe le réseau de l'appli dans les réglages Android.

**Variante hors ligne stricte (aucune permission réseau).**
1. Compile et installe d'abord la variante par défaut, puis télécharge les modèles (anglais et langue cible).
2. Retire la permission du paquet final :
   ```bash
   sed -i 's#<manifest xmlns:android="http://schemas.android.com/apk/res/android">#<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools">#' android/app/src/main/AndroidManifest.xml
   sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET" tools:node="remove"/>\n    <application#' android/app/src/main/AndroidManifest.xml
   flutter build apk --release
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```
   Il faut signer avec la même clé que l'installation précédente (par défaut `~/.android/debug.keystore`), sinon Android refuse
   la mise à jour et il faut désinstaller, ce qui efface la bibliothèque et les modèles.
3. Contrôle : `adb shell dumpsys package com.example.pyfolio | grep -E "INTERNET|gids"` ne doit pas afficher `INTERNET` et doit
   montrer `gids=[]`.
4. Pour ajouter une langue plus tard : retire la ligne `tools:node="remove"`, recompile, installe, télécharge, puis remets-la.

Vérifications utiles sur un APK : `aapt2 dump permissions app-release.apk`, et
`unzip -p app-release.apk lib/arm64-v8a/libpdfium.so | strings | grep -c "v8::"` (0 = pas de moteur JavaScript V8 dans PDFium).
