import 'package:material_ui/material_ui.dart';

/// Warm, quiet palette. No accent color: emphasis comes from text weight and
/// a slightly deeper neutral fill.
class Palette {
  const Palette({
    required this.bg,
    required this.fill,
    required this.text,
    required this.muted,
    required this.line,
    required this.faint,
  });

  final Color bg;
  final Color fill;
  final Color text;
  final Color muted;

  /// Outlines that have to be seen, unlike [faint].
  final Color line;
  final Color faint;

  static const light = Palette(
    bg: Color(0xFFFAF9F5),
    fill: Color(0xFFF0EEE6),
    text: Color(0xFF2B2A27),
    muted: Color(0xFF6E6C66),
    line: Color(0xFF918E86),
    faint: Color(0xFFD9D6CC),
  );

  static const dark = Palette(
    bg: Color(0xFF262624),
    fill: Color(0xFF30302E),
    text: Color(0xFFECEAE3),
    muted: Color(0xFF9A978F),
    line: Color(0xFF737168),
    faint: Color(0xFF4A4945),
  );

  static Palette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

ThemeData buildTheme(Brightness brightness) {
  final p = brightness == Brightness.dark ? Palette.dark : Palette.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: p.text,
    onPrimary: p.bg,
    secondary: p.muted,
    onSecondary: p.bg,
    error: p.text,
    onError: p.bg,
    surface: p.bg,
    onSurface: p.text,
    surfaceContainerHighest: p.fill,
    surfaceContainerHigh: p.fill,
    surfaceContainer: p.fill,
    surfaceContainerLow: p.bg,
    surfaceContainerLowest: p.bg,
    outline: p.faint,
    outlineVariant: p.faint,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: p.fill.withValues(alpha: 0.6),
    textTheme: Typography.material2021(platform: TargetPlatform.android)
        .black
        .apply(bodyColor: p.text, displayColor: p.text),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.text,
      selectionColor: p.faint,
      selectionHandleColor: p.text,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.bg,
      modalBackgroundColor: p.bg,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      showDragHandle: false,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: p.fill,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(backgroundColor: p.bg, elevation: 0),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.bg,
      elevation: 0,
      headerBackgroundColor: p.bg,
      headerForegroundColor: p.text,
      surfaceTintColor: Colors.transparent,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: p.bg,
      elevation: 0,
      dialBackgroundColor: p.fill,
      hourMinuteColor: WidgetStateColor.resolveWith(
          (s) => s.contains(WidgetState.selected) ? p.faint : p.fill),
      hourMinuteTextColor: p.text,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: p.text),
    ),
  );
}
