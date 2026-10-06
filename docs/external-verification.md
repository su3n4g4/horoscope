# 外部ソースとの照合手順

天体位置が本当に正しいかを、アプリの外から検証するための手順。
一度照合したら結果を JSON に転記し、以後は `flutter test` が毎回自動で再照合する。

## なぜ必要か

[test/fixtures/reference_ephemeris.json](../test/fixtures/reference_ephemeris.json) は
Swiss Ephemeris 自身の出力なので、**fixture に対するテストは「前回と同じか」しか検証できない。**
初回採取時に呼び出し方を間違えていれば、その間違いごと固定される。

fixture では検出できない取り違えの例。

- 視位置（apparent）／幾何学的位置のフラグ
- 地心／地平座標（topocentric）
- トロピカル／サイデリアル
- UT と ET（ΔT）の混同 — 1994 年で約 60 秒、月なら約 0.5′ に相当

これらはどれも「それらしい値」を返し続けるため、範囲検査も通ってしまう。
外部ソースとの一致だけが検出できる。

## ソースの種類で検証できることが変わる

| ソース | `kind` | 検証できること |
| --- | --- | --- |
| astro.com (Astrodienst) 等 | `swephBased` | エンジンの**呼び出し方**が正しいか。中身が同じ Swiss Ephemeris なので、天体暦そのものの検証にはならない |
| JPL Horizons 等 | `independent` | **天体暦そのもの**。別系統（DE 系）なので独立性が高い |

**順序は astro.com が先。** 一致しなければフラグや設定の問題だと即断でき、原因が絞れる。
それが通ってから Horizons で太陽・月・冥王星あたりを裏取りすれば十分。

- 太陽 — 基準時刻のずれが出る
- 月 — ΔT と視位置の差が最も大きく出る（**時刻系の誤りに最も敏感**）
- 冥王星 — 天体暦ファイルが本当に読めているかの指標

## 手順

### 1. 実機プローブで照合用の表を得る

```bash
flutter test integration_test/ephemeris_probe_test.dart
```

出力の `COMPARISON_BEGIN` 〜 `COMPARISON_END` に、サイン＋度分秒に整形した一覧が出る。

```
# body / point        sign  d°mm'ss"      decimal longitude   retro
sun                 scorpio 22°45'18"        232.755047   -
...
ascendant           gemini 13°00'55"          73.015302   -
```

ASC / MC / Vertex はハウス方式に依存しないので照合に使える。
中間カスプは方式依存なので、照合するなら方式を揃える必要がある。

### 2. 外部ソース側の条件を揃える

基準チャートは以下に固定してある（[test/external/astro_com_reference.json](../test/external/astro_com_reference.json) の `conditions`）。

| 項目 | 値 |
| --- | --- |
| 日時（現地壁時計時刻） | 1994-02-04 20:01 |
| タイムゾーン | Asia/Tokyo |
| 緯度・経度 | 38n15 / 140e53 |
| 黄道 | トロピカル |
| ハウス方式 | Placidus |

外部ソース側で次を本アプリの既定に合わせる。UI の文言はサイトや版によって違うので、
**名前ではなく意味で合わせる**こと。

- トロピカル黄道（サイデリアルにしない／アヤナムシャを適用しない）
- 地心位置（出生地を観測地点とする topocentric にしない）
- 視位置（Swiss Ephemeris の既定。幾何学的位置にしない）
- ノードは True / Mean のどちらを見ているかを確認する（`trueNode` と `meanNode` は別物）
- Lilith は Mean / True（osculating）のどちらかを確認する（両者は最大 30° ずれる）

### 方式表記が無いときは「速度」から判別する

astro.com の出力は「リリス」「平均交点」のように方式を明示しないことがある。
そのとき**速度欄から物理的に判別できる**ので、推測しない。

平均位置は定義上つねに一定速度で動く。その値は軌道の周期から直接出る。

| 対象 | 周期（天文学的事実） | 平均位置の速度 | 判別 |
| --- | --- | --- | --- |
| Lilith（月の遠地点） | 近地点移動 約 8.85 年 | `360 / (8.85 × 365.25)` ≒ **6.7′/日 順行** | この値なら `meanLilith` |
| ノード（月の交点） | 交点後退 約 18.6 年 | `360 / (18.6 × 365.25)` ≒ **3.2′/日 逆行** | この値なら `meanNode` |

接触（osculating）位置はこの一定速度から外れ、振動する。
**オスキュレーティング Lilith は逆行することがあり、真交点は稀に順行する**ため、
速度が上の値から外れていたり符号が合わなかったりすれば接触位置のほう。

これは天文学的事実からの導出であって、占星術的慣習でも記憶でもない。

### astro.com の JD 欄をそのまま使わない

データ書に出る `JD ... TT` は**地球時（TT）基準**。本アプリの `JulianDay` は **UT 基準**なので、
転記すると ΔT ぶん（1994 年で約 60 秒）ずれる。

```
JD_UT = JD_TT − ΔT / 86400
```

照合に使うのはサイン＋度分秒だけで、JD は転記しない。
ただしプローブ出力の JD が正しいかを確かめる検算には使える。

JPL Horizons を使う場合は、地心（`500@399`）・黄道座標・その時代の黄道面（ecliptic of date）・
時刻系は UT で指定すると本アプリの既定と揃う。

### 3. 転記する

[test/external/](../test/external/) に JSON を置く。
**ファイルを足すだけでよく、テストコードの変更は不要**（ディレクトリ内の全 `*.json` が自動で対象になる）。

```jsonc
{
  "source": {
    "name": "astro.com (Astrodienst) Extended Chart Selection",
    "kind": "swephBased",          // swephBased | independent
    "url": "https://...",          // 再現できる URL があれば
    "retrievedOn": "2026-09-28",
    "retrievedBy": "..."
  },
  "conditions": { /* 基準チャートと一致させる。テストが照合する */ },
  "verifiedAgainstEngineVersion": "2.10.03",  // 照合時のエンジン版数
  "toleranceArcminutes": 1.0,
  "observations": [
    { "body": "sun", "sign": "scorpio", "degrees": 22, "minutes": 45, "seconds": 18, "retrograde": false }
  ],
  "angles": [
    { "point": "ascendant", "sign": "gemini", "degrees": 13, "minutes": 0, "seconds": 55 }
  ]
}
```

- `body` は [`EphemerisBody`](../lib/domain/ephemeris/ephemeris_body.dart) の内部 ID。
- `sign` はサインの内部 ID（`aries` 〜 `pisces`）。
- `seconds` は省略可。分までしか表示しないソースでは省くと、許容誤差が自動で 0.5′ 広がる。
- `retrograde` は省略可。記載があれば逆行状態も照合する。
- `point` は `ascendant` / `midheaven` / `vertex`。

> **上の例に書いてある数値は fixture 自身の値**（書式を示すためのもの）。
> これをそのまま JSON に写してはいけない。それでは「fixture と fixture を比べる」ことになり、
> テストは通るのに何も検証していない状態になる。
> 必ず外部ソースの画面に出ている値を転記すること。

**度分秒をそのまま書く**設計にしているのは、転記時に人間が十進度へ換算しなくて済むようにするため。
換算は [`longitudeFromSign()`](../test/support/sign_notation.dart) が行う。

### 4. 自動照合を確認する

```bash
flutter test test/verification/external_agreement_test.dart
```

不一致は次のように報告される。

```
sun: fixture=scorpio 22°45'18" (232.75504747139388°) / 外部=sun aries 0°00'00" (0.0°)
     / 差=7634.70' (許容 1.00')
```

## 許容誤差の考え方

既定は 1.0′。上限は 2.0′ で、これは
[external_agreement_test.dart](../test/verification/external_agreement_test.dart) が機械的に強制する。

- astro.com は分までしか表示しないため、表示丸めだけで最大 0.5′ ずれる。1′ あれば表示丸めと転記を吸収できる。
- **2′ より広げてはいけない。** 1994 年の ΔT は約 60 秒で、月はその間に約 0.5′ 進む。
  つまり UT と ET を取り違えた場合の誤差がちょうどこの桁に出る。
  許容誤差を広げると、検出したい系統誤差そのものを隠してしまう。

広げる必要が生じた場合は、理由を説明して承認を得ること（CLAUDE.md「テストを緩めて通さない」）。

## 再照合が必要になるタイミング

いずれもテストが落ちて教えてくれるので、覚えておく必要はない。

| 変化 | 落ちるテスト | 理由 |
| --- | --- | --- |
| エンジン（`sweph`）の版が上がった | 照合時のエンジン版数が fixture と一致する | 別バージョンでの照合結果は保証にならない |
| 基準チャートを変えた | 照合条件が fixture の基準チャートと一致する | 別の日時・場所の照合結果は使えない |
| fixture を採り直して値が変わった | 各天体の一致テスト | 実測値が動いたので再確認が必要 |

## 現在の状況

`flutter test` を実行すると、毎回この行が出る。

```
[外部照合] astro.com ... (swephBased): 天体 0/20・アングル 0/3 件転記済み / 未照合: sun, moon, ...
[外部照合] 独立系統（JPL Horizons 等）の照合記録がありません。
```

**転記が 0 件の間は、外部照合は未実施。** テストは通るが、それは
「転記された値がすべて一致している」という意味であって、
「天体位置が外部ソースと一致している」という意味ではない。
