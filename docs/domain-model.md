# ドメインモデルと計算責務の設計

初回要件定義で列挙されたモデル・計算クラス・分離すべき状態をここに固定する。
Phase 1 以降の実装はこのファイルを設計の起点にする。

**このファイルに天体位置の数値・アスペクト角・オーブ値を書かない。**
角度・式・既定値は `astrology-reference` skill が唯一の出どころ。

---

## 1. 既存の `EphemerisBody` と `ChartPoint` の関係

ここが最初に固めるべき境界。両者は**別概念**で、1 対 1 ではない。

| | [`EphemerisBody`](../lib/domain/ephemeris/ephemeris_body.dart)（実装済み） | `ChartPoint` 系（Phase 1〜2 で実装） |
| --- | --- | --- |
| 何を表すか | **天文計算エンジンへの問い合わせ先** | **占星術チャート上の感受点** |
| 誰が使うか | `EphemerisGateway` の引数 | チャートの構成要素、アスペクト計算の対象 |
| 方式の切替 | 方式ごとに別の値として並列に持つ | 設定で選ばれた 1 つだけが載る |
| 導出点 | 持たない（エンジンが返さないものは無い） | 持つ（DSC・IC・South Node・Anti-Vertex・Part of Fortune） |

具体的な差：

- `EphemerisBody` は `meanNode` と `trueNode` を**両方**持つ。
  `LunarNodePosition` は `LunarNodeType` の設定に従って**どちらか一方**を載せ、
  「どちらを使ったか」を `type` として保持する。Lilith も同じ構造。
- `EphemerisBody` に DSC・IC・South Node・Anti-Vertex・Part of Fortune は**無い**。
  これらはエンジンに問い合わせず、ドメイン側で導出する。
- `EphemerisBody` に ASC・MC も無い（`EphemerisHouses` が返す）。

```mermaid
flowchart LR
    setting["設定<br/>LunarNodeType.trueNode"]
    body["EphemerisBody.trueNode<br/>（meanNode と並列に存在する）"]
    gw[["EphemerisGateway"]]
    pos["EphemerisPosition"]
    north["LunarNodePosition<br/>nodeType: trueNode<br/>direction: north"]
    south["LunarNodePosition<br/>nodeType: trueNode<br/>direction: south"]

    setting -- "問い合わせ先を選ぶ" --> body --> gw --> pos --> north
    setting -- "使った方式を記録する" --> north
    north -- "+180° で導出<br/>（エンジンに問い合わせない）" --> south

    classDef engineSide fill:#fef3c7,stroke:#b45309,color:#0f172a
    classDef chartSide fill:#dbeafe,stroke:#1d4ed8,color:#0f172a
    class body,gw,pos engineSide
    class north,south chartSide
```

黄色がエンジンへの問い合わせ側（`EphemerisBody`）、青がチャート上の感受点側（`ChartPoint`）。

---

## 2. モデル一覧

層はすべて `lib/domain/`。`package:flutter` と `package:sweph` を import しない。

### 2.0 全体図

`HoroscopeChart` が 1 枚のチャートの計算結果をすべて持つ。
アスペクトは感受点そのものではなく `ChartPointRef`（チャート種別 + 感受点 ID）で両端を指す。

```mermaid
classDiagram
    direction LR

    class HoroscopeChart {
        +ChartType chartType
        +BirthData birthData
        +JulianDay julianDay
        +DateTime? targetDateTime
        +DateTime? progressedDateTime
        +ChartType houseReference
        +HouseSystem houseSystem
        +Zodiac zodiac
        +points() Iterable~ChartPoint~
    }
    class BirthData {
        +String id
        +String name
        +DateTime localWallClock
        +String timeZoneId
        +String placeName
        +double latitude
        +double longitude
    }
    class HouseCusp {
        +int house
        +double longitude
    }
    class ChartPoint {
        <<sealed>>
    }
    class Aspect {
        +ChartPointRef from
        +ChartPointRef to
        +AspectType type
        +double actualSeparation
        +orb() double
        +isCrossChart() bool
    }
    class ChartPointRef {
        +ChartType chartType
        +String pointId
    }
    class AspectType {
        <<enum>>
    }
    class AspectCategory {
        <<enum>>
        major
        minor
        harmonic5
        harmonic7
        harmonic9
    }

    HoroscopeChart --> BirthData
    HoroscopeChart *-- "12" HouseCusp : cusps
    HoroscopeChart *-- "*" ChartPoint : planets / angles / nodes …
    HoroscopeChart *-- "*" Aspect : aspects（同一チャート内）
    HoroscopeChart *-- "*" Aspect : crossChartAspects（チャート間）
    Aspect --> "2" ChartPointRef : from / to
    ChartPointRef ..> ChartPoint : chartType + pointId で指す
    Aspect --> AspectType
    AspectType --> AspectCategory
```

`houseReference` は在室ハウスをどのチャートのカスプで判定したか。
トランジットと progressed はネイタルのハウスで読む（`D-22`・`D-24`）ので `natal` になる。

### 2.1 出生情報とチャート

| モデル | 配置 | 保持するもの |
| --- | --- | --- |
| `BirthData` | `domain/model/birth_data.dart` | 名前・生年月日時（壁時計時刻）・出生地名・緯度・経度・IANA タイムゾーン ID |
| `ChartType` | `domain/model/chart_type.dart` | `natal` / `transit` / `progressed` |
| `HoroscopeChart` | `domain/model/horoscope_chart.dart` | チャート種別・対象日時・progressed date・各 `ChartPoint`・`HouseCusp` 12 件・`Aspect` 一覧・使用した計算設定 |

`BirthData` は**将来複数件保存できる構造**にする（MVP は 1 件でよいが、
`BirthData` 自身に id を持たせ、単一インスタンス前提の設計にしない）。

`HoroscopeChart` は**使用した計算設定を同梱する。** ハウス方式・Node 方式・Lilith 方式・
Part of Fortune 式・プログレスの年長を、計算結果と一緒に持ち歩く。
AI 出力（[ai-export-spec.md](ai-export-spec.md)）と保存データがこれを必要とするため、
後から設定を参照しに行く設計にしない。

### 2.2 感受点（`ChartPoint` 系）

sealed class で分岐させる。共通で持つもの:

| フィールド | 意味 |
| --- | --- |
| `longitude` | 黄経（`double`、0 以上 360 未満） |
| `sign` | `ZodiacSign` |
| `degreeInSign` | サイン内度数（`double`。表示用の度分秒は presentation で分解する） |
| `house` | 在室ハウス番号（1〜12）。アングル自身は持たない場合がある |

| モデル | 固有フィールド |
| --- | --- |
| `PlanetPosition` | 天体種別・黄緯・地心距離・黄経速度・`isRetrograde` |
| `AnglePosition` | `AngleKind`（`ascendant` / `midheaven` / `descendant` / `ic` / `vertex` / `antiVertex`）・導出か実測かの区別 |
| `LunarNodePosition` | `LunarNodeType`・North / South の区別・`isRetrograde` |
| `LilithPosition` | `LilithType` |
| `PartOfFortunePosition` | `PartOfFortuneFormula`・判定に使った昼夜フラグ |
| `AsteroidPosition` | `AsteroidType`・`isRetrograde` |
| `ChironPosition` | （種別を持たない単一の点） |

共通フィールドの重複を避けるため、`ChartPoint` の下に 2 段の中間クラスを置く。
どちらも `sealed` で、種類はこのライブラリ内に閉じている。

```mermaid
classDiagram
    direction TB

    class ChartPoint {
        <<sealed>>
        +double longitude
        +int? house
        +sign() ZodiacSign
        +degreeInSign() double
        +id() String
    }
    class MovingChartPoint {
        <<sealed>>
        +double longitudeSpeedPerDay
        +isRetrograde() bool
    }
    class BodyPosition {
        <<sealed>>
        +double latitude
        +double distanceAu
    }
    class PlanetPosition {
        +EphemerisBody body
    }
    class AsteroidPosition {
        +AsteroidType asteroidType
    }
    class ChironPosition
    class LunarNodePosition {
        +LunarNodeDirection direction
        +LunarNodeType nodeType
    }
    class LilithPosition {
        +LilithType type
    }
    class PartOfFortunePosition {
        +PartOfFortuneFormula formula
        +bool isDayChart
    }
    class AnglePosition {
        +AngleKind kind
    }

    ChartPoint <|-- MovingChartPoint
    ChartPoint <|-- PartOfFortunePosition
    ChartPoint <|-- AnglePosition
    MovingChartPoint <|-- BodyPosition
    MovingChartPoint <|-- LunarNodePosition
    MovingChartPoint <|-- LilithPosition
    BodyPosition <|-- PlanetPosition
    BodyPosition <|-- AsteroidPosition
    BodyPosition <|-- ChironPosition
```

`<<sealed>>` の 3 つは抽象の中間クラス。末端の 7 つが実際に作られる `final class`。

| 階層 | 属するもの | 属さないもの |
| --- | --- | --- |
| `MovingChartPoint` | 天体・小惑星・Chiron・ノード・Lilith | アングル、Part of Fortune（動かない計算点） |
| `BodyPosition` | 天体・小惑星・Chiron | ノード・Lilith（軌道上の計算点で距離を持たない） |

`ChartPointRef` は**アスペクトが参照するための軽い識別子**。
`ChartType` + 感受点 ID の組で、位置の値は持たない。
クロスチャートアスペクトが「ネイタルの太陽」と「トランジットの土星」を
区別できるようにするのがこの型の役目。

### 2.3 サイン・ハウス

| モデル | 内容 |
| --- | --- |
| `ZodiacSign` | 内部 ID（`aries`〜`pisces`）と黄経範囲。サイン判定 |
| `HouseCusp` | ハウス番号・カスプ黄経・サイン・サイン内度数 |

> `ZodiacSign` は初回要件定義のモデル候補一覧には挙がっていないが、
> 「サイン」「サイン内度数」の保持が要求されているため必要。追加した。

**サイン判定は丸める前の `double` で行う。**
`Dms.fromDegrees()` は秒を四捨五入して桁上げするので、
丸めてからサインを決めると `29°59'59.6"` が次のサインへずれる。
表示だけを丸める。

**在室ハウス判定は素朴な大小比較で書かない。** 0°/360° を跨ぐハウスがあるため、
[`signedDifferenceDegrees`](../lib/core/angle.dart) で「カスプからの進行方向の距離」で判定する。

### 2.4 アスペクト

| モデル | 内容 |
| --- | --- |
| `AspectType` | 内部 ID。**角度が同じでも別の型として定義する**（Trine と Trinovile） |
| `AspectCategory` | `major` / `minor` / `harmonic5` / `harmonic7` / `harmonic9` |
| `AspectDefinition` | 内部 ID・日本語名・英語名・正確な角度・category・harmonic number・既定オーブ |
| `Aspect` | `from` / `to`（`ChartPointRef`）・`AspectType`・実分離角・オーブ |
| ~~`CrossChartAspect`~~ | `Aspect` に統合した。下記を参照 |
| `AspectFilter` | カテゴリ単位と個別 `AspectType` 単位の有効／無効 |
| `OrbProfile` | `ChartType` ごとのオーブ値の集合 |

### `CrossChartAspect` を別の型にしなかった理由

クロスチャートかどうかは `from.chartType != to.chartType` で決まり、
`ChartPointRef` がチャート種別を運んでいるので**所属がデータから失われることはない**。
専用の型を足しても検証する不変条件が増えるだけで、持つフィールドは同じになる。

`Aspect` を基底、`CrossChartAspect` を派生にすると、基底側が
「同一チャート内」を名乗れなくなる（派生がその不変条件を破る）ため、
型の意味も曖昧になる。

代わりに `Aspect.isCrossChart` で判別し、`HoroscopeChart` 側は
`aspects` と `crossChartAspects` を別のリストとして持つ。
どちらのリストにどちらが入るかは、チャート構築時に検証する。
AI 出力（[ai-export-spec.md](ai-export-spec.md)）も 2 つの配列に分かれる。

`AspectDefinition` も独立した型にはしていない。要件定義が求める項目
（内部 ID・日本語名・英語名・正確な角度・category・harmonic number・default orb）は
`AspectType` の enum 自身が持ち、表示名だけが規約どおり presentation 層にある。

`AspectType` の角度は `astrology-reference` skill の表から取る。
7 ハーモニックは循環小数なので `360.0 / 7.0` のような**除算式で書き**、
`51.428571` のようなリテラルを書かない。

### 2.5 設定 enum

| enum | 値 | 既定 |
| --- | --- | --- |
| [`HouseSystem`](../lib/domain/settings/house_system.dart) | 実装済み 7 種 | `placidus` |
| `LunarNodeType` | `trueNode` / `meanNode` | `trueNode` |
| `LilithType` | `meanLilith` / `osculatingLilith` / `interpolatedLilith` | 要判断（`decisions.md` `D-04`） |
| `PartOfFortuneFormula` | `dayNightSwitching` / `fixedDayFormula` | `dayNightSwitching` |
> `AsteroidType`（`ceres` / `pallas` / `juno` / `vesta`）は当初この表に入れていたが、
> 計算方式の選択ではなく感受点の identity なので `domain/model/` へ移した
> （`AngleKind` や `LunarNodeDirection` と同じ性格）。
| `ProgressionYearLength` | `siderealYear` / `tropicalYear` / `julianYear` | 要判断（`D-13`） |

`LilithType` は `EphemerisBody` に 3 方式あるが、要件定義の必須は Mean / Osculating の 2 種。
補間は配線だけしておく。

**既定値は「流派の正解」ではなく初期値。** すべて設定で変更できる構造にし、
`HoroscopeChart` に実際に使った値を記録する。

---

## 3. 計算責務

層は `lib/domain/calculation/`。`EphemerisGateway` だけを通してエンジンに触る。

| クラス | 責務 |
| --- | --- |
| `HouseCalculator` | ハウスカスプの取得と在室ハウス判定 |
| `PointCalculator` | 設定に従って `EphemerisBody` を選び、導出点（DSC・IC・South Node・Anti-Vertex・Part of Fortune）を算出する |
| `ChartAssembler` | 天体位置・ハウス・感受点・アスペクトを 1 枚の `HoroscopeChart` にまとめる。natal と transit が共有する |
| `NatalChartCalculator` | 出生情報から `HoroscopeChart`（natal）を組み立てる |
| `TransitChartCalculator` | 対象日時から `HoroscopeChart`（transit）を組み立てる |
| `SecondaryProgressionCalculator` | progressed date を算出する |
| `ProgressedChartCalculator` | progressed date のチャートを組み立てる。形が違うため `ChartAssembler` を使わない |
| `AspectCalculator` | 単一チャート内のアスペクト |
| `CrossChartAspectCalculator` | 2 チャート間のアスペクト |
| `AspectOverlapResolver` | 同一ペアに複数成立した種別を「主」と「候補」にまとめる |

呼び出し関係（矢印は「使う」）。

```mermaid
flowchart TD
    natalC[NatalChartCalculator]
    transitC[TransitChartCalculator]
    progC[ProgressedChartCalculator]
    sp[SecondaryProgressionCalculator]
    asm[ChartAssembler]
    house[HouseCalculator]
    point[PointCalculator]
    asp[AspectCalculator]
    cross[CrossChartAspectCalculator]
    gw[["EphemerisGateway<br/>エンジンへの唯一の入口"]]

    natalC --> asm
    transitC --> asm
    transitC --> cross
    progC --> sp
    progC --> house & point & asp & cross
    asm --> house & point & asp
    point --> house
    asm & progC --> gw
```

### 守ること

- **エンジン固有の型・定数・例外をここに出さない。** `EphemerisGateway` が境界。
- **`SecondaryProgressionCalculator` は近似式を使わない。** progressed date を求めたうえで、
  その日時に対して改めてエンジンへ問い合わせる。
- **導出関係にあるペアをアスペクト計算から除外する** — ASC/DSC、MC/IC、
  North Node/South Node、Vertex/Anti-Vertex は常に 180° なので意味がない。
- **感受点同士のアスペクト**（例: ノードと Part of Fortune）は既定で対象外。
  設定で有効化できる構造にする。

---

## 4. 状態管理

### 採用: `flutter_riverpod`

初回要件定義が採用理由の説明を求めているため、ここに記録する。

**選んだ理由**

1. **計算状態と表示状態を別の provider に分けられる。** これが本プロジェクトで最も重要な制約
   （CLAUDE.md「表示状態と計算状態を分離する」）。表示フィルタの provider を更新しても、
   計算結果の provider は再計算されない、という関係を依存グラフで表現できる。
2. **再計算の条件を型で表せる。** 対象日時の provider に依存するのは Transit の計算結果だけ、
   表示フィルタに依存するのは描画だけ、と宣言的に書ける。
   「画面に出ていないから計算結果を捨てる」事故が起きにくい。
3. **Flutter 非依存でテストできる。** `ProviderContainer` を直接組み立てられるので、
   ウィジェットを起動せずに状態遷移をテストできる。優先順位 9 位「テスト可能性」に効く。
4. **Phase 0 で既に稼働している。** [ephemeris_providers.dart](../lib/application/ephemeris_providers.dart)
   でエンジン初期化を provider 化済み。

**選ばなかったもの**

- `InheritedWidget` / `provider` — 依存の粒度が粗く、表示状態の変更で計算結果まで
  再構築されるのを防ぎにくい。
- BLoC — 状態の種類が多い（下の 9 分類）ため、イベント定義のボイラープレートが
  個人利用の MVP に対して重い。

### 分離する状態（9 分類）

**同じ provider にまとめないこと。** これが混ざると計算結果の破棄が起きる。

| 状態 | 種別 | 変更時に再計算するか |
| --- | --- | --- |
| Natal / Transit / Progressed の計算結果 | 計算 | — |
| 現在のチャート種別 | 表示 | しない |
| 対象日時 | 入力 | **する**（Transit / Progressed） |
| 日付移動単位 | 表示 | しない |
| 表示フィルタ | 表示 | しない |
| アスペクトフィルタ（円の線） | 表示 | しない |
| アスペクトフィルタ（一覧） | 表示 | しない |
| 一覧を円の表示天体だけへ絞るか | 表示 | しない |
| 選択中 `ChartPoint` | 表示 | しない |
| AI 出力設定 | 表示 | しない |

**表示フィルタと AI 出力設定は別の状態。**
チャート上でメジャーだけ表示していても、AI 出力にはマイナーと 7H を含められること。

**円の線と一覧も別の状態。** 円は読めることを優先してメジャーだけを既定にしている
（D-10）が、一覧は絞り込んでいない素の状態から始める（D-09 の「一覧画面では既定で
全件見られるようにすれば情報量は失われない」に対応）。一覧でカテゴリを切り替えても
円の線は変わらない。

**ただし感受点は既定で円の表示に揃える**（D-20）。アスペクトの種別は一覧側で広く見たいが、
円から外した点は「読まないと決めた点」なので、そのアスペクトが一覧に並ぶと読み筋から
外れたものを数えることになる。`aspectListVisibleOnlyProvider` を切れば全件に戻り、
見出しの「n / 全件」が隠している件数を示す。

`aspectListFilterProvider` と `aspectListVisibleOnlyProvider` は探索のための一時状態なので
`DisplaySettings` には入れず、保存もしない。

`selectedChartPoint` は**表示制御にのみ使う。** 選択状態の変更で計算データを書き換えない。

---

## 5. 層の配置

```
lib/
  core/                       角度・ユリウス日・タイムゾーン（実装済み）
  domain/
    model/                    BirthData, HoroscopeChart, ChartPoint 系, ZodiacSign, HouseCusp,
                              AngleKind, LunarNodeDirection, AsteroidType, Aspect 系
    settings/                 HouseSystem, LunarNodeType, LilithType, PartOfFortuneFormula,
                              ProgressionYearLength, OrbProfile, AspectFilter
    calculation/              7 つの Calculator
    ephemeris/                EphemerisGateway（実装済み）
  application/                provider と usecase
  infrastructure/
    ephemeris/                SwephEphemerisGateway（実装済み）
    storage/                  出生データ・設定の永続化（Phase 4）
  presentation/
    l10n/                     日本語表示名（実装済み）
    chart/                    ホロスコープ円の描画・座標計算・色
    list/                     一覧画面
    settings/                 設定画面
    export/                   AI 出力画面
```

`domain/calculation/` と `domain/model/` を新設したら、
[`layer_boundaries_test.dart`](../test/architecture/layer_boundaries_test.dart) の
`_forbiddenImports` を確認する（`domain` 配下なので既存のキーで拾われるが、
新しい第 1 階層ディレクトリを足した場合は追記が必要）。
