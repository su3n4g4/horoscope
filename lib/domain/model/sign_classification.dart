/// サインの二区分・三区分・四区分。
///
/// **占星術的慣習**だが、分類そのものは流派で分かれない。サインの並び順から
/// 周期的に決まる（`astrology-reference` skill「二区分・三区分・四区分」）。
/// 天文学的な性質ではない。
///
/// [id] は内部 ID（英語固定）。日本語表示名は presentation 層にのみ置く。
library;

import 'zodiac_sign.dart';

/// 四区分（元素）。サイン番号を 4 で割った余りの順。
enum SignElement {
  fire('fire'),
  earth('earth'),
  air('air'),
  water('water');

  const SignElement(this.id);

  final String id;
}

/// 三区分。サイン番号を 3 で割った余りの順。
enum SignModality {
  cardinal('cardinal'),
  fixed('fixed'),
  mutable('mutable');

  const SignModality(this.id);

  final String id;
}

/// 二区分。サイン番号を 2 で割った余りの順。
enum SignPolarity {
  positive('positive'),
  negative('negative');

  const SignPolarity(this.id);

  final String id;
}

extension ZodiacSignClassification on ZodiacSign {
  SignElement get element =>
      SignElement.values[index % SignElement.values.length];

  SignModality get modality =>
      SignModality.values[index % SignModality.values.length];

  SignPolarity get polarity =>
      SignPolarity.values[index % SignPolarity.values.length];
}
