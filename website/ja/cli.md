# コマンド `fhl`

`fhl` は、Markdown（GFM と脚注）とソースコードのファイルを、コードブロックをハイライトした HTML に変換します。書き出すのは本文だけの HTML と、コードの配色を収めた `highlight.css` なので、HTML を自分のページに入れてスタイルを付けられます。AI エージェントに任せることもできます。

このページでは基本を説明します。すべてのオプションと使用例は `fhl --help` で確認できます。

## インストール

```sh
go install github.com/toshi-kuji/fasthighlight/cmd/fhl@latest
```

または、[リリースページ](https://github.com/toshi-kuji/fasthighlight/releases)から自分のシステム（Linux、macOS、Windows。amd64 または arm64）向けのアーカイブをダウンロードし、`fhl` を `PATH` の通った場所に置きます。依存関係のない 1 つのバイナリなので、Go は要りません。

### AI エージェントでインストールする

次の文をエージェントに貼り付けてください。

```text
コマンド fhl をインストールして。次の URL から、この OS と CPU 向けのアーカイブをダウンロードして展開し、fhl を PATH に置いて。
https://github.com/toshi-kuji/fasthighlight/releases/latest
そのあと `fhl --version` と `fhl --help` を実行して、次に頼むことはヘルプを見ながらやって。
```

エージェントが結果をどう読むかは、[AI エージェント](#ai-エージェント)を見てください。

対応しているすべての言語が組み込まれています。`fhl --version` でバージョンを表示します。`fhl` とライブラリのバージョンは共通です。

## 使い方

```sh
fhl README.md                      # README.md と同じ場所に README.html と highlight.css を書き出す
fhl docs/                          # docs/ の各 .md の隣に .html を、フォルダーごとに highlight.css を書き出す
fhl -o dist/ docs/                 # フォルダー構成を保ったまま dist/ に書き出す
fhl --single-html README.md        # 単独で開ける HTML ファイルを 1 つ作る（CSS は <head> に入り、見出しに id が付く）
fhl -o - README.md                 # 本文だけの HTML を標準出力に書き出す
cat note.md | fhl -o note.html -   # 標準入力から読む
fhl main.go                        # ソースコードのファイルは、ハイライトしたコードブロック 1 つになる
```

オプションは、入力の前にも後ろにも間にも置けます（`fhl docs/ --json` も動きます）。`--` より後ろは、すべて入力として扱います。

## 入力

| 入力 | 扱い |
| --- | --- |
| `.md`、`.markdown`、`.mkd` | Markdown として変換する |
| そのほかのファイル | 1 つのコードブロックとして変換する。言語は `--lang` で指定するか、ファイル名から決まる（`*.go` なら Go）。どちらでも決まらなければエラー |
| フォルダー | 中にあるすべての Markdown ファイル（サブフォルダーも含む）。`.` で始まる名前（`.git` など）は飛ばす |
| `-` | 標準入力。Markdown として読む（`--lang` を付けるとコードとして読む）。`-o` が必要 |

## 出力

HTML ファイルの名前は、入力の名前の拡張子を `.html` にしたものです（`README.md` なら `README.html`）。

| `-o` | 書き出し先 |
| --- | --- |
| なし | 各入力と同じ場所 |
| `-o FILE` | そのファイル（入力は 1 つだけ） |
| `-o DIR/` | そのフォルダーの中。入力のフォルダー構成を保つ。`/` で終わる値か、すでにあるフォルダーなら、フォルダーとして扱う |
| `-o -` | 標準出力（入力は 1 つだけ）。本文だけの HTML で、`highlight.css` は書き出さない（`--print-css` で取り出せる）。`--single-html` を付けると、単独で開ける HTML |

- `highlight.css` は、HTML を書き出すフォルダーごとに 1 回書き出し、そのフォルダーの HTML で共有します。`--single-html` や `-o -` では書き出しません。`--static-site` では、出力の最上位に 1 回だけ書き出します（[静的サイト](#静的サイト)）。
- 同じ入力からは、いつもバイト単位で同じ出力になります。
- 出力先のフォルダーは、入力のフォルダーの中にも置けます（`-o docs/dist/ docs/`）。入力のフォルダーを読むときに出力先のフォルダーは飛ばすので、前回の出力をもう一度変換したりコピーしたりすることはありません。

### HTML

`fhl` が既定で書き出すのは、`<body>` の中に入る部分だけです。`<!DOCTYPE>` も `<head>` も CSS へのリンクもありません。`highlight.css` は、自分のページやテンプレートから読み込んでください。

`--single-html` を付けると、そのまま開けるファイルになります。入っているのは `<!DOCTYPE html>`、`<meta charset="utf-8">`、`<title>`（最初の見出し、なければファイル名）、`<style>` に入れた CSS だけです。`--static-site` と同じように見出しに id が付くので（[見出しの id](#すること)）、目次からリンクできます。

コードブロックは次のようになります。

```html
<pre class="highlight" data-lang="go"><code class="language-go"><span class="nx">fmt</span>…
```

`<pre>` の `data-lang` と `<code>` の `language-` クラス（CommonMark が推奨するクラスで、HTML を Markdown に戻すツールが読みます）には、Markdown に書いたとおりの言語名が入ります。` ```golang ` なら `language-golang` です。対応していない言語でも付き、言語名がなければ付きません。要素に `style` 属性は付けません。例外は、GFM の表の列の揃え方だけです。トークンのクラスについては、[テーマと CSS](themes.html) で説明しています。

### Markdown に書いた生の HTML

Markdown に書いた HTML タグの扱いは、`--raw-html` で選べます。

| 値 | 結果 | `<b>bold</b>` の表示 |
| --- | --- | --- |
| `escape`（既定） | 見えるテキストとして書き出す。HTML ブロックは、行を保つためにクラスのない `<pre>` で囲む | `<b>bold</b>` という文字 |
| `omit` | 取り除く（`<!-- raw HTML omitted -->`）。インラインのタグに挟まれたテキストは残る | bold（太字にならない） |
| `unsafe` | そのまま書き出す。`<script>` も実行される。信頼できる Markdown にだけ使う | **bold** |

## 静的サイト

`--static-site` は、Markdown の入ったフォルダー 1 つを簡単な静的サイトにします。ページはそのままブラウザーで開け、フォルダー構成も変わらないので、どの Web サーバーにも GitHub Pages にもそのまま置けます。これは出発点です。スタイルやページのレイアウトは、自分で加えてください。

```sh
fhl --static-site -o dist/ docs/
fhl --static-site --theme light --html-lang ja -o dist/ docs/
```

### すること

- **ページ。** 各 Markdown ファイルは 1 つのページになります。ページの先頭には `<!DOCTYPE html>`、`<html lang="en">`（`--html-lang` で変えられます）、文字コード、ビューポート、`<title>`（最初の見出し、なければファイル名）、`highlight.css` へのリンクが入ります。
- **スタイルシートは 1 つ。** `highlight.css` は出力の最上位に 1 回だけ書き出し、各ページは相対パスでリンクします。そのため、サイトをどのフォルダーに置いても動きます（`https://user.github.io/project/` など）。
- **見出しの id。** 見出しには id が付くので（`--single-html` でも付きます）、セクションにリンクできます。`## Results and exit status` は `results-and-exit-status` になります。同じテキストの見出しが 2 つ目に出てくると、`-1` が付きます。GitHub と同じく、ほかの文字体系の文字や数字も残ります。`## インストール` は `インストール` になります。文字も数字もまったくない見出しは `heading` になります。
- **ページ間のリンク。** サイトの Markdown ファイルへの相対リンクは、そのページへのリンクに書き換えます。`[setup](guide.md#setup)` は `guide.html#setup` になります。スキーム（`https:`）、`/`、`#` で始まるリンクはそのままです。ページにならない Markdown ファイルへのリンクもそのままです。フォルダーの外にあるもの（`../README.md`）、名前がドットで始まるフォルダーにあるもの、存在しないものがこれに当たります。
- **そのほかのファイル。** 画像など、フォルダーにあるほかのファイルは、出力の同じ場所にコピーします。`.` で始まる名前のファイルとフォルダーは飛ばします。

### しないこと

- **コードの配色のほかにスタイルはない。** 見出し、段落、表は、ブラウザーの既定の見た目のままです。
- **ナビゲーションもテンプレートもない。** Markdown にリンクを書かない限り、ページどうしはつながりません。
- **独自の CSS や `<head>` の中身を指定するオプションはない。** 変換したあと、出力の最上位にある `highlight.css` にスタイルを書き足してください。どのページもすでにこのファイルにリンクしています。もう一度変換すると、このファイルは書き直されます（確認のあと、または `--force` を付けたとき）。そのため、変換のたびに書き足してください。このサイトの[ビルドスクリプト](https://github.com/toshi-kuji/fasthighlight/blob/main/website/build.sh)も、この方法で自分のスタイルシートを書き足しています。`<head>` に入れるほかのものは、変換したあとに短いスクリプトなどでページを編集して加えてください。

### 実行する前に

- **サイトに使うものは、すべて 1 つのフォルダーに入れる。** `--static-site` が受け取るフォルダーは 1 つだけです。その外にあるファイルはコピーされず、外を指すリンクや画像はサーバー上では動きません。
- **トップページか目次のページを書く。** ナビゲーションは付かないので、読む人はページに書かれたリンクをたどってほかのページを見つけます。トップページを `index.md` という名前にすれば、`index.html` になります。
- **リンク先は `.md` ファイルでも `.html` ファイルでもよい。** どちらも動きます。`.md` ファイルへのリンクは書き換えられます。
- **生の HTML は、必要なときだけ書いて有効にする。** 既定では、Markdown の HTML タグはテキストとして表示されます。信頼できる自分のページなら、`--raw-html unsafe` を付けてください。
- **サイトに合うコードの配色を選ぶ。** `--theme` を付けなければ、閲覧者のデバイスがダークモードに設定されているとき、コードブロックがダークの配色に切り替わります（`both:default`）。ライトだけのサイトなら、`--theme light` を付けてください。詳しくは[テーマと CSS](themes.html) を見てください。
- **名前が重ならないようにする。** コピーするとページや `highlight.css` を上書きしてしまうファイルはコピーせず、`fhl` はエラーを報告します。たとえば、`guide.md` の隣にある `guide.html` や、フォルダーの最上位に置いた自分の `highlight.css` です。
- **セクションへのリンクは、見出しのテキストで書く。** `[Install](#install)`、日本語の見出しなら `[インストール](#インストール)` です。id からは句読点が取り除かれます（`使い方（基本）` は `使い方基本` になります）。
- **`-o DIR/` を使う。** `-o` がないと、ページは Markdown ファイルの隣に、`highlight.css` はフォルダーの最上位に書き出され、何もコピーされません。もう一度変換したときに上書きするのは、確認したあと（または `--force` を付けたとき）だけです。内容が変わらないファイルには触れません。
- **必要なら、先にチェックする。** `fhl --static-site --check docs/` は何も書き出さず、色が付かないコードブロックを一覧にするだけです。

## 上書き

書き出すファイルがすでにあるときは、次のように動きます。

- ターミナルでは、`fhl` がファイルごとに `[y/N/a]` と尋ねます。`y` で上書き、`N`（既定）で飛ばし、`a` で残りもすべて上書きします。
- ターミナルがないとき（CI、スクリプト、AI エージェント）は答える人がいないので、`fhl` は `--force` を案内するエラーを出して止まります。
- `--force` を付けると、尋ねずに上書きします。
- 内容が変わらないファイルは、尋ねずにそのままにします。
- `fhl` が読めないファイルは、`--force` を付けてもエラーです。`fhl` は既存のファイルを上書きする前に読み、中身を確かめられないものは上書きしません。読めるようにするか、削除してください。

## 書き出し先の衝突

`fhl` は変換を始める前に、すべての入力と、書き出すすべてのファイルを照らし合わせます。

- 複数の入力が同じファイルを書き出すことになる場合（`guide.md` と `guide.markdown` はどちらも `guide.html` を作ります）、それらはどれも書き出さず、それぞれにエラーを出します。ほかの入力は変換します。
- 出力が入力を上書きすることになる場合（`fhl -o README.md README.md`）は、`--force` を付けてもエラーです。
- 同じファイルを指す名前（シンボリックリンクやハードリンク、大文字と小文字だけが違う名前）は、同じファイルとして扱います。

## そのほかの動作

- **フロントマター:** 文書の先頭にある、`---` の行に挟まれたブロックは、最初の行が YAML のキー（`title: …`）なら飛ばします。そうでなければ `---` は Markdown（区切り線）として扱い、すべてを変換します。閉じる `---` がないときも同じです。
- **改行:** `\n`、`\r\n`、`\r` のどれでも読めます。出力はいつも `\n` です。
- **脚注:** 本文の `[^1]` と、行頭に書いた `[^1]: …` が脚注になります。脚注は、最初に参照された順に番号を付けて、ページの最後に一覧として書き出します。どこからも参照されていない定義は、中身ごと書き出しません。定義のない `[^1]` は、文字のまま残ります。

## よく使うオプション

| オプション | 意味 |
| --- | --- |
| `-o PATH` | 書き出し先（上記） |
| `--single-html` | CSS を `<head>` に入れ、見出しに id を付けた、単独で開ける HTML |
| `--static-site` | フォルダー 1 つを静的サイトにする（[静的サイト](#静的サイト)） |
| `--html-lang LANG` | `--static-site` での `<html>` の `lang`（既定は `en`） |
| `--theme MODE:THEME` | コードの配色。`MODE` は `light`、`dark`、`both` のどれかで、`THEME` は `fhl --list-themes` にあるもの（既定は `both:default`。[テーマと CSS](themes.html) を参照） |
| `--raw-html MODE` | `escape`（既定）、`omit`、`unsafe` のどれか |
| `--lang NAME` | ソースコードのファイルと標準入力を、この言語として読む |
| `--force` | 尋ねずに上書きする |
| `--check` | 何も書き出さず、色が付かないコードブロックを報告するだけにする |
| `--strict` | 色が付かないコードブロックがあれば、終了ステータス 2 で終わる |
| `--json` | 結果を JSON で標準出力に書き出す |
| `--list-langs`、`--list-themes` | 言語またはテーマの一覧を表示する（`--json` を付けると JSON） |
| `--theme-selector MODE:SELECTOR` | `--theme both` のとき、その CSS セレクターに当てはまる部分では、デバイスの設定より優先して `MODE`（`light` か `dark`）の配色も使う。セレクターごとに 1 回ずつ指定する。例: `dark:':root[data-theme="dark"]'`（[テーマと CSS](themes.html)） |
| `--no-frame` | CSS で、`pre.highlight` の背景色と文字色を指定しない |
| `--code-blocks` | 色を付けたコードブロックだけを、1 つにつき 1 行の JSON で書き出す（[コードブロックだけを書き出す](#コードブロックだけを書き出す)） |
| `--print-css` | 何も変換せず、`--theme` の CSS だけを標準出力に書き出す（`fhl --print-css > highlight.css`） |

値は、オプションの後ろにスペースか `=` を挟んで書きます（`--theme light` と `--theme=light` は同じです）。すべてのオプションと使用例は `fhl --help` で確認できます。

## 結果と終了ステータス

最後に `fhl` は標準エラー出力に、色が付かなかったコードブロックを 1 つにつき 1 行ずつ `file:line:` の形で書き出し、続けて要約を 1 行書き出します。変換のときは、理由（言語名がない、対応していない言語）ごとに 3 つまで一覧にし、残りは数だけを示します。`--check` ではすべてを一覧にします。プレーンテキストと指定したブロック（`text` など）は、一覧にも数にも含めません。コマンドの出力やログなど、そのままにしておきたいものには ` ```text ` と書いてください。

```text
docs/intro.md:10: code block has no language name
docs/intro.md:31: code block has no language name
docs/usage.md:7: code block has no language name
fhl: 13 more code blocks have no language name (fhl --check lists all)
docs/setup.md:42: code block language "hs" is not supported (see fhl --list-langs)
fhl: 128 files, 412 code blocks (17 uncolored) in 0.21s
```

`-q` を付けると、エラーだけを表示します。エラーは、何が起きたかと次に何をすればよいかを 1 行で伝えます。

```text
fhl: README.html already exists; use --force to overwrite it
```

| 終了ステータス | 意味 |
| --- | --- |
| 0 | 成功（色が付かなかったコードブロックや、`N` で飛ばしたファイルはエラーではない） |
| 1 | エラー（不正なオプション、読めない入力、書き込めない出力、ターミナルがないときの上書き、書き出し先の衝突）。ほかのファイルは変換する |
| 2 | `--strict` を付けたとき、色が付かないコードブロックがあった |

## コードブロックだけを書き出す

自分のビルドですでに Markdown を変換していて（markdown-it、Python のライブラリ、自作のコードなど）、コードの配色だけが欲しいなら、同じ Markdown を `--code-blocks` を付けて `fhl` に渡してください。`fhl` は、フェンスで囲んだコードブロックを Markdown に書かれた順に、1 つにつき 1 行の JSON（JSON Lines）で標準出力に書き出し、それ以外は何も変換しません。

```sh
fhl --code-blocks page.md
```

```json
{"file":"page.md","line":6,"lang":"go","open":"<pre class=\"highlight\" data-lang=\"go\"><code class=\"language-go\">","code":"<span class=\"nx\">x</span> <span class=\"o\">:=</span> …","close":"</code></pre>","colored":true}
{"file":"page.md","line":24,"lang":"cobol","open":"…","code":"…","close":"</code></pre>","colored":false,"reason":"unsupported"}
```

| フィールド | 意味 |
| --- | --- |
| `file` | 入力（標準入力なら `-`） |
| `line` | 開きフェンスの行番号。エディターと同じ数え方（フロントマターも含む）なので、自分の変換ツールが見つけたブロックと突き合わせられる |
| `lang` | フェンスの後ろの言語名（なければ空） |
| `open`、`code`、`close` | HTML。`open + code + close` は変換で書き出すブロックと同じもので、`code` だけなら `<code>` の中に入る部分 |
| `colored` | コードに色が付いたかどうか |
| `reason` | 色が付かなかったときの理由。`no-language`、`unsupported`、`plain`（`text` など）のどれか |

- 入力にできるのは、Markdown ファイル、フォルダー（変換と同じく、中にある Markdown ファイル）、標準入力を表す `-` です。書き出すのはフェンスで囲んだコードブロックだけで、インデントしたコードブロックは書き出しません。
- 要約は標準エラー出力に書き出す（`-q` で省けます）ので、標準出力には JSON だけが出ます。終了ステータスは上と同じで、`--strict` を付けると、色が付かないブロックがあれば 2 で終わります（`plain` のブロックは数えません）。
- ファイルも CSS も書き出しません。CSS は `--print-css` で取り出してください。
- Go から使うなら、代わりにライブラリを使ってください。[`Converter.CodeBlocks`](library.html#コードブロックだけを使う) は、プログラムを起動せずに同じブロックを返します。ただし、読むのは脚注なしの GFM です。`fhl` と同じように脚注を読むには、自分の goldmark（`extension.Footnote` を付けたもの）で解析して、[`NewDocument`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#NewDocument) に渡してください。
- ライブラリでは、`reason` が `not-built-in`（対応しているが、パッケージを import していない言語）になることもあります。`fhl` にはすべての言語が入っているので、`fhl` では起こりません。

## AI エージェント

`fhl` は、AI エージェントが実行することを前提に作っています。エージェントの作業で使うときは、次のようにしてください。

- まず `fhl --help` を実行するよう、エージェントに伝えます。ヘルプには、すべてのオプションと使用例が載っています。
- `--json` を付けさせ、標準エラー出力のメッセージではなく、標準出力に出る結果を読ませます。

  ```sh
  fhl -o dist/ docs/ --json
  ```

  ```json
  {
    "files": [{"input": "docs/intro.md", "output": "dist/intro.html", "blocks": 5, "uncolored": 1}],
    "styles": ["dist/highlight.css"],
    "skipped": [],
    "uncolored": [{"file": "docs/intro.md", "line": 10, "lang": "", "reason": "no-language"}],
    "errors": [],
    "summary": {"files": 1, "blocks": 5, "uncolored": 1, "skipped": 0, "errors": 0, "seconds": 0.01}
  }
  ```

  `reason` は `unsupported` か `no-language` です。
- ターミナルがないとき、`fhl` は答えを待ちません。上書きする代わりに、エラーを出して止まります。上書きするつもりなら、`--force` を付けさせます。
- 出力は、本文だけの HTML と `highlight.css` です。`highlight.css` の配色は CSS 変数で書かれ、各クラスにはそれが何かを説明するコメントが付いています。エージェントは CSS を読んで、そのまわりのページのスタイルを整えられます。
- 終了ステータス（上記の 0、1、2）を使わせます。
