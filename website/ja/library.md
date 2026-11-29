# ライブラリ

このページでは基本的な使い方を説明します。API の全体は pkg.go.dev にあります。

- [fasthighlight](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight): コードのハイライト
- [fasthighlight/markdown](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown): goldmark を使った Markdown の変換
- [fasthighlight/markdown/v2](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown/v2): goldmark v2 を使った Markdown の変換

## インストール

```sh
go get github.com/toshi-kuji/fasthighlight
```

Go 1.25 以降が必要です。モジュールには 2 種類のパッケージがあり、1 回の `go get` で両方を使えるようになります。

| パッケージ | 役割 | 依存するもの |
| --- | --- | --- |
| `github.com/toshi-kuji/fasthighlight` | コードをハイライトする | 標準ライブラリだけ |
| `github.com/toshi-kuji/fasthighlight/markdown` | Markdown を、コードブロックをハイライトした HTML に変換する | [goldmark](https://github.com/yuin/goldmark) v1 |
| `github.com/toshi-kuji/fasthighlight/markdown/v2` | 同じことを goldmark v2 で行う | goldmark v2 |

Markdown を変換するなら `markdown` を import します。コードに色を付けるだけなら `fasthighlight` だけを import してください。そうすれば、goldmark は自分のプログラムにコンパイルされません。

どちらの場合も、色を付ける言語のパッケージも import します（後述）。

## Markdown を変換する

[`markdown.Converter`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#Converter) は、goldmark に GFM と fasthighlight を追加したものです。

```go
import (
	"github.com/toshi-kuji/fasthighlight/markdown"

	_ "github.com/toshi-kuji/fasthighlight/lang/golang" // 使う言語を登録する（ここでは Go）
	// _ "github.com/toshi-kuji/fasthighlight/lang/all"  // すべての言語をまとめて登録することもできる
)

err := markdown.NewConverter().Convert(src, w)
```

1 つの `Converter` の `Parse` や `Convert` を、複数のゴルーチンから同時に呼び出さないでください。解析済みの文書に対する `CodeBlocks` と `Render` は、複数のゴルーチンから同時に呼び出せます。

## 自分の goldmark に追加する

[`markdown.Extension`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#Extension) は goldmark の拡張です。自分の goldmark の設定に追加してください。

```go
md := goldmark.New(goldmark.WithExtensions(extension.GFM, &markdown.Extension{}))
err := md.Convert(src, w)
```

この拡張を追加した `goldmark.Markdown` は、複数のゴルーチンから同時に使えます。

## goldmark v2

goldmark v2（`github.com/yuin/goldmark/v2`）は拡張の API が変わったので、専用のパッケージ [`fasthighlight/markdown/v2`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown/v2) を用意しています。API は `markdown` と同じで、型だけが goldmark v2 のものになります（`*ast.FencedCodeBlock` の代わりに `*ast.CodeBlock`）。同じ Markdown からは同じ HTML を書き出します。import するのは、使っている goldmark に合うほうだけにしてください。そうすれば、もう一方の goldmark はダウンロードもされず、プログラムにもコンパイルされません。

goldmark v2 では、パーサーの拡張とレンダラーの拡張が分かれています。`Extension` はその両方を兼ねるので、同じ値を両方に渡します。

```go
import (
	"github.com/toshi-kuji/fasthighlight/markdown/v2"
	"github.com/yuin/goldmark/v2/extension"
	"github.com/yuin/goldmark/v2/parser"
	"github.com/yuin/goldmark/v2/renderer/html"
)

ext := &markdown.Extension{}
p := parser.New(parser.WithExtensions(extension.NewGFMParser(), ext))
r := html.New(html.WithExtensions(extension.NewGFMHTMLRenderer(), ext))
err := r.Render(w, src, p.Parse(src))
```

`markdown.NewConverter().Convert(src, w)` は、goldmark v1 の場合と同じように使えます。インデントしたコードブロックは、v1 と同じく goldmark 自身のレンダラーに任せます。コマンド `fhl` は、今も goldmark v1 を使っています。

## コードを 1 つハイライトする

[`fasthighlight.Highlight`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight#Highlight) は、1 つのコードを 1 つのコードブロックの HTML にします。

```go
import (
	"github.com/toshi-kuji/fasthighlight"
	_ "github.com/toshi-kuji/fasthighlight/lang/golang"
)

err := fasthighlight.Highlight(w, "go", code)
```

登録されていない言語のコードは、色を付けずにエスケープします。`Highlight` は複数のゴルーチンから同時に呼び出せるので、たくさんのコードを自分で並列にハイライトすることもできます。

### トークンを使う

独自の HTML を組み立てたり、コードの構造を調べたりするなら、[`Language.Tokenise`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight#Language.Tokenise) でトークンを取り出します。各トークンは種類（`Keyword`、`NameFunction`、`LiteralString` など）とテキストを持ち、すべてのトークンをつなげると元のコードになります（改行は `\n` にそろえます）。[`WriteHTML`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight#WriteHTML) は、トークンを `Highlight` と同じ HTML にします。

```go
l := fasthighlight.LookupRegistered("go") // 言語が登録されていなければ nil
for _, t := range l.Tokenise(code) {
	fmt.Println(t.Type, t.Value)
}
```

## 言語を選ぶ

言語は、そのパッケージを import すると登録されます。`database/sql` のドライバーと同じ仕組みです。

```go
import _ "github.com/toshi-kuji/fasthighlight/lang/all" // すべての言語
```

```go
import (
	_ "github.com/toshi-kuji/fasthighlight/lang/golang"
	_ "github.com/toshi-kuji/fasthighlight/lang/python"
)
```

プログラムにコンパイルされるのは import した言語だけです。逆に、import した言語は、どの文書でも使われなくてもコンパイルされます。キーワードの表などは、import したときではなく、その言語を初めて使うときに作ります。

v0.7.2 の時点で、Linux amd64 向けに Go 1.27.4 と `-ldflags "-s -w"` でビルドした小さなプログラムでは、`Highlight` だけを呼び出した場合のサイズが約 1.63 MB でした。Go の言語を import すると約 0.09 MB、すべての言語（`lang/all`）を import すると約 0.86 MB 増えました。さらに `markdown.Converter`（goldmark を含む）を使うと約 1.14 MB、`markdown/v2` の `Converter`（goldmark v2 を含む）を使うと約 1.17 MB 増えました。

## 色が付かないコードブロックを見つける

変換の前にそうしたブロックを一覧にしたいとき（たとえば、import していない言語について警告したいとき）は、文書を解析し、スキャンしてから書き出します。どの文書も、解析は 1 回で済みます。

```go
c := markdown.NewConverter()
doc := c.Parse("guide.md", src)
r := markdown.Scan(doc) // 複数の文書なら markdown.Scan(doc1, doc2, ...)
for _, b := range r.NotBuiltIn {
	fmt.Printf("%s:%d: %s needs %s\n", b.Document, b.Line, b.Lang, b.Package)
}
err := c.Render(w, doc)
```

[`markdown.Scan`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#Scan) は、色が付かないブロックを 3 つのグループに分けます。

| フィールド | 意味 |
| --- | --- |
| `NotBuiltIn` | fasthighlight はその言語に対応しているが、言語のパッケージが import されていない。`Package` は import すべきパッケージ |
| `Unsupported` | fasthighlight がその言語に対応していない |
| `NoLanguage` | ブロックに言語名がない |

プレーンテキストと指定したブロック（`text`、`plaintext`、`plain`、`no-highlight`）にも色は付きませんが、どのグループにも入りません。そうした名前かどうかは [`fasthighlight.IsPlainText`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight#IsPlainText) で判定できます。

言語名を 1 つだけ調べるなら、[`fasthighlight.LookupSupported`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight#LookupSupported) を使います。import したかどうかに関係なく、対応しているすべての言語から探し、結果の `Package` が import すべきパッケージです。[`LookupRegistered`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight#LookupRegistered) は、今すぐ色を付けられる言語だけから探します。

言語名の照合は Chroma と同じです。大文字と小文字は区別せず、言語名やエイリアスに当たらない名前は、ファイルの拡張子（`mts`）やファイル名（`app.ts`）として試します。使うのは ``` の後ろの最初の単語だけで、スペースかタブの手前までです（`ts title="app.ts"` は `ts`）。バックスラッシュによるエスケープと文字参照は、CommonMark と同じように解釈します（`c\+\+` も `c&#43;&#43;` も `c++` になります）。ブロックのこの言語名は `markdown.LanguageName` で取得できます。

## コードブロックだけを使う

Markdown の変換は自分で行い、色を付けたコードだけが必要なら、文書を解析して [`CodeBlocks`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#Converter.CodeBlocks) を呼び出します。フェンスで囲んだコードブロックを、ハイライトして順に返し、それ以外の HTML は書き出しません。`fhl --code-blocks` に当たる機能を、ライブラリから使う方法です。

```go
c := markdown.NewConverter()
doc := c.Parse("page.md", src)
for _, b := range c.CodeBlocks(doc) {
	// b.Line, b.Lang: ブロックの位置と言語名
	// b.Open + b.Code + b.Close: Render が書き出すのと同じ HTML。b.Code だけなら <code> の中に入る部分
	// b.Colored, b.Reason: 色が付いたかどうかと、付かなかった理由（no-language, plain, not-built-in, unsupported）
}
```

ブロックは、`Render` と同じく、`Parallelism` の設定に従って並列にハイライトします。

### 自分の goldmark で解析する場合

自分の goldmark（独自の拡張、AST トランスフォーマー、レンダラー）で解析するなら、`Parse` で文書を解析し直す代わりに、その結果を [`NewDocument`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#NewDocument) で包んでください。`CodeBlocks` と `Scan` は、`Parse` で作った文書と同じように使え、どの文書も解析は 1 回で済みます。

```go
root := md.Parser().Parse(text.NewReader(src)) // md: 自分の goldmark
c := markdown.NewConverter()
for _, b := range c.CodeBlocks(markdown.NewDocument("page.md", src, root)) {
	// 上の例と同じブロック
}
```

各ブロックの `Node` は、自分の AST の中のそのブロックのノードです。そのため、自分のレンダラーは、ブロックを位置ではなくノードで探せます（たとえば `map[*ast.FencedCodeBlock]markdown.HighlightedBlock` に入れておきます）。`CodeBlocks` は、複数のページについて並列に呼び出せます。

コードブロックとして扱うのは、ルートの下にあるフェンスで囲んだコードブロックのノード（`*ast.FencedCodeBlock`）で、順番もそのままです。自分の AST トランスフォーマーが別の種類のノードに変えたブロックは含みません。

## 並列ハイライト

既定（[`markdown.ParallelAuto`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown#Parallelism)）では、1 つの文書のコードブロックを並列にハイライトするのは、それで速くなるときだけです。

- 色を付けるコードが合計で 32 KB を超えている。
- ブロックの数が、言語ごとに必要な数以上ある。必要な数は、`ParallelHint` が `HintHeavy` の言語（CSS を含むプログラミング言語）では 3 個、それ以外（JSON、YAML、HTML、Markdown など）では 4 個。

この条件を満たさないときは、ゴルーチンを起動するコストのほうが、並列にして縮まる時間より大きくなります。この判断を変えるには、`Converter` か `Extension` の `Parallelism` に `ParallelNever` か `ParallelAlways` を設定します。

独自の言語を登録するなら、[`ParallelHint`](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight#ParallelHint) も同じ基準で設定してください。ハイライトに手間がかかる言語（プログラミング言語）なら `HintHeavy`、それ以外なら `HintLight` です。迷ったら指定しないでおきます（`HintDefault` となり、`HintLight` と同じに扱います）。

## 出力される HTML

````markdown
```go
fmt.Println("hi")
```
````

は、次の HTML になります。

```html
<pre class="highlight" data-lang="go"><code class="language-go"><span class="nx">fmt</span><span class="p">.</span><span class="nf">Println</span><span class="p">(</span><span class="s">&#34;hi&#34;</span><span class="p">)</span>
</code></pre>
```

- `data-lang` と、`<code>` の `language-` クラスには、Markdown に書かれたとおりの言語名が入ります（このクラスは CommonMark が推奨しているものです）。言語名がなければ、どちらも付きません。
- 同じ入力からは、いつもバイト単位で同じ出力になります。
- ライブラリは CSS を書き出しません。`fhl` が書き出す `highlight.css` か、自分で用意した CSS を使ってください。クラスの一覧は[テーマと CSS](themes.html) にあります。
- トークンのクラスは、Chroma の HTML フォーマッターに `WithClasses(true)` を指定した場合と同じですが、HTML はより小さくなります。行を `<span class="line"><span class="cl">` で囲まず、空白を `<span class="w">` で囲みません。詳しくは [Chroma との互換性](compatibility.html)を見てください。
