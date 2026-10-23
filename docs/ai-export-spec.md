# AI 出力仕様

計算結果を AI へ渡すための出力形式。初回要件定義のスキーマをここに固定する。
実装は Phase 8（[roadmap.md](roadmap.md)）。

**このファイルに天体位置の実数値を書かない。** 構造と型だけを示す。
サンプルに具体的な黄経・度数を埋めると、それが期待値として参照されてしまう。

---

## 1. 原則

### アプリは解釈しない

出力するのは計算結果だけ。占星術的な意味づけ・読み・アドバイスを文面に含めない。
解釈は受け取った AI 側の仕事。

### 表示フィルタと出力フィルタは別の状態

**最も間違えやすい点。** チャート上でメジャーアスペクトだけ表示していても、
AI 出力にはメジャー・マイナー・7 ハーモニックを含められること。

出力範囲は利用者が選択する。最低限の単位:

天体 / ハウス / 感受点 / 小惑星 / メジャー / マイナー / 5 ハーモニック /
7 ハーモニック / 9 ハーモニック / 計算設定

### 計算方式を必ず同梱する

ハウス方式・Node 方式・Lilith 方式・Part of Fortune 式・プログレスの年長は、
**どれを使ったかで値が変わる。** 方式が分からない数値は AI にとって解釈不能なので、
出力から落とさない。Lilith は Mean と Osculating で最大 30° 程度ずれる。

### JSON キー・内部 ID は英語で固定

日本語を一切含めない。値も内部 ID（`sun`、`scorpio`、`placidus`、`trine`）を使う。
日本語表示名は [astrology_labels.dart](../lib/presentation/l10n/astrology_labels.dart) にのみ存在し、
JSON には出ない。これはテストで機械的に確認する（Phase 8 の完了条件）。

---

## 2. JSON 出力

### トップレベル

```jsonc
{
  "metadata": { },
  "settings": { },
  "charts": [ ],
  "crossChartAspects": [ ]
}
```

**`charts` は配列**（`D-23`）。重ねて見ている 2 枚（ネイタルとトランジット）を
両方入れる。`crossChartAspects` はどの 1 枚にも属さないのでトップレベルへ出す。
`from` がネイタルの点を指すのに、その点の位置が出力に無いという状態を避けるため
（AI へ渡すデータの完全性）。

配列の順は**内側から外側**。ネイタルが先で、重ねたチャートが後。
1 枚だけのときは要素 1 件の配列。

### metadata

| キー | 型 | 内容 |
| --- | --- | --- |
| `generatedAt` | string | 出力時刻（ISO 8601、オフセット付き） |
| `appVersion` | string | `pubspec.yaml` の `version` |
| `calculationEngine` | string | 計算エンジン名。`EphemerisEngineInfo.name` |
| `calculationEngineVersion` | string | エンジン版数。`EphemerisEngineInfo.version` |
| `schemaVersion` | string | この出力スキーマの版（**要判断 `D-16`**） |

エンジン名と版数はハードコードせず、[`EphemerisGateway.engineInfo`](../lib/domain/ephemeris/ephemeris_gateway.dart) から取る。

### settings

| キー | 型 | 内容 |
| --- | --- | --- |
| `houseSystem` | string | `HouseSystem` の内部 ID |
| `lunarNodeType` | string | `trueNode` / `meanNode` |
| `lilithType` | string | `meanLilith` / `osculatingLilith` / `interpolatedLilith` |
| `partOfFortuneFormula` | string | `dayNightSwitching` / `fixedDayFormula` |
| `orbProfiles` | object | チャート種別ごとのオーブ。下記 |
| `enabledAspectTypes` | string[] | 有効な `AspectType` の内部 ID |
| `enabledPoints` | string[] | 有効な感受点の内部 ID |
| `enabledAsteroids` | string[] | 有効な小惑星の内部 ID |
| `zodiac` | string | `tropical` / `sidereal` |
| `progressionYearLength` | string | `siderealYear` / `tropicalYear` / `julianYear` |

> `zodiac` と `progressionYearLength` は要件定義の一覧には無いが、
> 「どの方式を使ったかを出力に含める」という要求に該当するため追加した。

`orbProfiles` の形:

```jsonc
{
  "natal":       { "<aspectTypeId>": 0.0 },
  "transit":     { "<aspectTypeId>": 0.0 },
  "progressed":  { "<aspectTypeId>": 0.0 }
}
```

> キーは `ChartType` の内部 ID に揃える（`progressed`。当初 `progression` と
> 書いていたが、`chart.chartType` と同じ語にしておくと受け取った側が
> チャート種別から対応するプロファイルを直接引ける）。

`enabledAspectTypes` / `enabledPoints` / `enabledAsteroids` は
**AI 出力設定の値を入れる**（チャートの表示フィルタではない）。

`progressionYearLength` と `orbProfiles.progressed` は、**`charts` に
progressed が入っていなくても設定値を出す。** 「どの方式で計算する設定だったか」
は後からの解釈に要る。progressed の出力自体は Phase 6 の残りで足す。

### charts の各要素

| キー | 型 | 内容 |
| --- | --- | --- |
| `chartType` | string | `natal` / `transit` / `progressed` |
| `houseReference` | string | 在室ハウスをどのチャートのカスプで判定したか（`D-22`）。自分自身なら `chartType` と同じ |
| `birthData` | object | 下記 |
| `targetDateTime` | string \| null | 対象日時。natal では null |
| `progressedDateTime` | string \| null | progressed のみ。内部計算に使った日時 |
| `planets` | object[] | 主要 10 天体 |
| `angles` | object[] | ASC / MC / DSC / IC / Vertex / Anti-Vertex |
| `nodes` | object[] | North Node / South Node |
| `lilith` | object | 選択された方式の Lilith |
| `partOfFortune` | object | Part of Fortune |
| `chiron` | object | Chiron |
| `asteroids` | object[] | 有効な小惑星 |
| `houses` | object[] | 12 ハウスのカスプ |
| `aspects` | object[] | 同一チャート内のアスペクト |

`birthData`:

```jsonc
{
  "name": "<string>",
  "localDateTime": "<ISO 8601、オフセットなしの壁時計時刻>",
  "timeZone": "<IANA ID。例 Asia/Tokyo>",
  "utcDateTime": "<ISO 8601、UTC>",
  "julianDay": 0.0,
  "placeName": "<string>",
  "latitude": 0.0,
  "longitude": 0.0
}
```

壁時計時刻と UTC の**両方**を入れる。どちらか一方だと、AI 側がタイムゾーン変換を
やり直して誤差を生む余地が残る。`julianDay` も入れて計算の起点を明示する。

### 感受点の共通フィールド

`planets` / `angles` / `nodes` / `lilith` / `partOfFortune` / `chiron` / `asteroids` が共通で持つ:

| キー | 型 | 内容 |
| --- | --- | --- |
| `id` | string | 内部 ID |
| `longitude` | number | 黄経（0 以上 360 未満） |
| `sign` | string | サインの内部 ID |
| `degreeInSign` | number | サイン内度数 |
| `house` | number \| null | 在室ハウス（1〜12） |
| `isRetrograde` | boolean | 逆行。角度から導出される天文学的事実 |

種別ごとの追加フィールド:

| 対象 | 追加キー |
| --- | --- |
| `planets` / `chiron` / `asteroids` | `latitude`, `distanceAu`, `longitudeSpeedPerDay` |
| `angles` | `kind`（`ascendant` / `midheaven` / `descendant` / `ic` / `vertex` / `antiVertex`）, `isDerived` |
| `nodes` | `direction`（`north` / `south`）, `nodeType` |
| `lilith` | `lilithType` |
| `partOfFortune` | `formula`, `isDayChart` |
| `asteroids` | `asteroidType` |

`angles` の `isDerived` は、エンジンが返した点（ASC / MC / Vertex）か
導出した点（DSC / IC / Anti-Vertex）かの区別。
`partOfFortune` の `isDayChart` は**判定に使った昼夜フラグ**で、
境界付近の扱いが流派で分かれるため必ず出力する。

`houses`:

```jsonc
{
  "house": 1,
  "cuspLongitude": 0.0,
  "sign": "<signId>",
  "degreeInSign": 0.0
}
```

### アスペクト

`aspects` の各要素:

| キー | 型 | 内容 |
| --- | --- | --- |
| `from` | object | `ChartPointRef`。下記 |
| `to` | object | `ChartPointRef` |
| `aspectType` | string | `AspectType` の内部 ID |
| `category` | string | `major` / `minor` / `harmonic5` / `harmonic7` / `harmonic9` |
| `harmonic` | number | ハーモニック数 |
| `exactAngle` | number | 理論角度 |
| `actualSeparation` | number | 実分離角 |
| `orb` | number | `abs(actualSeparation - exactAngle)` |

`ChartPointRef` の形:

```jsonc
{ "chartType": "<natal|transit|progressed>", "pointId": "<内部 ID>" }
```

`crossChartAspects` は**トップレベル**に出す（`D-23`）。

**`chartType` を落とさないこと。** `crossChartAspects` は `from` と `to` の
`chartType` が異なる。色やセクション分けだけで区別し、データから消す実装にしない。

同一ペアに複数のアスペクトが成立した場合（Trine と Trinovile）、
**候補を破棄せず両方出力する。** 深い読みではその重複自体に意味があるため。

---

## 3. 日本語テキスト出力

人間が読め、そのまま AI へ貼れる形式。日本語表示名を使う。

実装は `lib/presentation/export/chart_text_builder.dart`。
**presentation 層に置いてある。** 日本語の表示名は `astrology_labels.dart` に
しか置かない決まり（CLAUDE.md）なので、日本語を組み立てる処理は
ドメインへ置けない。英語キーだけの JSON（`ChartJsonEncoder`）は domain 層。

**アスペクトは両端が出力に入っているものだけ出す**（JSON と同じ規則。
判定は `AiExportScope.allowsAspect` の 1 か所）。片端だけだと
「位置が出力に無い点とのアスペクト」が並び、相手の度数が分からない。

### 含める項目

- チャート種別
- 出生情報（名前・生年月日時・タイムゾーン・出生地・緯度経度）
- 対象日時
- Progressed Date（プログレスの場合）
- 計算設定（ハウス方式・Node・Lilith・Part of Fortune 式・年長・オーブプロファイル）
- 天体
- 感受点
- 小惑星
- ハウス
- アスペクト
- クロスチャートアスペクト

### 構造

数値は実装時に計算結果から埋める。ここでは**プレースホルダで構造だけ**示す。

```text
【チャート種別】
ネイタル

【出生情報】
名前: <名前>
生年月日時: <YYYY年M月D日 H:MM>（<IANA タイムゾーン>）
出生地: <地名> 緯度 <lat> / 経度 <lon>

【計算設定】
ハウスシステム: プラシーダス
ノード: トゥルーノード
リリス: ミーンリリス
パート・オブ・フォーチュン: 昼夜切替（判定: <昼|夜>）

【天体】
太陽  <サイン> <度>°<分>'<秒>"  第<N>ハウス  <順行|逆行>
月    <サイン> <度>°<分>'<秒>"  第<N>ハウス  <順行|逆行>
...

【ハウス】
第1ハウス  <サイン> <度>°<分>'
...

【アスペクト】
<天体名> <アスペクト名> <天体名>  オーブ <度>°<分>'  （<分類>）
...

【クロスチャートアスペクト】
ネイタル<天体名> × トランジット<天体名>  <アスペクト名>  オーブ <度>°<分>'
```

### 守ること

- **クロスチャートではチャート種別を文字列として書く。**「ネイタル太陽」「トランジット土星」。
  AI は色を見られないので、所属が文面から分からないと解釈できない。
- 逆行を明示する。
- 度分秒は表示用。**丸める前にサインを判定する**（[domain-model.md](domain-model.md) §2.3）。
- 使用した計算方式を省略しない。

---

## 4. 要判断

実装前に決める必要があるもの。回答は [decisions.md](decisions.md)。

| ID | 内容 |
| --- | --- |
| `D-16` | `metadata.schemaVersion` を入れるか（要件定義には無い追加案） |
| `D-17` | 黄経の小数桁数。AI へ渡す際に何桁まで出すか |
