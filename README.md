# PyFolio Mobile

A mobile PDF reader and library, ported from the PyFolio desktop app. Built with Flutter, using [pdfrx](https://pub.dev/packages/pdfrx) (PDFium) to render pages. Everything runs on the device.

## Features
- **Library**: covers, reading progress, search, sorting, rename, reset, delete. Import several PDFs at once.
- **Two reading modes**:
  - *Paged*: tap the screen edges to turn the page, pinch to zoom, double-tap to zoom, swipe, double-page, right-to-left.
  - *Webtoon*: continuous vertical scroll.
- **Word translation**: long-press a word (drag to select several) to see its translation in context, fully on-device (ML Kit).
- **Table of contents**, per-book page memory, light/dark theme, password-protected PDFs.
- **Clean copy export**: rewrites a PDF as plain page images (no scripts, attachments or metadata).
- Same `data.json` format as the desktop version.

## Build (Android)
Requirements: Flutter SDK, JDK 17, Android command-line tools. Android Studio is not required.

```bash
flutter pub get
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

The first build downloads packages and the PDFium binaries, so it needs a network connection. The installed app does not need one to read.

If Gradle asks for it: `sdkmanager "platforms;android-36" "build-tools;36.0.0"`.

iOS has not been tested. To try it, run `flutter create . --platforms=ios` first.

## Security and privacy
- **No PDF scripts run.** Pages are drawn as images by PDFium. The bundled `libpdfium.so` has no JavaScript engine (no V8).
- **No book content leaves the device.** Text selection and translation are done locally; the app code makes no network calls.
- **Backups are off** (`allowBackup="false"`), so your PDFs are not copied to a Google account. Imported PDFs are kept in the app's private storage.
- **Network permission:** only the translation plugin (ML Kit) asks for `INTERNET`, and only to download language models once. Whether it also sends usage statistics to Google is not verified. If that matters to you, use the offline build below.

### Strict offline build (no network permission)
1. Install the normal build, then download the models you need in *Settings > Translation* (English and your target language).
2. Remove the permission and update in place:
   ```bash
   sed -i 's#<manifest xmlns:android="http://schemas.android.com/apk/res/android">#<manifest xmlns:android="http://schemas.android.com/apk/res/android" xmlns:tools="http://schemas.android.com/tools">#' android/app/src/main/AndroidManifest.xml
   sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET" tools:node="remove"/>\n    <application#' android/app/src/main/AndroidManifest.xml
   flutter build apk --release
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```
   Sign with the same key as the previous install (by default `~/.android/debug.keystore`). Otherwise Android refuses the update, and uninstalling deletes your library and models.
3. Check:
   ```bash
   adb shell dumpsys package com.example.pyfolio | grep -E "INTERNET|gids"   # no INTERNET, gids=[]
   unzip -p build/app/outputs/flutter-apk/app-release.apk lib/arm64-v8a/libpdfium.so | strings | grep -c "v8::"   # 0
   ```
4. To add a language later, remove the `tools:node="remove"` line, rebuild, download the model, then put it back.

## Limitations
- Scanned PDFs have no text layer, so words cannot be selected or translated.
- Translation is on-device and good enough to understand a passage, but not as accurate as an online service.
- The clean copy turns pages into images, so its text is no longer selectable.
- No sync with the desktop app.
