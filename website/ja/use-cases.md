# 使い方の例

速さが効くのはどんな場面か、よくある作業では何を実行すればよいかをまとめました。各オプションや関数の働きは、[コマンド `fhl`](cli.html)と[ライブラリ](library.html)のページで説明しています。

## 速さが効く場面

fasthighlight が速くするのはコードのハイライトで、それ以外の Markdown の変換は goldmark が行います。そのため、差が出るのは次の 2 つの場合です。

- **コードブロックが多い、または長い。** API リファレンス、チュートリアル、ソースコードを載せたページなど、文書の大部分がコードの場合です。ほとんどが文章の文書では、時間の大半は goldmark の処理なので、差は小さくなります。
- **リクエストのたびに変換する（サーバーサイドレンダリング）。** ユーザーが Markdown を書く、読む人によってページの内容が変わる、文書が多すぎて前もってビルドしておけない、といった理由で、ページが開かれたときに作る場合です。1 回の変換にかかる時間が、そのままサーバーの負荷になり、すべての読者の待ち時間になります。[Web サーバー](#a-web-server)を見てください。

ときどき README を変換する程度なら、どのハイライターでも十分に速く動きます。数値はトップページの[速さ](index.html#speed)にあります。

## コマンド `fhl` で

### フォルダーを変換する

公開の前などに、Markdown のフォルダーを 1 回で HTML に変換します。

```sh
fhl -o dist/ docs/
```

`dist/` には `docs/` と同じフォルダー構成ができ、各フォルダーに `highlight.css` が置かれます。CI では `--force` を付けてください。ターミナルがないと、`fhl` は上書きせずに止まります。

詳しくは[出力](cli.html#outputs)、[上書き](cli.html#overwriting)、`fhl --help` を見てください。

### CI でチェックする

言語名のないコードブロックや、`fhl` が色を付けない言語のコードブロックがあるときに、CI のジョブを失敗させます。

```sh
fhl --check --strict docs/
```

`--check` は何も書き出しません。`--strict` を付けると、色が付かないブロックが 1 つでもあれば終了ステータスが 2 になり、そうしたブロックがファイル名と行番号付きで一覧表示されます。プレーンテキストは ` ```text ` と指定してください。このように指定したブロックは数に入りません。

詳しくは[結果と終了ステータス](cli.html#results-and-exit-status)と `fhl --help` を見てください。

### ドキュメントサイト

Markdown のフォルダーを静的サイトに変換し、出力フォルダーをそのまま公開します（GitHub Pages など）。

```sh
fhl --static-site --raw-html unsafe --theme light -o dist/ docs/
```

各ページには最小限の `<head>` が付き、見出しには id が付きます。`.md` ファイルへのリンクは変換後のページを指すようになり、画像はコピーされます。`index.md` とページ間のリンクは自分で書いてください。`fhl` はナビゲーションを追加せず、コードの配色以外のスタイルも付けません。サイトのスタイルを整えるには、変換したあとで `dist/highlight.css` に自分の CSS を書き足します。Markdown に自分で HTML を書かないなら、`--raw-html unsafe` は外してください。

詳しくは[静的サイト](cli.html#a-static-site)（用意するものと注意点）と `fhl --help` を見てください。

### ライトかダークの配色

サイトがライトだけか、ダークだけか、閲覧者のデバイスの設定に従うかに合わせて、コードの配色を選びます。

```sh
fhl --theme light docs/              # ライトの配色だけ
fhl --theme dark:tokyo-night docs/   # Tokyo Night のダークの配色だけ
fhl --theme both:github docs/        # GitHub。閲覧者のデバイスの設定に合わせてライトかダークになる
```

`both` は閲覧者のデバイスの設定に従います。サイトに独自のライトとダークの切り替えがあるなら、`--theme-selector dark:':root[data-theme="dark"]' --theme-selector light:':root[data-theme="light"]'`（または自分のセレクター）を追加してください。デバイスの設定より、その切り替えが優先されるようになります。デバイスの設定を無視する方法は、[テーマと CSS](themes.html)を見てください。

詳しくは[テーマと CSS](themes.html)と `fhl --list-themes` を見てください。

### 静的サイトのビルド

Node、Python、Ruby など、どの言語で書いた静的サイトのビルドからでも、`fhl` を外部コマンドとして使えます。

```sh
fhl -o build/html/ content/
```

ファイルごとに 1 回ずつではなく、フォルダー全体に対して 1 回だけ実行してください。起動のたびに数ミリ秒かかります。出力は本文だけの HTML なので、自分のテンプレートに埋め込み、テンプレートから `highlight.css` を読み込んでください。

詳しくは[出力する HTML](cli.html#the-html)と `fhl --help` を見てください。

### コードの色だけを使う

ビルドで使っている Markdown の変換ツール（markdown-it、Python のライブラリ、自作のコードなど）はそのままにして、`fhl` からは色を付けたコードブロックだけを受け取ります。出力は、ブロック 1 つにつき 1 行の JSON（JSON Lines）で、文書の中の順に並びます。

```sh
fhl --code-blocks page.md
```

各行には、ブロックの行番号と言語、そして 3 つに分けた HTML（`open`、`code`、`close`）が入っています。そのため、自分の変換ツールが書き出したコードブロックに、色を付けたコードを差し込めます。色を付けるには `highlight.css`（`fhl --print-css > highlight.css`）を読み込んでください。

詳しくは[コードブロックだけ](cli.html#code-blocks-only)と `fhl --help` を見てください。

### 1 つの HTML ファイル

Markdown ファイル 1 つを、そのまま開ける HTML ファイル 1 つにします。人に送るときに便利です。

```sh
fhl --single-html README.md
```

CSS は `<head>` に入っていて、ほかに必要なものはありません。見出しには id が付くので、Markdown に書いた目次（`[Setup](#setup)`）もそのまま使えます。

詳しくは[出力する HTML](cli.html#the-html)と `fhl --help` を見てください。

### ソースコードのファイル

ソースファイルを色付きの HTML にします。

```sh
fhl main.go
fhl --lang go main.txt   # ファイル名から言語がわからないとき
```

言語はファイル名から決まります（パターンは `fhl --list-langs` で確認できます）。`--lang` で指定することもできます。

詳しくは[入力](cli.html#inputs)と `fhl --help` を見てください。

### パイプ

ほかのコマンドとパイプでつないで使います。

```sh
cat note.md | fhl -o - -
```

本文だけの HTML を標準出力に書き出します。CSS は書き出しません。

詳しくは[出力](cli.html#outputs)と `fhl --help` を見てください。

### AI エージェント

AI エージェントに文書を変換させ、その結果を読ませます。

```sh
fhl -o dist/ docs/ --json
```

色が付かなかったコードブロックやエラーも含めて、結果を JSON で標準出力に書き出します。

詳しくは [AI エージェント](cli.html#ai-agents)と `fhl --help` を見てください。

## ライブラリで

### 自分の goldmark に組み込む

自分の goldmark の設定に、ハイライトを追加します。

```go
md := goldmark.New(goldmark.WithExtensions(extension.GFM, &markdown.Extension{}))
```

言語の import も必要です（`lang/all`、または言語ごとのパッケージ）。

詳しくは[自分の goldmark に追加する](library.html#add-to-your-own-goldmark)と [pkg.go.dev](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#Extension) を見てください。

### Web サーバー

リクエストのたびに Markdown を変換します。

```go
c := markdown.NewConverter()
err := c.Convert(src, w)
```

大きな文書では、コードブロックが自動的に並列でハイライトされます。`Converter` を複数のゴルーチンから同時に使ってはいけません。ゴルーチンごとに 1 つ用意するか、共有できる `goldmark.Markdown` に `markdown.Extension` を付けて使ってください。

詳しくは[並列ハイライト](library.html#parallel-highlighting)と [pkg.go.dev](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#Converter) を見てください。

### コードのスニペット

Markdown を使わずに、コードのスニペットに色を付けます。

```go
err := fasthighlight.Highlight(w, "go", code)
```

`markdown` パッケージを使わなければ、goldmark はプログラムにコンパイルされません。

詳しくは[コードを 1 つだけハイライトする](library.html#highlight-one-piece-of-code)と [pkg.go.dev](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight#Highlight) を見てください。

### 変換の前に警告する

変換する前に、色が付かないコードブロックを見つけます。

```go
c := markdown.NewConverter()
doc := c.Parse("guide.md", src)
r := markdown.Scan(doc)
// r.NotBuiltIn、r.Unsupported、r.NoLanguage を報告する
err := c.Render(w, doc)
```

言語名 1 つについて調べるなら、`fasthighlight.LookupSupported` で、対応しているかどうかと、import すべきパッケージがわかります。

詳しくは[色が付かないコードブロックを見つける](library.html#find-code-blocks-that-will-not-be-colored)と [pkg.go.dev](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#Scan) を見てください。

### プログラムを小さくする

使う言語だけを import して、プログラムを小さく保ちます。

```go
import _ "github.com/toshi-kuji/fasthighlight/lang/golang"
```

`lang/all` はすべての言語を import します。

詳しくは[言語の選び方](library.html#choose-the-languages)を見てください。
