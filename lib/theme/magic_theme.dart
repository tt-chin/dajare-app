import 'package:flutter/material.dart';

/// 魔法少女風的色碼，全 app 只在這裡定義。
abstract final class MagicColors {
  /// 亮粉只用於裝飾與邊框；與墨色、白色的對比都低於 4.5:1，不可放一般文字。
  static const pink = Color(0xFFFF4F9F);

  /// 天空頂端；比亮粉深一點，讓白色標題維持 3:1 以上。
  static const skyTop = Color(0xFFF0388F);
  static const deepPink = Color(0xFFB3126B);
  static const ink = Color(0xFF5A0C3F);
  static const sun = Color(0xFFFFE04A);
  static const aqua = Color(0xFF52D3E4);
  static const milk = Color(0xFFFFF6FB);

  /// 變身鏡的範例文字專用。在鏡面上約 2.5:1，是 code owner 核准的例外，
  /// 不可用於其他文字。
  static const hint = Color(0xFFA39EA2);

  static const softPink = Color(0xFFFFD9EB);
  static const softAqua = Color(0xFFD9F6FA);

  static const buttonTop = Color(0xFFFFF07F);
  static const buttonBottom = Color(0xFFFFCF24);
  static const buttonEdge = Color(0xFFD58100);
  static const disabledFill = Color(0xFFEEDFE8);
  static const disabledText = Color(0xFF7A5069);

  /// 次要操作的粉餅外框；金色留給變身鏡與主要按鈕。
  static const powderRimTop = Color(0xFFF7BDD6);
  static const powderRimBottom = Color(0xFFE992B8);
  static const powderEdge = Color(0xFFB4527D);

  static const gemEdge = Color(0xFFC97508);
  static const gemRim = Color(0xFFFFD23D);
}

/// 單行按鈕（56dp）剛好是膠囊形；文字換行變高時維持相同圓角。
const magicButtonRadius = BorderRadius.all(Radius.circular(28));

ThemeData buildMagicTheme() {
  final colorScheme = ColorScheme.fromSeed(seedColor: MagicColors.deepPink)
      .copyWith(
        primary: MagicColors.deepPink,
        onPrimary: Colors.white,
        primaryContainer: MagicColors.softPink,
        onPrimaryContainer: MagicColors.ink,
        secondaryContainer: MagicColors.softAqua,
        onSecondaryContainer: MagicColors.ink,
        surface: Colors.white,
        onSurface: MagicColors.ink,
        outline: MagicColors.pink,
      );
  const heavy = TextStyle(fontWeight: FontWeight.w800);
  const cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(24)),
    side: BorderSide(color: MagicColors.softPink, width: 2),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: MagicColors.milk,
    // 不指定 fontFamily，沿用系統日文字型。
    textTheme: const TextTheme(
      displayMedium: heavy,
      displaySmall: heavy,
      headlineMedium: heavy,
      headlineSmall: heavy,
      titleLarge: heavy,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: MagicColors.milk,
      foregroundColor: MagicColors.ink,
      scrolledUnderElevation: 0,
    ),
    cardTheme: const CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: cardShape,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: MagicColors.pink, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        borderSide: BorderSide(color: MagicColors.deepPink, width: 3),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: MagicColors.deepPink,
            shape: const RoundedRectangleBorder(
              borderRadius: magicButtonRadius,
            ),
          ).copyWith(
            side: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.disabled)) {
                return const BorderSide(
                  color: MagicColors.disabledFill,
                  width: 2,
                );
              }
              if (states.contains(WidgetState.focused)) {
                return const BorderSide(color: MagicColors.deepPink, width: 3);
              }
              return const BorderSide(color: MagicColors.pink, width: 2);
            }),
          ),
    ),
  );
}
