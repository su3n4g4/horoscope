/// チャート画面に限定したテーマ（docs/ui/ui-design-spec.md「視覚仕様」）。
///
/// **見た目のための値なので presentation 層に置く**（CLAUDE.md）。
/// ドメインの型に色を持たせない。
library;

import 'package:flutter/material.dart';

import '../../domain/model/sign_classification.dart';

abstract final class ChartColors {
  static const Color background = Color(0xFF111726);
  static const Color panel = Color(0xFF1B2335);
  static const Color border = Color(0xFF354159);
  static const Color text = Color(0xFFE7E8F1);
  static const Color subtext = Color(0xFFAAB5CD);
  static const Color accent = Color(0xFFE5C48D);

  /// 選択した行・セルの背景。色だけに頼らず、枠と太字も併用する。
  static const Color selectedFill = Color(0xFF46423F);

  /// 表のセルの地。空欄と「使わない領域」（地なし）を区別するために使う。
  static const Color cell = Color(0xFF253148);

  /// 円の線。罫線色（[border]）では背景に沈むので一段明るくする。
  static const Color wheelRing = Color(0xFF485672);
  static const Color wheelDivider = Color(0xFF57647A);

  static const Map<SignElement, Color> elements = {
    SignElement.fire: Color(0xFFEF938A),
    SignElement.earth: Color(0xFFA5C794),
    SignElement.air: Color(0xFFE2C68B),
    SignElement.water: Color(0xFF8DB7E9),
  };

  static Color ofElement(SignElement element) => elements[element]!;
}

/// アプリ全体のテーマを、チャート画面の配色へ差し替えたもの。
ThemeData chartThemeOf(ThemeData base) {
  final scheme = base.colorScheme.copyWith(
    brightness: Brightness.dark,
    surface: ChartColors.background,
    onSurface: ChartColors.text,
    onSurfaceVariant: ChartColors.subtext,
    surfaceContainerHighest: ChartColors.panel,
    primary: ChartColors.accent,
    onPrimary: ChartColors.background,
    outline: ChartColors.wheelDivider,
    outlineVariant: ChartColors.wheelRing,
  );
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: ChartColors.background,
    canvasColor: ChartColors.background,
    dividerColor: ChartColors.border,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: ChartColors.background,
      foregroundColor: ChartColors.text,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontSize: 19,
        color: ChartColors.text,
      ),
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: ChartColors.panel,
      modalBackgroundColor: ChartColors.panel,
    ),
  );
}
