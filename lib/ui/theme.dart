import 'package:flutter/material.dart';

/// Palette reprise de ui/theme.py (clair et sombre).
class AppPalette {
  const AppPalette({
    required this.bg,
    required this.panel,
    required this.text,
    required this.sub,
    required this.accent,
    required this.onAccent,
    required this.border,
    required this.canvas,
    required this.hover,
    required this.handle,
  });

  final Color bg, panel, text, sub, accent, onAccent, border, canvas, hover, handle;

  static const light = AppPalette(
    bg: Color(0xFFF3F3F6), panel: Color(0xFFFFFFFF), text: Color(0xFF1D1D22),
    sub: Color(0xFF70707C), accent: Color(0xFF5566F0), onAccent: Color(0xFFFFFFFF),
    border: Color(0xFFDCDCE3), canvas: Color(0xFFE3E3E8), hover: Color(0xFFEBEBF1),
    handle: Color(0xFFC3C3CC),
  );

  static const dark = AppPalette(
    bg: Color(0xFF16161A), panel: Color(0xFF1F1F25), text: Color(0xFFE8E8EE),
    sub: Color(0xFF9A9AA8), accent: Color(0xFF8190FF), onAccent: Color(0xFF10101A),
    border: Color(0xFF2F2F38), canvas: Color(0xFF0E0E11), hover: Color(0xFF2A2A33),
    handle: Color(0xFF3B3B47),
  );

  static AppPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

ThemeData buildTheme(AppPalette p, Brightness b) {
  final scheme = ColorScheme(
    brightness: b,
    primary: p.accent,
    onPrimary: p.onAccent,
    secondary: p.accent,
    onSecondary: p.onAccent,
    error: const Color(0xFFD64545),
    onError: Colors.white,
    surface: p.panel,
    onSurface: p.text,
    outline: p.border,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    dividerColor: p.border,
    appBarTheme: AppBarTheme(
      backgroundColor: p.panel,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.panel,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.accent)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: p.panel,
      selectedColor: p.accent,
      side: BorderSide(color: p.border),
      labelStyle: TextStyle(color: p.text),
      secondaryLabelStyle: TextStyle(color: p.onAccent, fontWeight: FontWeight.w600),
      checkmarkColor: p.onAccent,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: p.accent,
      inactiveTrackColor: p.border,
      thumbColor: p.accent,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.sub),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.border),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.panel),
    dialogTheme: DialogThemeData(backgroundColor: p.panel),
    popupMenuTheme: PopupMenuThemeData(color: p.panel),
  );
}
