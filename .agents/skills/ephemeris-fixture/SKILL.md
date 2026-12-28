---
name: ephemeris-fixture
description: Swiss Ephemeris の実測値を実機から採取して test/fixtures/reference_ephemeris.json を更新する手順。天体位置の期待値をテストに追加したいとき、fixture に無い問い合わせで RecordedEphemerisGateway が例外を投げたとき、新しい天体・日時・ハウス方式を検証対象に加えたいときに読む。fixture を手で書かずに実測値を得るための唯一の正規手順。
---

# 天体暦 fixture の採取と更新

## なぜこの手順が必要か

Windows には Visual Studio の C++ ワークロードが無いため、ホストの `flutter test`
から Swiss Ephemeris のネイティブライブラリを呼べない。
そこで実機で一度計算させ、その実測値を fixture に固定して
ホスト側テストで再生する方式を取っている。

**fixture の値を手で書いてはいけない。** 記憶や概算から書いた数値は、
たとえ正しく見えても検証の意味を失わせる。値の出どころは常に実機の Swiss Ephemeris。

## 前提

- Android 実機またはエミュレータが接続されていること（`flutter devices` で確認）
- Android SDK に NDK と CMake が入っていること（`sweph` が C ソースをコンパイルするため）

```bash
flutter devices
```

デバイスが無い場合は、採取できないことを報告して止まる。
値を捏造して先に進まない。

## 手順

### 1. 採取対象を追加する

`integration_test/ephemeris_probe_test.dart` の「fixture を出力する」テストが
採取範囲を決めている。現在の範囲は次の通り。

- 天体: `EphemerisBody.values` の全件
- 日時: 基準ネイタル（1994-02-04 20:01 JST）と基準トランジット（2026-09-06 21:00 JST）
- ハウス: Placidus / Whole Sign / Equal、仙台（38n15, 140e53）

新しい日時や方式を検証したい場合は、このテスト内のループ対象に追加する。

**基準チャートの値（`referenceZoneId` / `referenceLatitude` / `referenceLongitude` /
出生日時）は変更しない。** 変更すると既存 fixture の全キーが無効になり、
既存テストが一斉に落ちる。新しいケースは追加する。

### 基準チャートを変えたときは日付依存のアサーションも見直す

プローブには「太陽は 2 月上旬に水瓶座にある」のように**基準チャートの日付に
依存する検査**がある。基準チャートを差し替えたら、これらも直す。

**このプローブは `flutter test` に含まれない**（実機が要る）ため、
直し忘れてもホスト側テストでは気づけない。次に実機で流したときに初めて落ちる。

日付に依存するのは太陽の在泊サインの検査だけで、他（月の速度、小惑星の計算可否、
ノードの逆行、ハウスの対向）は日付によらず成立する天文学的事実を見ている。

### 2. プローブを実行する

```bash
flutter test integration_test/ephemeris_probe_test.dart
```

このテストは fixture を出力するだけでなく、**エンジン自体を検証している**。

- 天体暦ファイルが実際に読めているか（小惑星とキロンが計算できるか）
- 太陽の黄経速度が約 1°/日か
- 月の黄経速度が 11〜15.5°/日か
- 第 1 ハウスのカスプが ASC に一致するか
- 対向ハウスが 180° 離れているか
- 平均交点が逆行しているか
- ミーン Lilith とオスキュレーティング Lilith が別の値か

これらが落ちた場合は fixture を更新せず、原因を調べる。
特に小惑星の計算が失敗する場合は、天体暦ファイルの読み込みに失敗して
Moshier 近似へフォールバックしている。

### 2b. AOT（profile / release 相当）でも同じ値か確かめる場合

`flutter test` は debug（JIT）でしか動かないので、`--release` は受け付けない。
AOT で動かすにはドライバ経由にする。profile は release と同じ AOT コンパイル。

```bash
flutter drive --profile \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/ephemeris_probe_test.dart
```

**出力は logcat 経由になり、長い行や連続した行が落ちる。**
fixture の JSON はこの経路では完全に取り出せないので、
**fixture の採取は debug（手順 2）で行う。**
AOT 実行の用途は「検査が通るか」と、照合表（`COMPARISON_*`）に出た
黄経が記録と一致するかの抜き取り確認まで。

計算そのものは C ライブラリ（Swiss Ephemeris）側で走るため、
Dart の JIT / AOT の違いは本来結果に影響しない。
Dart 側で行うのは時刻の換算（IEEE 754 の倍精度）だけで、
これはどちらでも同じ。

### 3. 出力を fixture へ保存する

標準出力に次の形で JSON が出る。

```
FIXTURE_BEGIN
{ ... }
FIXTURE_END
```

この 2 行に挟まれた JSON を、マーカー行を含めずに
`test/fixtures/reference_ephemeris.json` へ保存する。

整形や並べ替えをしない。プローブが出した値をそのまま保存する。

### 4. ホスト側テストで再生できることを確認する

```bash
flutter test
```

`RecordedEphemerisGateway.fromFile('test/fixtures/reference_ephemeris.json')`
で読み込めることと、既存テストが通ることを確認する。

## fixture のキーの仕組み

`RecordedEphemerisGateway` は問い合わせを次のキーで引く。

- 天体位置: `ユリウス日(小数9桁) | 天体ID | 座標系`
- ハウス: `ユリウス日 | 緯度 | 経度 | ハウス方式 | 座標系`

ユリウス日は小数 9 桁で丸めて一致判定する（1e-9 日 ≒ 0.09 ミリ秒なので
天体位置に影響しない粒度）。

**fixture に無いキーを問い合わせると例外になる。** これは意図した設計で、
黙って近似値を返さないための防御。例外が出たらこの手順で採取対象を増やす。

## 外部ソースとの突き合わせ

アプリ内テストだけでは天文計算の正確性を最終的に保証できない。
採取した黄経を astro.com などの既存ソフトと照合することを推奨する。

照合時、次の違いは**誤差ではなく計算方式の違い**なので混同しない。

- 視位置（apparent）か幾何学的位置か — 本アプリは Swiss Ephemeris 既定の視位置
- トロピカルかサイデリアル黄道か — 本アプリの既定はトロピカル
- Lilith の方式（ミーン / オスキュレーティング / 補間）
- ノードの方式（トゥルー / ミーン）
- ハウス方式

数値がずれた場合は、まずこれらの設定が一致しているかを確認する。
