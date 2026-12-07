# sumi コマンドとフォルダ用ウインドウ — 設計

日付: 2026-12-07
状態: 実装済み (2026-12-08)

> **一部置き換え（2026-12-08）:** フォルダ用ウインドウ、ファイル用ウインドウ、`-n` / `-w`（`instance` / `wait`、ウインドウを閉じた通知）、最近使った項目は、`2026-12-08-folders-in-sidebar-design.md` で置き換える。フォルダとファイルはメインウインドウのサイドバー「フォルダ」で扱う。それ以外（パスの扱い、`sumi config`、コマンドのインストール、エラーの扱いなど）はこの設計のまま。

## 目的

VS Code の `code` コマンドのように、端末から Sumi を操作できるようにする。

- `sumi .` でフォルダを、`sumi notes/todo.md` でファイルを開く。どちらもライブラリには取り込まず、元の場所で直接編集する
- `sumi config` で Sumi の設定を参照・変更する
- 開いた外部ファイル・フォルダを「最近使った項目」として覚え、すぐ開き直せるようにする

Sumi は Markdown 専用のエディタで、開くのも作るのも `.md` / `.markdown` / `.mdown` のファイルだけ（大文字・小文字は問わない）。

既にあるもの: 単体の `.md` ファイルを専用ウインドウで開いて直接保存する仕組み（`FileOpener`、`FileNoteView`、`LibraryStore(file:)`）。今回はこれを土台にする。

## 対象外

- フォルダ用ウインドウでのファイルの新規作成・名前変更・削除（必要になったら追加する）
- 外部ファイルをライブラリの検索や `[[リンク]]` の対象にすること
- CLI からのノート操作（`sumi new` / `sumi search` など）
- CLI からの iCloud 同期・アップデート・クイックノートのショートカット・vimrc の変更（設定画面で行う）
- フォルダを開く既定の App になること。フォルダは「この App で開く」と Dock へのドロップで開けるが、Finder でダブルクリックしたときは今までどおり Finder で開く

## 前回の説明からの変更点

1. **vimrc は CLI の対象外にした。** vimrc はファイルではなく App の設定内に保存されているため、`--edit` で開く仕組みは手間に見合わない
2. **「最近使った項目」は App 独自の一覧にした。** `NSDocumentController` の標準の一覧は、NSDocument を使わない SwiftUI の App ではメニューに自動では出ない。フォルダを扱うには対応する書類の種類を宣言する必要もある。自前の一覧のほうが単純で、テストもしやすい
3. **存在しない `.md` ファイルは CLI 側で作る。** URL スキームは Web ページからも呼べるため、App 側にファイルを作る処理を置かない

## 全体の構成

```
sumi (CLI) ──┬─ open / URL スキーム ──────────▶ Sumi.app  … ファイル・フォルダを開く
             ├─ CFPreferences に直接書き込む ──▶ 設定ファイル (local.sumi.Sumi)
             └─ 分散通知 ◀──────────────────▶ Sumi.app  … 設定の反映、ウインドウが閉じたことの通知
```

### 新しく作るもの

| 場所 | 役割 |
| --- | --- |
| `Shared/SettingsSchema.swift` | CLI から扱う設定項目の定義（CLI での名前、UserDefaults のキー、型、選べる値、既定値）。App と CLI の両方でビルドする |
| `Shared/CLIProtocol.swift` | バンドル ID、URL スキームの組み立てと解析、分散通知の名前。両方でビルドする |
| `Shared/PathResolver.swift` | 引数を絶対パスにし、ファイル・フォルダ・新規ファイル・エラーに分ける。両方でビルドする |
| `SumiCLI/main.swift` | `sumi` コマンド本体（引数の解析、出力、終了コード） |
| `Sumi/FolderView.swift` | フォルダ用ウインドウ（ファイルの木＋エディタ） |
| `Sumi/RecentItems.swift` | 最近使った項目の記録と一覧 |
| `Sumi/CommandLineInstaller.swift` | `/usr/local/bin/sumi` へのリンクの作成 |
| `SumiTests/` | `Shared/` のテスト |

### 変更するもの

- `project.yml`: `SumiCLI`（コマンドラインツール）と `SumiTests` のターゲットを追加する。`SumiCLI` は `Sumi.app/Contents/Helpers/sumi` に組み込んで署名する。`Contents/MacOS/` に置くと、大文字小文字を区別しないファイルシステムで本体の `Sumi` と名前がぶつかるため、そこには置かない。URL スキーム `sumi` を Info.plist に登録する。書類の種類にフォルダ（`public.folder`、役割 Viewer、`LSHandlerRank` は Alternate）を加える
- `FileEditing.swift`: `FileOpener` が URL スキームとフォルダも扱えるようにする。「ファイル › 開く…」（⌘O）でフォルダも選べるようにする
- `SumiApp.swift`: フォルダ用の `WindowGroup`、メニュー（最近使った項目、コマンドのインストール）、設定変更の通知の受信を追加する
- `TelescopeView.swift`: 候補に最近使った項目を加える
- `SettingsView.swift`: 「'sumi' コマンドをインストール」ボタンを置く
- `scripts/release.sh`: `Contents/Helpers/sumi` も strip し、両アーキテクチャを含むかを確かめる
- README（英語・日本語）、`Localizable.strings`、`scripts/ja.py`

## CLI の仕様

```
sumi [オプション] [パス…]     ファイル・フォルダを開く（パスなしなら Sumi を前面に出す）
sumi config                    設定の一覧（名前、今の値、選べる値）
sumi config <名前>             1項目の値を表示
sumi config <名前> <値>        値を変更
sumi config <名前> --reset     既定値に戻す
sumi --help | -h
sumi --version | -v

オプション:
  -n, --new-window   既に開いていても新しいウインドウで開く
  -w, --wait         開いたウインドウがすべて閉じるまで終了しない
```

短いオプションはまとめて書ける（`-nw`）。知らない文字が1つでもあればエラー。

### パスの扱い

- `.`、相対パス、`~` を、端末の作業フォルダを基準に絶対パスにする。`..` は文字の上で処理する（`cd` と同じ）
- そのあと `realpath` でシンボリックリンクをすべて解決する。`/private` は残し（Finder や `⌘O` と同じ `/private/tmp/…`）、末尾の `/` は取る。App 側も同じ `PathResolver.canonicalPath` で揃える。App はパスを文字列で比べる（同じウインドウかどうか、最近使った項目の重複）ので、1つのファイルの書き方は必ず1つにする
- 存在しないファイルは、親フォルダを `realpath` で解決してからファイル名を付ける。作る前と作ったあとで同じ文字列になる
- フォルダ → フォルダ用ウインドウ
- Markdown かどうかは、実際のファイルで決める。既存のパスは `realpath` で解決したあとの拡張子で、存在しないパスは入力した名前の拡張子で判断する。リンクの名前が `a.md` でも、指す先が `notes.txt` なら Markdown ではない。CLI、App、フォルダの読み込みで同じ判断（`CLIProtocol.isMarkdown(path:)`）を使う
- 既存の通常のファイルで、Markdown → ファイル用ウインドウ（UTF-8 でなければ既存の「開けません」画面が出る）
- 既存の通常のファイルで、Markdown でない（`notes.json` など）→ `sumi: not a Markdown file: <パス>` を出し、終了コード 1。ほかの引数は処理を続ける
- 存在するが、通常のファイルでもフォルダでもないもの（`/dev/null` などのデバイス、FIFO、ソケット）→ `sumi: not a file or folder: <パス>` を出し、終了コード 1。ほかの引数は処理を続ける。リンクを解決したあとのパスを `lstat` で調べる
- 存在しないパスで、拡張子が `.md` / `.markdown` / `.mdown`、かつ親フォルダがある → CLI が空のファイルを作ってから開く。作るときは `open(O_CREAT | O_EXCL)` を使い、その間にファイルができていたら既存のファイルとして開く。作れなければ `sumi: cannot create <パス>: <理由>` を出し、終了コード 1。ほかの引数は処理を続ける
- リンク先がないシンボリックリンク、末尾に `/` を付けたファイル（`a.md/`）は、存在しないパスとして扱う。リンクの先にファイルを作ることはしない
- 存在しないパスで、拡張子が Markdown 以外（`new.txt`、`new.png` など）→ 親フォルダの有無にかかわらず `sumi: not a Markdown file: <パス>` を出し、終了コード 1。ほかの引数は処理を続ける。ファイルは作らない
- それ以外の存在しないパス（拡張子がない、Markdown だが親フォルダがない）→ `sumi: no such file or directory: <パス>` を出し、終了コード 1。ほかの引数は処理を続ける

### App を開く方法

パスごとに `sumi://open?path=<絶対パス>&instance=<…>[&wait=<トークン>]` を組み立てる。`instance` は通常 `main`、`-n` や `-w` のときは新しい UUID。これを `NSWorkspace.open(_:withApplicationAt:configuration:)` で、組み込み元の Sumi.app に渡す（`Contents/Helpers` から2階層上がった場所。環境変数 `SUMI_APP` があればそれ）。App が起動していなければ起動する。

URL を組み立てられなかったときは、ファイルの URL で代わりに開くことはしない（`instance` と `wait` が落ち、`sumi -w` が Sumi の終了まで待ち続けるため）。`sumi: cannot open <パス>` を出し、終了コード 1。ほかの引数は処理を続ける。

ただし `NSWorkspace` は、同じバンドル ID の別のコピーが起動中だと、指定した App ではなくそちらに URL を渡す。そこで送る前に `NSRunningApplication.runningApplications(withBundleIdentifier:)` を調べ、組み込み元と違う場所の Sumi が起動していれば、ファイルを作る前にエラーで終える（下の「エラーの扱い」）。パスは `realpath` で揃えてから比べる。

`NSWorkspace` の完了が 30 秒たっても届かなければ、`sumi: Sumi did not respond` を出し、終了コード 1。

App 側では `application(_:open:)` が `sumi://` の URL を受け取り、`FileOpener` に渡す。`path` が絶対パスでないとき、存在しないとき、リンクを解決したあとが通常のファイルでもフォルダでもないときは何もしない（`sumi://` のリンクは Web ページからも呼べる。FIFO を読むと App が止まる）。

### -w（待つ）

- `-w` のときは常に新しいウインドウで開く（既にあるウインドウを前面に出すだけでは、どのウインドウを待てばよいかが決まらないため）
- CLI は開くたびにランダムなトークンを付け、そのトークンのウインドウが閉じたことを知らせる分散通知 `local.sumi.Sumi.windowClosed`（`object` にトークン）を待つ
- 通知の受信は、App に URL を送る前に始める。開けたパスのトークンだけを待つ（エラーになったパスのトークンは待たない）。開けるパスが1つもなければ待たずに終える
- すべてのトークンの通知が届いたとき、またはウインドウを開いた App のプロセスが終了したときに待つのをやめる（`Waiter.wait`）。待つ間はメインの RunLoop を 0.1 秒ずつ回し、そのたびに確かめる
  - `NSWorkspace` の完了が `NSRunningApplication` を返したときは、その `isTerminated` を見る。同じバンドル ID の別のプロセスは見ない
  - 返さなかったときは、同じバンドル ID で、`bundleURL` を `realpath` で揃えたパスが組み込み元の Sumi.app と同じプロセスが1つも動いていなければ、終了したとみなす
- App 側では、ウインドウが本当に閉じるとき（`NSWindow.willCloseNotification`）に、表示中のファイルを保存してから通知を送る。保存では、まずエディタがまだ送っていない入力を受け取り（`window.sumi.flush()` を評価する。入力は止まってから 200 ms 後に送られるため）、そのあとファイルに書く。`onDisappear` は使わない（ウインドウのタブを切り替えて隠れただけでも呼ばれるため）
- フォルダ用ウインドウでも同じで、エディタの保存が終わってから通知を送る
- Markdown 専用のため、拡張子のないファイルを渡す git のエディタ（`core.editor`）としては使えない。`-w` は、Markdown ファイルを書き終えるまで待つスクリプトなどに使う

### -n（新しいウインドウ）

ウインドウに渡す値を `WindowTarget { path, instance, waitToken }` にする。値が同じなら同じウインドウ。通常は `instance` を `main` にし、同じパスなら既にあるウインドウを前面に出す。`-n` のときは新しい UUID にして、別のウインドウを開く。

### config

| CLI での名前 | UserDefaults のキー | 型 | 値 |
| --- | --- | --- | --- |
| `language` | `appLanguage` | 選択肢 | `system` `en` `ja`（次の起動から反映。CLI がその旨を表示する） |
| `appearance` | `appTheme` | 選択肢 | `system` `light` `dark`（選択肢はすべて小文字。入力は大文字小文字を問わない） |
| `theme` | `editorTheme` | 選択肢 | `themes.json` の id（`default` `solarized` `nord` …） |
| `font-size` | `fontSize` | 数値 | 10〜28 の整数（設定画面のつまみが 1 刻みのため。`13.5` はエラー） |
| `line-numbers` | `lineNumbers` | 真偽 | `on` / `off`（`true` / `false` も可） |
| `line-wrap` | `lineWrap` | 真偽 | |
| `readable-width` | `readableWidth` | 真偽 | |
| `selection-toolbar` | `selectionToolbar` | 真偽 | |
| `vim` | `vimEnabled` | 真偽 | |
| `vim-ime-switch` | `imeSwitch` | 真偽 | |
| `vim-clipboard` | `vimClipboard` | 真偽 | |
| `quick-note-hotkey` | `quickNoteHotkey` | 真偽 | |
| `show-finished` | `showFinished` | 真偽 | |
| `ai-completion` | `aiInlineCompletion` | 真偽 | |

- テーマの id は App と CLI のどちらでも同じ一覧を使えるよう `SettingsSchema` に書く。`themes.json` と一致していることはテストで確かめる
- 書き込みは `CFPreferencesSetAppValue` と `CFPreferencesAppSynchronize` で、ドメイン `local.sumi.Sumi` に行う。そのあと分散通知 `local.sumi.Sumi.settingsChanged`（`object` にキー）を送る。`CFPreferencesAppSynchronize` が失敗したら `sumi: could not save the setting` を出し、終了コード 1
- 起動中の App はこの通知を受けたら `CFPreferencesCopyAppValue` で値を読み直し、`UserDefaults.standard.set` で入れ直す。これで `@AppStorage` を使う画面にすぐ反映される
- 知らない名前、範囲外や型の違う値 → 選べる値を添えてエラーを出し、終了コード 2
- 読むときに、保存されている値が範囲外・型違い（真偽で 0 と 1 以外の数など）・選択肢にない文字列（大文字小文字も区別する）なら、既定値を表示する。ほかのツールが書いた値でも落ちない
- 一覧では名前・値・選べる値の列を揃える

## フォルダ用ウインドウ

`WindowGroup("Folder", id: "folder", for: WindowTarget.self)`、ウインドウの題名はフォルダ名。

- **左側（ファイルの木）**: `.md` / `.markdown` / `.mdown` と、それらを含むフォルダだけを表示する。隠しファイル・隠しフォルダ（`.` で始まるもの）、`node_modules` は除外する。名前順（`localizedStandardCompare`）で、フォルダを先に並べる。読み込みは別のスレッドで行い、ファイルが 5,000 件に達したら打ち切って「表示しきれません」と出す
  - パッケージ（`.app`、`.xcodeproj`、`.photoslibrary` など）の中は見ない。ホームフォルダ直下の `Library` も見ない（ほかの App のデータで、読むと時間がかかり、プライバシーの確認画面も出るため）
  - 見る項目の数にも上限（50,000 件）を設ける。`sumi ~` でも短時間で終わる。上限に達したら同じく打ち切る
  - 各フォルダでは、自分のファイルを先に一覧に入れてから中のフォルダを読む。打ち切られても、上のほうのファイル（一番上の `README.md` など）は残る。表示の順はフォルダが先のまま
  - シンボリックリンクは、リンク先が Markdown の拡張子を持つ通常のファイルのときだけ出す（リンク自身の名前ではなく、リンク先で判断する）。`text.md -> notes.txt` は出さず、`docs/README.md -> ../README.md` は出す。フォルダへのリンクと、リンク先がないリンクは出さない
- **右側（エディタ）**: 選んだファイルを `LibraryStore(file:)` で開き、既存の `FileNoteView` と同じ部品で表示する。最初は `README.md` があればそれを開き、なければ何も選ばない
- **ファイルの切り替え**: 表示中のファイルの保存が終わってから切り替える。保存では、まずエディタがまだ送っていない入力を受け取り（`window.sumi.flush()`）、そのあとファイルに書く。保存を待つ間に別のファイルが選ばれたら、最後に選んだほうに切り替える。待つ間にそのファイルが一覧から消えていたら切り替えない
- **中身の変化**: App が前面に戻ったとき（`didBecomeActive`）に木を読み直す。開いているファイルが消えていたら、選択を外す
- **最近使った項目**: ウインドウで選んだファイルは記録しない。記録するのは開いたフォルダだけ

## 同じファイルを開いた複数のウインドウ

- ファイル用ウインドウとフォルダ用ウインドウのエディタは、ファイルごとに1つのストア（`LibraryStore`）を共有する（`FileStores`）。リンクとそのリンク先も同じストアになる。片方のウインドウでの編集はもう片方にもすぐ出て、互いの編集を上書きしない
- 2つ目のウインドウを開くときは、未保存の編集がなく、ファイルがほかで変更されていれば読み直す
- ストアはウインドウが持ち、すべてのウインドウが閉じると解放される
- ウインドウを閉じる前に編集を保存する。`sumi -w` に知らせるのはそのあと（上の「-w（待つ）」）

## App からファイル・フォルダを開く

- Finder の「この App で開く」（Sumi が既定の App ならダブルクリックも）、Dock へのドロップ、「ファイル › 開く…」（⌘O）、最近使った項目、`sumi` コマンドは、すべて `FileOpener` を通る。フォルダならフォルダ用ウインドウ、ファイルならファイル用ウインドウで開き、最近使った項目に記録する
- ⌘O のパネルでは、`.md` / `.markdown` / `.mdown` のファイルとフォルダを選べる。複数選べる
- `FileOpener` は、Markdown でない通常のファイル（リンクを解決したあとの拡張子で判断）を何も言わずに無視する。`sumi://`、Finder、Dock、最近使った項目のどれから来ても同じ
- フォルダは Info.plist の書類の種類（`public.folder`、Viewer、Alternate）で受け付ける。Alternate なので、Sumi がフォルダを開く既定の App になることはない
- 開くのは、リンクを解決したパスを `lstat` で調べて、通常のファイルかフォルダのときだけ。デバイス・FIFO・ソケットは何も知らせずに無視する

## 最近使った項目

- UserDefaults の `recentItems` に、パスと種類（ファイル／フォルダ）を新しい順に最大 20 件保存する
- 記録する場面: `sumi`、`⌘O`、Finder、Dock へのドロップで開いたとき
- 一覧を出すときに存在しないものは除く
- 「ファイル › 最近使った項目を開く」のサブメニューに出す。末尾に「メニューを消去」を置く
- Telescope（⌘K）では、文字を入力したときに、名前が合う最近使った項目をノートより上に出す。何も入力していないときは出さない（⌘K → Return で最新のノートを開く今の使い方を変えないため）

## コマンドのインストール

- VS Code の「Shell Command: Install 'code' command in PATH」と同じく、アプリの中から設定する。入口は Sumi メニュー、Telescope のコマンド（`>`）、設定 › 一般の3つ
- コマンドは「'sumi' コマンドを PATH にインストール」と「'sumi' コマンドを PATH からアンインストール」。アプリのコマンドとして登録するので、`keymap.json` でキーも割り当てられる
- 設定画面には、インストール済みかどうかと、インストール／アンインストールのボタンを出す
- アンインストールで消すのは、`/usr/local/bin/sumi` がいずれかの Sumi.app の中のコマンドを指しているときだけ。ほかのプログラムの `sumi` は消さずに「インストールされていません」と知らせる
- `/usr/local/bin/sumi` から `<Sumi.app>/Contents/Helpers/sumi` へのシンボリックリンクを作る。`/usr/local/bin` がなければ作る
- 権限がなければ、`NSAppleScript` で `do shell script … with administrator privileges` を実行し、管理者パスワードを求める（`osascript` は使わない）。キャンセルされたら何も知らせない
- `/usr/local/bin/sumi` が既にあり、Sumi 以外を指している場合は、上書きする前に確認する
- 成功・失敗はダイアログで知らせる。成功時は「新しい端末で `sumi --help` を試してください」と添える

## エラーの扱い

| 状況 | 動作 |
| --- | --- |
| CLI が App の中にない（バイナリだけをコピーした） | `sumi: cannot find Sumi.app` と、次の行に「Sumi › Install 'sumi' Command in PATH でインストールするか、`Sumi.app/Contents/Helpers/sumi` へリンクを張る」旨の案内を出し、終了コード 1 |
| 組み込み元とは別の Sumi が起動中 | `sumi: another copy of Sumi is running (<パス>). Quit it, or use the sumi command of that copy.` を出し、終了コード 1。App には何も送らず、ファイルも作らない |
| App が 30 秒たっても応答しない | `sumi: Sumi did not respond` を出し、終了コード 1 |
| App を起動できない | `NSWorkspace` のエラー文を出し、終了コード 1 |
| `sumi config` で不正な名前や値 | 選べる値を表示し、終了コード 2 |
| 設定を保存できない | `sumi: could not save the setting` を出し、終了コード 1 |
| Markdown でないファイル（既存、または作ろうとした名前。CLI） | `sumi: not a Markdown file: <パス>` を出し、終了コード 1。ほかの引数は処理を続ける。ファイルは作らない |
| 存在するが通常のファイルでもフォルダでもない（CLI） | `sumi: not a file or folder: <パス>` を出し、終了コード 1。ほかの引数は処理を続ける |
| `sumi://` の URL を組み立てられない（CLI） | `sumi: cannot open <パス>` を出し、終了コード 1。ほかの引数は処理を続ける |
| 通常のファイルでもフォルダでもない、または Markdown でないファイル（App） | 何もしない |
| UTF-8 でないファイル | App の既存の「開けません」画面 |
| フォルダを読めない（権限など） | フォルダ用ウインドウに「このフォルダを開けませんでした」を出す |

## テスト

`SumiTests`（XCTest）で `Shared/` をテストする:

- `PathResolver`: `.`、`..`、相対パス、`~`、末尾の `/`、シンボリックリンク、存在しない `.md`（親あり／なし）、存在しない拡張子なしのパス、`/dev/null` と FIFO（`.unsupported`）、既存の `notes.json`・存在しない `new.txt` と `new.png`（`.notMarkdown`）、`link.md -> real.txt`（`.notMarkdown`）と `link.md -> a.md`（`.file`）
- `FolderScanner`: リンクはリンク先で判断すること（`text.md -> notes.txt` は出さない）
- `CLIProtocol.isMarkdown(path:)`: `.md` / `.markdown` / `.mdown` だけを大文字・小文字を問わず Markdown とすること
- `SettingsSchema`: 真偽の書き方（`on` / `true` / `1`）、範囲外の数値、知らない選択肢、保存されている値が選択肢にないとき、テーマ一覧が `themes.json` と一致すること
- `CLIProtocol`: URL の組み立てと解析の往復（空白・日本語・`#`・`&` を含むパス）、組み立てた URL が常に `sumi://` であること、絶対パスでない `path` を拒むこと

動作確認（手で行う）:

- 作業用ライブラリ（`SUMI_LOCAL_ROOT`）で起動し、使い捨てのフォルダに対して `sumi .`、`sumi a.md`、`sumi new.md`、`sumi -n .`、`sumi -w a.md` を試す
- `sumi config theme nord` が起動中の画面にすぐ反映されること
- ファイルの木とエディタは画面で確かめる。キー入力を送り込む方式は使わない（JIS 配列と日本語入力の組み合わせで本物のノートを壊すおそれがあるため）

## バージョン

MARKETING_VERSION を 0.10.0 に上げる。
