# スニペット — 設計

日付: 2026-12-16
状態: 実装済み (2026-12-16)

## 目的

Mermaid の図を書きやすくしたい。図の種類ごとに書き方が違い、記号（`||--o{`、`->>` など）も覚えにくい。

ノート丸ごとのテンプレート（⌘T）ではなく、書いている途中でひな形を差し込む「スニペット」を作る。

- 自分で足せる。VS Code と同じ形式の `snippets.json` に書く
- Mermaid の図のひな形は、組み込みのスニペットとして入れる
- Mermaid のブロックの中では、図の種類に合ったキーワードと記号も補完する

テンプレート（⌘T）は変えない。スニペットを Sumi の中で編集する画面は作らない。

## snippets.json

### 場所と開き方

- `keymap.json` と同じフォルダ（`Customization.dir`、ライブラリのフォルダ）に置く
- 設定 › キーに「Snippets」の欄を作り、「snippets.json」と「開く」ボタンを置く。`keymap.json` の欄の下に置く
- ファイルがなければ、見本を書いたものを作ってから開く（見本は下の「見本」）
- 読み直すのは `keymap.json` と同じ時（Sumi の起動時と、Sumi に戻った時）。中身が変わった時だけエディタに渡し直す

### 形式

VS Code のスニペットファイルと同じ。いちばん外は、スニペットの名前をキーにしたオブジェクト。

```jsonc
{
  // コメントを書ける
  "議事録の見出し": {
    "prefix": "mtg",
    "body": ["## ${1:議題}", "", "- 決定: $2", "- 次: $0"],
    "description": "会議メモ"
  },
  "Mermaid: API の流れ": {
    "prefix": ["api", "apiflow"],
    "scope": "mermaid",
    "body": ["sequenceDiagram", "    ${1:Client}->>${2:API}: ${3:request}", "    $2-->>$1: response"]
  }
}
```

| キー | 必須 | 中身 |
| --- | --- | --- |
| `prefix` | ○ | 文字列、または文字列の配列。空の文字列は使えない |
| `body` | ○ | 文字列、または文字列の配列（配列は改行でつなぐ） |
| `description` | | 候補の横に出す説明 |
| `scope` | | 出る場所。下の「どこで出るか」 |

- コメント（`//` から行末まで、`/* … */`）と、最後の要素のあとのカンマは読み飛ばす（VS Code のファイルをそのまま貼れるように）。文字列の中の `//` はコメントとみなさない
- VS Code の他のキー（`isFileTemplate` など）は無視する

### body の書き方

| 書き方 | 意味 |
| --- | --- |
| `$1`、`$2` … | 入力位置。Tab で番号順に移る |
| `${1:初期値}` | 入力位置。初期値が選ばれた状態で入る |
| `${1\|a,b,c\|}` | 選択肢。Sumi では最初の値（`a`）を初期値として入れる |
| `$0` | 最後にカーソルを置く位置。なければ本文の終わり |
| 同じ番号を2か所 | 同じ入力位置として、両方に同じ文字が入る |
| `$CURRENT_YEAR` など | 日付と時刻の変数（下の表）。`${CURRENT_YEAR}` とも書ける |
| `\$`、`\}`、`\\` | 文字そのもの |

使える変数: `CURRENT_YEAR`、`CURRENT_YEAR_SHORT`、`CURRENT_MONTH`、`CURRENT_DATE`、`CURRENT_HOUR`、`CURRENT_MINUTE`、`CURRENT_SECOND`。値はスニペットを入れた時点のもの。

知らない変数（`$TM_FILENAME` など）は、変数名をそのまま初期値にした入力位置にする（VS Code と同じ）。

初期値に `{` `}` か改行が入る時は、CodeMirror の入力位置にできないので、初期値をただの文字として入れ、その直後を入力位置にする。入れ子（`${1:a ${2:b}}`）は、外側だけを入力位置にする。

本文の字下げはそのまま入れ、2行目以降の行頭には、スニペットを入れた行の字下げを足す。

### 入れたあとの操作

- Tab で次の入力位置、Shift+Tab で前の入力位置へ移る
- Esc、または最後の入力位置から先へ進むと終わる
- 入力位置にいる間だけ、Tab をこの移動に使う。それ以外の Tab（リストの字下げ、補完の決定など）は今までどおり
- Vim モードでも同じ（挿入モードで入るので、そのまま入力できる）。挿入モードを抜けた時も終わる

### 書き間違い

設定の「Snippets」の欄に、`keymap.json` と同じく問題点を並べる。問題のあるスニペットだけを飛ばし、残りは使う。

- 「snippets.json is not valid JSON」— JSON として読めない（全部使えない）
- 「“%@” needs a prefix」— `prefix` がない、または空
- 「“%@” needs a body」— `body` がない、または文字列でも文字列の配列でもない

## どこで出るか（scope）

| `scope` | 出る場所 | 呼び出し方 |
| --- | --- | --- |
| なし、または `markdown` | 文章の中（コードブロックの外） | `/` メニュー |
| 言語名（`mermaid`、`python` など） | その言語のコードブロックの中 | prefix を打つと補完の一覧に出る |

- `scope` はカンマ区切りで複数書ける（`"markdown,mermaid"`）。大文字小文字は区別しない
- 言語名は、コードブロックの最初の行（` ```python `）の言語名と比べる。別名（`py` など）はそのまま比べ、言い換えはしない
- `/` メニューでは、スニペットは今の項目（見出し、表など）の後ろに並ぶ。表示は名前、横に prefix。`/` のあとに打った文字で、名前と prefix の両方を絞り込む
- コードブロックの補完では、prefix で絞り込み、表示は prefix、横に名前（`description` があればそれ）。その言語の補完（今のもの）より上に出す
- 同じ名前のスニペットが組み込みと自分の両方にあれば、自分のものだけを使う

## 組み込みの Mermaid スニペット

### 図のひな形

次の11種類。どれも図として描ける最小の中身を入れ、名前を変える所を入力位置にする。

| 名前 | prefix（= 1行目の書き出し） |
| --- | --- |
| Flowchart | `flowchart` |
| Sequence diagram | `sequenceDiagram` |
| ER diagram | `erDiagram` |
| Class diagram | `classDiagram` |
| State diagram | `stateDiagram-v2` |
| Gantt chart | `gantt` |
| Pie chart | `pie` |
| Mind map | `mindmap` |
| Git graph | `gitGraph` |
| User journey | `journey` |
| Timeline | `timeline` |

出し方は2通り:

- ` ```mermaid ` のブロックの1行目で、図の種類の名前を打つ（`er` で `erDiagram`）。決めるとひな形が入る。ブロックの下の行にすでに中身がある時は、種類の名前だけを入れる
- 文章の中の `/` メニューに「Mermaid: ER diagram」などとして並べる。決めると ` ```mermaid ` から ` ``` ` までのブロックごと入る

日本語表示の時は、`/` メニューの名前を日本語にする（「Mermaid: ER 図」など）。

### 2行目以降の補完

ブロックの中の最初の空でない行から図の種類を決め、その種類のキーワードと記号を補完の一覧に出す。

| 図 | キーワード | 記号 |
| --- | --- | --- |
| flowchart / graph | `subgraph`、`end`、`direction`、`classDef`、`class`、`click`、`style`、`linkStyle`、`TD`、`LR`、`BT`、`RL` | `-->`、`---`、`-.->`、`==>`、`--o`、`--x`、`<-->` |
| sequenceDiagram | `participant`、`actor`、`as`、`Note over`、`Note left of`、`Note right of`、`loop`、`alt`、`else`、`opt`、`par`、`and`、`critical`、`break`、`rect`、`end`、`activate`、`deactivate`、`autonumber` | `->>`、`-->>`、`->`、`-->`、`-x`、`--x`、`-)`、`--)` |
| erDiagram | `PK`、`FK`、`UK`、`string`、`int`、`float`、`boolean`、`date`、`datetime` | `\|\|--o{`、`\|\|--\|{`、`\|\|--\|\|`、`}o--o{`、`\|o--o{`、`}\|..\|{` |
| classDiagram | `class`、`namespace`、`note`、`<<interface>>`、`<<abstract>>` | `<\|--`、`*--`、`o--`、`-->`、`..>`、`..\|>`、`--` |
| stateDiagram | `state`、`note`、`end note`、`direction`、`[*]` | `-->` |
| gantt | `title`、`dateFormat`、`axisFormat`、`section`、`excludes`、`done`、`active`、`crit`、`milestone`、`after` | |
| その他 | なし（今の単語の補完だけ） | |

- キーワードは、英字を2文字打った時に出す（今のコードブロックの補完と同じ）
- キーワードを最後まで打った時は、一覧を閉じる（Enter で改行できるように）
- ラベルやメッセージの中（`[…]` の中、`:` の後ろなど）と、記号の前に名前がない行頭では、記号を出さない（`[*]` と `<<…>>` は行頭でも出す）
- 記号は、その図の記号のどれかの書き出しになる記号（`-`、`=`、`<`、`|`、`}` など、英字以外）を1文字打った時に出し、打った続きで絞り込む
- 同じブロックにすでに出てきた名前（エンティティ、ノードなど）も、今までどおり候補に出す

## 作り

### Swift: `Shared/Snippets.swift`（テストを先に書く）

- `SnippetFile.parse(_ text: String) -> (snippets: [Snippet], problems: [Problem])`
  - JSON5 として読み（コメントと最後のカンマを許す）、上の「書き間違い」の問題点を返す
- `struct Snippet: Equatable { name, prefixes: [String], body: String, description: String?, scopes: [String] }`
  - `body` は配列を改行でつないだもの。`scopes` は小文字にし、空なら `["markdown"]`
- `body` の `$1` や変数は変換せず、書かれたまま持つ。日付の変数は入れた時点の値が要るので、変換はエディタ（JS）で決めた瞬間に行う

### Swift: その他

- `Customization` に `snippetsFile`、`snippets`、`snippetProblems`、`openSnippets()` を足す。`reload()` で読む
- `EditorWebView` の `wantOptions`（エディタへの設定）に `snippets` を足す。変わった時だけ渡す
- 設定画面に「Snippets」の欄
- ようこそノートのカスタマイズの説明に `snippets.json` を一行足す（新しく作られるノートだけ）

### エディタ: `web/src/snippets.js`（新規）

- VS Code の body → CodeMirror の `snippet()` の書き方への変換。規則は上の「body の書き方」のとおり（選択肢は最初の値、変数は値、CodeMirror で特別な意味になる文字は逃がす）
- 組み込みの Mermaid スニペット（英語と日本語の名前）と、図の種類ごとのキーワード・記号の一覧
- `/` メニューの項目と、コードブロックの補完の項目を作る関数

`main.js` は、`SLASH` の後ろにスニペットの項目を足し、`codeSource` の前にスニペットと Mermaid の補完を足す。

### 確かめ方

- `Shared/Snippets.swift`: SumiTests にテスト（コメントと最後のカンマ、prefix が配列、body が配列、問題点、scope の既定値）
- 変換と補完: エディタのページをブラウザで開いて確かめる（キー入力を送ると日本語入力でノートが壊れるので、アプリにはキー入力を送らない）
  - `window.sumi.setOptions` にスニペットを渡し、補完の一覧と、決めた後の本文を JS から調べる
- アプリ: 設定画面の「Snippets」の欄と問題点の表示を画面で確かめる。キー操作はユーザーに試してもらう

## 見本（初めて開いた時に作る snippets.json）

```jsonc
{
  // Snippets for the editor. Saved changes apply when you return to Sumi.
  // "scope": none or "markdown" → the / menu; a language such as "mermaid" → completions in that code block.
  // In "body": $1 $2 … are the places Tab moves to, ${1:text} has a default, $0 is where the cursor ends.
  "Meeting notes": {
    "prefix": "mtg",
    "body": ["## ${1:Topic}", "", "- Decided: $2", "- Next: $0"],
    "description": "Heading and bullets for a meeting"
  }
}
```

日本語表示の時は、コメントと見本の名前・本文を日本語にする。
