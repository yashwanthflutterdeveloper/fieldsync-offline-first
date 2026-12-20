import 'package:flutter/material.dart';

abstract final class Space {
  static const xs = 4.0,
      sm = 8.0,
      md = 12.0,
      lg = 16.0,
      page = 20.0,
      xl = 24.0,
      xxl = 32.0;
  static const insets = EdgeInsets.symmetric(horizontal: page);
}

class Palette {
  final bool dark;
  const Palette(this.dark);
  Color get primary => Color(dark ? 0xffa6e8c3 : 0xff174c3c);
  Color get secondary => Color(dark ? 0xff77b898 : 0xff397c65);
  Color get accent => const Color(0xff91e2ba);
  Color get background => Color(dark ? 0xff101714 : 0xfff5f7f6);
  Color get surface => Color(dark ? 0xff1b2520 : 0xffffffff);
  Color get tint => Color(dark ? 0xff22312a : 0xffeaf1ed);
  Color get ink => Color(dark ? 0xffeaf4ee : 0xff17232d);
  Color get muted => Color(dark ? 0xffaabbb1 : 0xff53645e);
  Color get border => Color(dark ? 0xff34463c : 0xffe2e8e5);
  Color get panel => dark ? tint : primary;
  Color get success => Color(dark ? 0xff90e4b8 : 0xff116448);
  Color get danger => Color(dark ? 0xffffaba5 : 0xffaf302c);
  Color get amber => Color(dark ? 0xffffd184 : 0xff885000);
  Color get blue => Color(dark ? 0xff95caff : 0xff1c599a);
}

extension Look on BuildContext {
  Palette get colors => Palette(Theme.of(this).brightness == Brightness.dark);
  TextTheme get type => Theme.of(this).textTheme;
  Duration get motion => MediaQuery.disableAnimationsOf(this)
      ? Duration.zero
      : const Duration(milliseconds: 220);
}

ThemeData appTheme(bool dark) {
  final p = Palette(dark);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.primary,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: p.primary,
        secondary: p.secondary,
        surface: p.surface,
        onSurface: p.ink,
        onSurfaceVariant: p.muted,
        error: p.danger,
        outlineVariant: p.border,
        onPrimary: dark ? p.background : Colors.white,
      );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  OutlineInputBorder edge(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color),
  );
  return base.copyWith(
    scaffoldBackgroundColor: p.background,
    dividerColor: p.border,
    textTheme: base.textTheme.copyWith(
      headlineMedium: TextStyle(
        fontSize: 27,
        fontWeight: FontWeight.w800,
        letterSpacing: -.9,
        color: p.ink,
      ),
      titleLarge: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
      bodySmall: TextStyle(fontSize: 13, color: p.muted),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      foregroundColor: p.ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      border: edge(p.border),
      enabledBorder: edge(p.border),
      focusedBorder: edge(p.primary),
      errorBorder: edge(p.danger),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 54),
        textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      showDragHandle: true,
    ),
  );
}
