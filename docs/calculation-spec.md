# ホロスコープ算出 技術仕様

**算出の詳細の正典。** 「天体位置・ハウス・アングルをどう算出し、
何をもって正しいとするか」をまとめる。占星術的な解釈（意味づけ）は対象外。

- 層構成・状態管理・永続化・描画・ビルド → [architecture.md](architecture.md)
- モデルの型と計算責務 → [domain-model.md](domain-model.md)
- アスペクト角・オーブ既定値・感受点の式 → `astrology-reference` skill（**数値の唯一の出どころ**）
- **進捗・現在地** → [roadmap.md](roadmap.md)（唯一の記録。ここには書かない）

## 1. 算出の流れ

```
入力（生年月日時・出生地・タイムゾーン）
  │
  ├─ TimeZoneService.resolve()  … 壁時計時刻 → UTC
  │
  ├─ JulianDay.fromUtc()        … UTC → ユリウス日（UT基準）
  │
  └─ EphemerisGateway            … ユリウス日 → 天体位置・ハウス
       └─ SwephEphemerisGateway （唯一の実装、Swiss Ephemeris 使用）
```

この流れのうち `core` と `domain` は Flutter にも `package:sweph` にも依存せず、
`package:sweph` を import できるのは `lib/infrastructure/ephemeris` だけ。
層の一覧と依存規則は [architecture.md の 4 章](architecture.md#4-層構成と依存規則)、
機械的な検証は [test/architecture/layer_boundaries_test.dart](../test/architecture/layer_boundaries_test.dart)。

## 2. 時刻処理

### 2.1 壁時計時刻 → UTC（[lib/core/time_zone.dart](../lib/core/time_zone.dart)）

- `TimeZoneService.resolve(zoneId, localWallClock)` が出生地の IANA タイムゾーン ID
  （例: `Asia/Tokyo`）を使って壁時計時刻を UTC に変換する。
- 端末のローカルタイムゾーンや固定オフセットは一切使わない。`timezone` パッケージ
  （tzdata）が歴史的なオフセット変更（例: 1948〜1951 年の日本の夏時間）も含めて解決する。
- DST 切り替えにより時刻が「存在しない」「二重に存在する」場合は `ResolvedInstant.isAmbiguous`
  で警告可能にしている（入力画面とチャート画面の両方に警告を出し、自動補正はしない）。
- `localWallClock` に `isUtc == true` の `DateTime` を渡すと例外になる（誤用防止）。

### 2.2 UTC → ユリウス日（[lib/core/julian_day.dart](../lib/core/julian_day.dart)）

- `JulianDay` は UT 基準のユリウス日を保持する値オブジェクト。計算エンジンへ渡す時刻は
  必ずこの型を経由し、`DateTime` を直接渡すことはない。
- グレゴリオ暦のみ対応（MVP は現代の出生日を扱う個人用途のため、1582-10-15 以前のユリウス暦日付は対象外）。
- `JulianDay.fromUtc()` は `isUtc == true` の `DateTime` のみ受け付ける。

## 3. 計算エンジンとポート

### 3.1 Swiss Ephemeris とは何か

このアプリの天体位置の数値をすべて出している天文計算ライブラリ。
スイスの **Astrodienst AG**（astro.com の運営元、Dieter Koch と Alois Treindl による）が開発している。
占星術ソフトの事実上の標準エンジン。

| 項目 | 内容 |
| --- | --- |
| 本体バージョン | **2.10.3**（`sweph: 3.2.1+2.10.3` のビルド番号部分が本体版を指す） |
| 元データ | NASA JPL の惑星暦 **DE431** を独自形式（`.se1`）へ圧縮したもの |
| 計算範囲（本体の能力） | 紀元前 13201 年〜西暦 17191 年 |
| 計算範囲（同梱ファイル） | **西暦 1800〜2400 年**（`*_18.se1`） |
| ライセンス | **AGPL-3.0**（または Astrodienst の有償プロフェッショナルライセンス）→ [architecture.md の 3 章](architecture.md#3-技術選定と依存パッケージ) |

「エフェメリス（ephemeris / 天体暦）」は本来、天体の位置を時刻ごとに並べた表を指す。
Swiss Ephemeris はその表を引く代わりに、**ユリウス日を渡すと黄経・黄緯・距離・速度を返す**
ライブラリとして振る舞う。提供するのは天体位置・ハウス分割・恒星・日月食・出没時刻・
サイデリアル座標（アヤナムシャ）などで、**占星術的な解釈は一切行わない。**
「ある瞬間の太陽の黄経はいくつか」に答えるまでがこのライブラリの責務で、その意味づけは対象外。
CLAUDE.md の「解釈をアプリにも LLM にも行わせない」という前提と、ライブラリの性格が一致している。

#### 3 つの計算モードのうち 1 つだけを使う

Swiss Ephemeris は精度と依存ファイルの異なる 3 モードを持つ。

| モード | フラグ | 内容 |
| --- | --- | --- |
| Swiss Ephemeris | `SEFLG_SWIEPH` | 同梱の圧縮天体暦（`.se1`）を読む。**本アプリが使うのはこれだけ** |
| JPL | `SEFLG_JPLEPH` | JPL の元ファイルを直接読む。元ファイルが巨大でアプリに同梱できないため使わない |
| Moshier | `SEFLG_MOSEPH` | 解析近似。ファイル不要だが精度が落ち、**小惑星を計算できない** |

公式ドキュメントは、圧縮天体暦の DE431 に対する誤差を 0.001 秒角程度、
Moshier 近似の誤差を惑星で 1 秒角程度としている。
占星術で読む単位（1 分角 = 60 秒角）に対しては前者は桁違いに細かく、後者でも
表示上は気づきにくい。**これが 3.4 のフォールバック検出を必要にしている理由**で、
「数値がそれらしいこと」では正常性を判断できない。

なお**上記の精度の数値は公式ドキュメントの記述であり、このプロジェクトで検証した値ではない。**
実際に検証しているのは「このアプリがエンジンを正しく呼べているか」で、手段は 9 章にある。

#### astro.com との一致はエンジンの検証にならない

astro.com は Astrodienst のサイトであり、**中身は同じ Swiss Ephemeris**。
同じエンジンに同じ質問をしているので、一致しても
「呼び出し方（フラグ・時刻系・座標系）が正しい」ことの確認にとどまる。
天体暦そのものの裏取りには JPL Horizons のような独立系統が必要。
詳細は [external-verification.md](external-verification.md) の照合ソースの分類
（`swephBased` / 独立系統）。

### 3.2 `EphemerisGateway`（[lib/domain/ephemeris/ephemeris_gateway.dart](../lib/domain/ephemeris/ephemeris_gateway.dart)）

ドメイン層が定義する抽象インターフェース。domain 以上の層はこのインターフェースだけを知り、
Swiss Ephemeris 固有の型・定数・例外を一切知らない。

```dart
abstract interface class EphemerisGateway {
  Future<void> initialize();
  EphemerisEngineInfo get engineInfo;

  Future<EphemerisPosition> position(
    JulianDay julianDay, EphemerisBody body, {Zodiac zodiac = Zodiac.tropical});

  Future<Map<EphemerisBody, EphemerisPosition>> positions(
    JulianDay julianDay, List<EphemerisBody> bodies, {Zodiac zodiac = Zodiac.tropical});

  Future<EphemerisHouses> houses(
    JulianDay julianDay, {
    required double latitude,
    required double longitude,
    required HouseSystem system,
    Zodiac zodiac = Zodiac.tropical,
  });
}
```

**`EphemerisPosition`**（1 天体・1 時刻の結果）

| フィールド | 意味 |
| --- | --- |
| `longitude` | 黄経（0.0 〜 360.0 未満） |
| `latitude` | 黄緯（度） |
| `distanceAu` | 地心距離（天文単位） |
| `longitudeSpeedPerDay` | 黄経の日変化量（度／日）。負なら逆行 |
| `latitudeSpeedPerDay` / `distanceSpeedPerDay` | 黄緯・距離の日変化量 |
| `isRetrograde` | `longitudeSpeedPerDay < 0` から導出する算出プロパティ（天文学的事実による判定。逆行オーブなど占星術的慣習は含まない） |

**`EphemerisHouses`**（1 時刻・1 ハウス方式の結果）

| フィールド | 意味 |
| --- | --- |
| `cusps` | 第 1〜12 ハウスのカスプ黄経（長さ 12、`cusps[0]` が第 1 ハウス） |
| `ascendant` / `midheaven` | ASC / MC |
| `armc` | 天球子午線の赤経（Vertex 再計算等に使用） |
| `vertex` | Vertex |
| `equatorialAscendant` | Equatorial Ascendant |

**`Zodiac`**: `tropical` / `sidereal`。座標系の違いであり、どちらが正しいという占星術上の主張ではない。
MVP の既定はトロピカル。

**`EphemerisException`**: エンジン未初期化・計算失敗時の唯一の例外型。原因（`cause`）を必ず保持し、
`toString()` に含める。

### 3.3 `SwephEphemerisGateway`（[lib/infrastructure/ephemeris/sweph_ephemeris_gateway.dart](../lib/infrastructure/ephemeris/sweph_ephemeris_gateway.dart)）

`package:sweph`（Swiss Ephemeris 2.10.3 の FFI バインディング）を使う唯一の実装。

- **初期化**: アセット同梱の天体暦ファイルを `rootBundle` から読み、アプリ専用の書き込み可能
  ディレクトリ（`getApplicationSupportDirectory()` 配下）に書き出してから `Sweph.init()` に渡す。
  Android ではプロセスのカレントディレクトリが読み取り専用のため、既定の相対パスでは失敗する。
- **フラグ**: `SwephFlag.SEFLG_SWIEPH`（高精度天体暦）を基本とし、位置計算では
  `SEFLG_SPEED` を追加、サイデリアル指定時は `SEFLG_SIDEREAL` を追加する。
- **天体マッピング**: `EphemerisBody` → `HeavenlyBody`（sweph 側の列挙）への対応は
  このファイル内に閉じている。ドメイン外に sweph の型が漏れることはない。
- **ハウス方式マッピング**: `HouseSystem` → `Hsys`（sweph 側のハウスコード）も同様にここに閉じる。
- **ハウス計算**: `Sweph.swe_houses_ex()` を呼ぶ。戻り値の `cusps` 配列は Swiss Ephemeris の
  仕様上 1 始まり（`cusps[0]` は未使用）なので、`EphemerisHouses.cusps` へ詰め替える際に
  0 始まりへシフトする。`ascmc` 配列のインデックス（ASC=0, MC=1, ARMC=2, Vertex=3,
  Equatorial ASC=4）は Swiss Ephemeris の定義に基づく固定値。

### 3.4 天体暦ファイルとフォールバックの検出

`sweph` パッケージが同梱する天体暦ファイル（西暦 1800〜2400 年をカバー）。

| ファイル | 用途 |
| --- | --- |
| `sepl_18.se1` | 主要惑星 |
| `semo_18.se1` | 月、オスキュレーティング Lilith |
| `seas_18.se1` | キロン・セレス・パラス・ジュノー・ベスタ |

読み込みに失敗すると Swiss Ephemeris は Moshier 解析近似へ**黙って**フォールバックし、
主要天体はそれらしい値を返し続けるが小惑星とキロンだけが計算不能になる。
この状態を見逃さないため、[integration_test/ephemeris_probe_test.dart](../integration_test/ephemeris_probe_test.dart)
が小惑星の計算成功を明示的に検証している。

## 4. 計算対象の天体・感受点

[lib/domain/ephemeris/ephemeris_body.dart](../lib/domain/ephemeris/ephemeris_body.dart) の `EphemerisBody` 列挙。
内部 ID は英語で固定し、JSON・保存データはこの ID を使う。日本語表示名は
[lib/presentation/l10n/astrology_labels.dart](../lib/presentation/l10n/astrology_labels.dart) にのみ存在する。

| カテゴリ | 内部 ID |
| --- | --- |
| 主要 10 天体 | `sun` `moon` `mercury` `venus` `mars` `jupiter` `saturn` `uranus` `neptune` `pluto` |
| 交点 | `meanNode`（平均交点）／ `trueNode`（真交点） |
| リリス | `meanLilith`（平均遠地点）／ `osculatingLilith`（接触遠地点）／ `interpolatedLilith`（補間、将来の切替用に予約） |
| 小惑星 | `chiron` `ceres` `pallas` `juno` `vesta` |

リリスとノードの方式（ミーン／トゥルー／補間）は占星術上の流派選択であり、CLAUDE.md の方針に従って
どれか一つを既定として固定せず、切り替え可能な構造にしてある
（`EphemerisBody` に複数方式を別 ID として持たせているのはそのため）。

## 5. ハウスシステム

[lib/domain/settings/house_system.dart](../lib/domain/settings/house_system.dart) の `HouseSystem` 列挙。
既定値は `placidus`（`HouseSystem.defaultSystem`）だが、これも流派選択のため設定で切り替え可能な構造にしてある。

内部 ID: `placidus` `wholeSign` `equal` `koch` `campanus` `regiomontanus` `porphyry`

ハウスの基準地点は、トランジット・プログレスでも**常に `BirthData` の緯度・経度**。
動くのは対象日時だけ。

**在室ハウスの判定基準は「どのチャートのカスプか」を別に持つ**
（`HoroscopeChart.houseReference`）。トランジットはネイタルのハウスで読む
（[decisions.md](decisions.md) の `D-22`）ので、各点の `house` は
ネイタルのカスプで判定した番号で、そのチャート自身の `cusps` とは基準が違う。
自分自身のカスプで判定した場合は `houseReference == chartType`。

## 6. 角度の数学ユーティリティ

[lib/core/angle.dart](../lib/core/angle.dart)。占星術的な意味を持たない純粋な数学関数。

| 関数 | 戻り値の範囲 | 用途 |
| --- | --- | --- |
| `normalizeDegrees(x)` | `[0, 360)` | 任意角度の正規化。0°/360° 境界での浮動小数の丸め誤差を明示的にガードする |
| `normalizeSignedDegrees(x)` | `(-180, 180]` | 符号付き正規化 |
| `separationDegrees(a, b)` | `[0, 180]` | 2 黄経の分離角（方向を持たない）。アスペクト判定の基礎となる想定 |
| `signedDifferenceDegrees(from, to)` | `(-180, 180]` | 黄道十二宮の進行方向（反時計回り）を正とする符号付き差分。アプライング／セパレーティング判定など方向が要る場面向け |
| `Dms.fromDegrees(x)` | — | 度分秒への分解（表示専用。計算には常に元の `double` を使う） |

## 7. 算出が依存しているパッケージ

| パッケージ | 算出での役割 |
| --- | --- |
| `sweph` | Swiss Ephemeris 本体（→ 3 章）。`infrastructure/ephemeris` のみ |
| `timezone` | IANA tzdata。端末 TZ に依存しない UTC 変換に必須（→ 2 章） |
| `path_provider` | `sweph` が天体暦を書き出す先の解決（→ 3.3） |

全依存とその採用理由は [architecture.md の 3 章](architecture.md#3-技術選定と依存パッケージ)。

## 8. 数値・式をこのドキュメントに先取りして書かない

未実装の Phase の仕様を、数値や式の形でここに書くことはしない
（CLAUDE.md の「占星術の流派を勝手に決めない」「天体位置の数値を推測で書かない」に反するため）。
どこまで実装されているかは [roadmap.md](roadmap.md) を見る。

アスペクトの角度・オーブ既定値・感受点の式は `astrology-reference` skill に集約されている。
実装時も参照時もそこを見る。

モデルと計算責務の**構造**の設計は [domain-model.md](domain-model.md)、
AI 出力の**スキーマ**は [ai-export-spec.md](ai-export-spec.md) にある。
いずれも構造と型だけを定義しており、数値は skill 側に置いている。

## 9. 検証体制

**算出の正しさをどう担保しているか。** テストの置き場とコマンドは
[architecture.md の 9 章](architecture.md#9-テストの置き場)、
外部照合の転記手順は [external-verification.md](external-verification.md) にある。
ここには「何をもって正しいとするか」を書く。

開発機（Windows）から実エンジンを呼べないため（[architecture.md の 10 章](architecture.md#10-ビルドとプラットフォーム)）、
検証は 3 段に分かれる。

| 段 | 実行 | 検証できること |
| --- | --- | --- |
| ホスト側テスト | `flutter test` | エンジンに依存しない計算と、fixture に対する回帰 |
| 実機プローブ | `flutter test integration_test/ephemeris_probe_test.dart` | 天体暦が読めているか、天文学的事実に基づく範囲検査。fixture の採取 |
| 外部ソースとの照合 | `flutter test`（転記後は自動） | 天体暦そのものの正しさ |

### 9.1 エンジンを差し替える 2 つのテストダブル

ホスト側テストでエンジンが必要なロジックを検証するための [test/support/](../test/support/) の 2 種。

| ダブル | 性質 | 用途 |
| --- | --- | --- |
| `SyntheticEphemerisGateway` | 任意の黄経を指定できる | 0°/360° 境界やオーブ境界を狙う |
| `RecordedEphemerisGateway` | 実機で採取した実測値を再生する。**fixture に無い問い合わせは近似せず例外** | 実測値に対する回帰検出 |

後者が例外を投げるのは設計である。**値を捏造しないため。**
検証したい値が fixture に無い場合は、値を書くのではなく実機プローブの採取対象を増やす
（手順は `ephemeris-fixture` skill）。

**`test/fixtures/*.json` を手で書き換えてはいけない。** 実機プローブの出力のみを入れる。
テストを通すために編集するのは計算エラーの隠蔽と同じ。

### 9.2 fixture だけでは天体暦の正しさを保証できない

ホスト側テストと実機プローブだけでは、**天体暦そのものの正しさ**
（視位置フラグや UT/ET の取り違えといった系統誤差）は保証できない。
fixture はエンジン自身の出力なので、初回採取時の誤りはそのまま固定されるからである。

外部ソースとの照合がその唯一の検出手段であり、**転記が 0 件の間は未検証**
（`flutter test` が毎回その旨を報告する）。照合の実施状況は
[roadmap.md](roadmap.md) の「Phase をまたぐ未完了項目」にある。

照合の際、以下は「計算方式の違い」であって誤差ではない。

- 視位置（apparent）か幾何学的位置か — 本アプリは Swiss Ephemeris 既定の視位置
- トロピカルかサイデリアルか — 既定はトロピカル
- Lilith の方式（ミーン／オスキュレーティング／補間）
- ノードの方式（トゥルー／ミーン）

また **astro.com との一致はエンジンの検証にならない**（中身が同じ Swiss Ephemeris のため）。
理由は 3.1 に書いた。独立系統の裏取りには JPL Horizons 等が必要。

### 9.3 期待値の種類で検証手段が変わる

| 期待値の種類 | 検証手段 | 例 |
| --- | --- | --- |
| 定義から導出できる値 | 手計算・別実装での検算 | ユリウス日、サイン境界、アスペクト角 |
| 権威あるデータへの問い合わせ | データソースの版を記録して照合 | タイムゾーン（IANA tzdata） |
| 純粋数学 | テストの実行そのもの | 角度の正規化、分離角 |
| **エンジンの出力** | **外部ソースとの照合が必須** | 天体の黄経、ハウスカスプ |
