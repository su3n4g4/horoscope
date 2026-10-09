/// アスペクトのオーブ設定。
///
/// **チャート種別ごとに独立した値を持つ**（docs/decisions.md の D-08）。
/// 倍率で導く構造にすると後から個別調整ができなくなるため、
/// プロファイルごとに全種別ぶんの値を持つ。
///
/// 初期値の作り方は D-08 のとおり。
///
/// - ネイタル — `astrology-reference` skill の既定オーブ
/// - トランジット — ネイタルと等倍
/// - プログレス — 一律 1.0° を上限（`min(ネイタル, 1.0)`）
///
/// プログレスを上限で抑えるのは、オーブの幅がそのまま
/// **アスペクトの有効期間**になるため。progressed Sun は約 1°/年 進むので、
/// オーブ 1.0° なら約 2 年、3.5° なら約 7 年「成立中」になる。
/// 後者では「いつ効くか」が読めない。
library;

import '../model/aspect_type.dart';
import '../model/chart_type.dart';

/// プログレスのオーブ上限（度）。
///
/// 占星術的慣習の値ではなく、有効期間から逆算したプロジェクトの初期値。
/// 設定で変更できる。
const double progressionOrbCapDegrees = 1.0;

class OrbProfile {
  OrbProfile(Map<AspectType, double> orbs)
      : _orbs = Map<AspectType, double>.unmodifiable(orbs) {
    for (final type in AspectType.values) {
      final orb = _orbs[type];
      if (orb == null) {
        throw ArgumentError.value(
          type.id,
          'orbs',
          '全アスペクト種別のオーブが必要です',
        );
      }
      if (!orb.isFinite || orb <= 0.0) {
        throw ArgumentError.value(orb, 'orbs[${type.id}]', 'オーブは正の値です');
      }
    }
  }

  /// `astrology-reference` skill の既定オーブをそのまま使う。
  factory OrbProfile.natalDefaults() => OrbProfile(<AspectType, double>{
        for (final type in AspectType.values) type: type.defaultOrbDegrees,
      });

  /// ネイタルと等倍。
  ///
  /// skill の「トランジットは同程度かやや狭く」のうち同程度を採る。
  /// トランジット天体は速いので、同じ幅でも成立期間は短い。
  factory OrbProfile.transitDefaults() => OrbProfile.natalDefaults();

  /// ネイタルを [progressionOrbCapDegrees] で頭打ちにする。
  factory OrbProfile.progressionDefaults() => OrbProfile(<AspectType, double>{
        for (final type in AspectType.values)
          type: type.defaultOrbDegrees < progressionOrbCapDegrees
              ? type.defaultOrbDegrees
              : progressionOrbCapDegrees,
      });

  final Map<AspectType, double> _orbs;

  /// 種別ごとのオーブ（度）。
  double orbFor(AspectType type) {
    final orb = _orbs[type];
    if (orb == null) {
      throw ArgumentError.value(type.id, 'type', 'オーブが設定されていません');
    }
    return orb;
  }

  /// 読み出し用のビュー。JSON 出力と設定画面が使う。
  Map<AspectType, double> get orbs => _orbs;

  /// 1 種別だけ差し替えた新しいプロファイルを返す。
  OrbProfile withOrb(AspectType type, double degrees) {
    return OrbProfile(<AspectType, double>{..._orbs, type: degrees});
  }

  /// カテゴリ単位でまとめて差し替える。設定画面のスライダ向け。
  OrbProfile withCategoryOrb(AspectType sample, double degrees) {
    return OrbProfile(<AspectType, double>{
      ..._orbs,
      for (final type in AspectType.inCategory(sample.category))
        type: degrees,
    });
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! OrbProfile) return false;
    for (final type in AspectType.values) {
      if (_orbs[type] != other._orbs[type]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(
        <double>[for (final type in AspectType.values) _orbs[type]!],
      );
}

/// チャート種別ごとのオーブプロファイルの束。
///
/// キーは [ChartType] の内部 ID に揃えてある。チャートの種別から
/// 対応するプロファイルを直接引けるようにするため。
class OrbProfiles {
  const OrbProfiles({
    required this.natal,
    required this.transit,
    required this.progressed,
  });

  factory OrbProfiles.defaults() => OrbProfiles(
        natal: OrbProfile.natalDefaults(),
        transit: OrbProfile.transitDefaults(),
        progressed: OrbProfile.progressionDefaults(),
      );

  final OrbProfile natal;
  final OrbProfile transit;
  final OrbProfile progressed;

  /// チャート種別に対応するプロファイル。
  ///
  /// クロスチャートでは「外側」のチャート種別のものを使う。
  /// ネイタル × トランジットならトランジット用。
  OrbProfile forChart(ChartType chartType) => switch (chartType) {
        ChartType.natal => natal,
        ChartType.transit => transit,
        ChartType.progressed => progressed,
      };

  OrbProfiles withProfile(ChartType chartType, OrbProfile profile) {
    return switch (chartType) {
      ChartType.natal => OrbProfiles(
          natal: profile,
          transit: transit,
          progressed: progressed,
        ),
      ChartType.transit => OrbProfiles(
          natal: natal,
          transit: profile,
          progressed: progressed,
        ),
      ChartType.progressed => OrbProfiles(
          natal: natal,
          transit: transit,
          progressed: profile,
        ),
    };
  }
}
