<div class="hero">

<p align="center"><img class="logo-light" src="../assets/logo-light.webp" alt="fasthighlight" width="480"><img class="logo-dark" src="../assets/logo-dark.webp" alt="fasthighlight" width="480"></p>

# fasthighlight

正規表現を使わずに Go で書いた、高速なシンタックスハイライトです。goldmark に組み込めば Markdown のコードブロックに色を付けられます。コマンド `fhl` を使えば、ターミナルやスクリプト、ほかの言語のプログラムから Markdown を HTML に変換でき、簡単な静的サイトも作れます。

```sh
go install github.com/toshi-kuji/fasthighlight/cmd/fhl@latest
```

Linux、macOS、Windows 向けのバイナリ（1 ファイル）を[リリースページ](https://github.com/toshi-kuji/fasthighlight/releases)からダウンロードすることもできます。この場合、Go は要りません。

AI エージェントに任せるなら、次の文を貼り付けてください。

```text
https://github.com/toshi-kuji/fasthighlight/releases/latest から fhl をインストールして、`fhl --help` を実行して。
```

[AI エージェントでインストールする](cli.html#ai-エージェントでインストールする)

[GitHub](https://github.com/toshi-kuji/fasthighlight) · [目次](contents.html) · [✨デモ](../demo/)

</div>

<div class="two-ways">

## 使い方は 2 通り

| | ライブラリ `fasthighlight` | コマンド `fhl` |
| --- | --- | --- |
| 対象 | アプリを作る Go の開発者 | ほかのプログラミング言語を使う開発者、AI エージェント、ターミナルを使うすべての人 |
| 使い方 | プログラムから呼び出す | コマンドを実行する |
| おもな役割 | アプリに HTML への変換を組み込む | Markdown やソースコードのファイルを HTML に変換する |
| 得意なこと | Web サーバー、ブログ、ドキュメントサービス | 静的サイトのビルド、大量のファイルの一括変換、自動化 |

ライブラリは、Go のアプリに組み込む部品です。`fhl` はコマンドとして実行する文書変換ツールで、ターミナルからも、スクリプトやほかの言語のプログラムからも使えます。どちらも同じエンジンで動きます。

### コマンド

```sh
fhl README.md          # README.md と同じ場所に README.html と highlight.css を書き出す
fhl -o dist/ docs/     # docs/ にあるすべての .md を dist/ に変換する
```

[`fhl` について詳しく](cli.html)。すべてのオプションと使用例は `fhl --help` で確認できます。

### ライブラリ

```go
import (
	"github.com/toshi-kuji/fasthighlight/markdown"

	_ "github.com/toshi-kuji/fasthighlight/lang/golang" // 使う言語を登録する（ここでは Go）
	// _ "github.com/toshi-kuji/fasthighlight/lang/all"  // すべての言語をまとめて登録することもできる
)

err := markdown.NewConverter().Convert(src, w)
```

[ライブラリについて詳しく](library.html)。API リファレンスは [pkg.go.dev](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight) にあります。

</div>

<div class="uses">

## できること

- **技術ブログやドキュメントサイトを作る。** Go ならライブラリをアプリに組み込み、ほかの言語なら `fhl` を呼び出します。[詳しく](use-cases.html#静的サイトのビルド)
- **コードの配色を、自分のビルドやテンプレートで使う。** `fhl --print-css > highlight.css` で、テーマの CSS だけを書き出せます。[詳しく](themes.html)
- **自前のビルドで変換する Markdown の、コードブロックだけに色を付ける。** `fhl --code-blocks page.md` は、色を付けたコードブロックを 1 つにつき 1 行の JSON で書き出します。[詳しく](cli.html#コードブロックだけを書き出す)
- **フォルダーを簡単な静的サイトにする。** `fhl --static-site -o dist/ docs/` で、そのままブラウザーで開けるページを作れます。見出しには id が付き、ページ間のリンクはつながり、独自のスタイルを書き足せるスタイルシートが 1 つ付きます。このサイトも、この方法で CI でビルドしています。[詳しく](use-cases.html#ドキュメントサイト)
- **大量の Markdown を一度に変換する。** `fhl -o dist/ docs/` なら、フォルダー全体を 1 回で変換します。[詳しく](use-cases.html#フォルダーを変換する)
- **AI エージェントに文書を公開させる。** AI が Markdown を書き、`fhl` が HTML に変換し、AI がスタイルを整えます。`--json` を付けると、結果をプログラムで読める形で返します。[詳しく](cli.html#ai-エージェント)
- **CI で文書をチェックする。** `fhl --check --strict docs/` は、言語名のないコードブロックや、`fhl` が色を付けられない言語のコードブロックがあると失敗します。[詳しく](use-cases.html#ci-でチェックする)
- **ソースコードを色付きの HTML にする。** `fhl main.go` [詳しく](use-cases.html#ソースコードのファイル)
- **そのまま開ける HTML ファイルを 1 つ作る。** `fhl --single-html README.md` [詳しく](use-cases.html#1-つの-html-ファイル)

</div>

<div class="not-for">

## 向いていないこと

- **本格的なサイトジェネレーターの代わり。** `fhl --static-site` が作るのは、土台になる簡単なサイトです。ページのデザイン、ナビゲーション、テンプレートは、自分で、または AI エージェントに用意してもらってください。
- **ブラウザーで動かすこと。** ブラウザー版はありません。[デモ](../demo/)は、そのページのためだけに WebAssembly にコンパイルした fasthighlight で動いています。
- **対応していない言語に色を付けること。** 対応していない言語のコードブロックは、エスケープだけして色は付けません。
- **Web のリクエストごとに `fhl` を起動すること。** 起動には数ミリ秒かかります。Go のサーバーなら、ライブラリを使ってください。

</div>

<div class="faq">

## よくある質問

**ライブラリですか、コマンドですか？**
両方です。中心は Go のライブラリで、`fhl` はその上に作ったコマンドです（ライブラリの `markdown.Extension` で変換しています）。2 つは同じリポジトリにある 1 つのモジュールで、バージョンも共通です。

**コマンドだけをインストールできますか？**
できます。`go install github.com/toshi-kuji/fasthighlight/cmd/fhl@latest` でビルドされるのは `fhl` だけです。ただし、ビルドのために Go はモジュール全体（ライブラリのソースを含む）をダウンロードします。
[リリースページ](https://github.com/toshi-kuji/fasthighlight/releases)のバイナリはライブラリを組み込んだ 1 つのファイルで、Go は要りません。

**ライブラリを使うと、コマンドのコードも自分のプログラムに入りますか？**
入りません。`go get github.com/toshi-kuji/fasthighlight` はモジュール全体を 1 つの zip でダウンロードしますが、Go がコンパイルするのは import したパッケージだけです。`fhl` は `main` パッケージなので、import できません。

**使っていない言語も、自分のプログラムに入りますか？**
入るのは import した言語だけです。`lang/all` はすべての言語を登録し、`lang/golang` などは 1 言語ずつ登録します。[言語を選ぶ](library.html#言語を選ぶ)

**goldmark と一緒に使えますか？**
使えます。自分で用意した goldmark に、`markdown.Extension` を追加してください（`goldmark.New(goldmark.WithExtensions(extension.GFM, &markdown.Extension{}))`）。

**それなら、なぜ goldmark も要るのですか。2 つは同じことをするのではありませんか？**
役割が違います。goldmark は Markdown を解析して、見出しや表などを HTML にします。fasthighlight が色を付けるのはコードブロックの中身だけで、Markdown のパーサーは持っていません。

**コードのハイライト（`Highlight`）だけを使う場合も、goldmark はコンパイルされますか？**
されません。`fasthighlight` パッケージと各言語のパッケージは goldmark に依存していません。依存しているのは `markdown` パッケージだけです。

**`fhl` は goldmark を使っていますか？**
使っています。`--raw-html` で生の HTML の書き出し方を変えられるように、`fhl` は GFM、脚注、`markdown.Extension` を付けた goldmark を自分で組み立てています。

**`fhl` をインストールすれば、goldmark も使えるようになりますか？**
`fhl` には goldmark が組み込まれているので、Markdown の変換にほかのものは要りません。使っているのは GFM と脚注（`[^1]`）を付けた goldmark だけで、それ以外の goldmark の拡張（定義リストなど）を `fhl` から有効にすることはできません。また、`fhl` をインストールしても、自分の Go のプログラムで goldmark を使えるようにはなりません。使うなら、自分のモジュールで `go get` してください。

**対応していない言語のコードブロックはどうなりますか？**
色を付けずにエスケープします。そうしたブロックの場所は `fhl --check` で一覧にできます。ただし、プレーンテキストと指定したブロック（`text` など）は、もともと色を付けないことを求めているので、一覧に含めません。

</div>

<div class="speed">

## 速さ

対応している言語ごとに手書きのトークナイザーがあり、各位置で正規表現の文法を試す代わりに、コードを 1 文字ずつ読んでいきます。共通の文法で多くの言語に対応するより、速さを選んだということです。[仕組みと、そのために諦めたこと](compatibility.html#速い理由)

下の数値は、私たちが自分で測ったものです。差が出る場面と出ない場面は、[速さが効く場面](use-cases.html#速さが効く場面)を見てください。自分の文書で試すなら、`fhl` を実行してみてください。最後にファイルの数とかかった時間を表示します（例: `fhl: 128 files, 412 code blocks (3 uncolored) in 0.21s`）。

### Markdown の文書全体の変換

| 実装 | `input.md`（30 KB、コードブロック 6 個） | `multilang.md`（40 KB、コードブロック 35 個。対応している 34 言語で 1 個ずつと、プレーンテキスト 1 個） |
| --- | --- | --- |
| fasthighlight | 0.90〜0.96 ms | 1.98〜2.05 ms |
| Chroma（全言語） | 5.59〜5.61 ms | 54.5〜57.6 ms |
| Node: markdown-it + highlight.js | 2.40〜2.52 ms | 23.4〜23.6 ms |
| Node: markdown-it + Shiki | 9.66〜9.77 ms | 83.7〜85.0 ms |

- **測ったもの:** Markdown の文書を、コードブロックをハイライトした HTML に変換する時間です。初期化後（ウォーム）の、1 回の変換あたりの中央値で、各セルは 2 回測った値の範囲です。
- **入力:** 設計の提案書の [`input.md`](https://github.com/toshi-kuji/fasthighlight/blob/main/testdata/input.md) と、開発者向けガイドの [`multilang.md`](https://github.com/toshi-kuji/fasthighlight/blob/main/testdata/multilang.md)。どちらも架空のプロジェクトについての英語の文書です。2026 年 11 月 29 日に以前の文書から入れ替えたので、それより前の数値とは比べられません。これからは、数値を時期をまたいで比べられるように、このまま残します（`multilang.md` にあるのは、その日の時点で対応していた言語です）。
- **環境:** 2026 年 11 月 29 日、v0.7.2、4 コアのクラウドマシン、Go 1.27.4、Node 26.13.1。
- **注意:** 実装によって色分けの細かさが違うので、同じ出力どうしではなく、変換全体を比べています。自分で測る方法は [docs/benchmark.md](https://github.com/toshi-kuji/fasthighlight/blob/main/docs/benchmark.md) にあります。

### コードのハイライトだけ

| | fasthighlight | syntect | giallo |
| --- | --- | --- | --- |
| 3 つとも対応しているスニペット 22 個（ウォーム、合計） | 約 0.85 ms | 約 24 ms | 約 39 ms |
| fasthighlight と giallo が対応しているスニペット 37 個（ウォーム、合計） | 約 1.4 ms | - | 約 63 ms |
| 初期化 | - | 約 0.7 ms | 約 45 ms |
| 3 つとも対応している 21 言語を、それぞれ初めて使うとき（合計） | 約 1.5 ms | 約 96 ms | 約 510 ms |
| fasthighlight と giallo が対応している 34 言語を、それぞれ初めて使うとき（合計） | 約 2.9 ms | - | 約 910 ms |

- **測ったもの:** コードのスニペット 1 つを、クラス付きの HTML にする時間です（ハイライトと HTML の書き出し）。Markdown の解析は含まず、1 スレッドで測りました。syntect と giallo は、Rust で書かれたハイライトのライブラリです。
- **入力:** `multilang.md` と `input.md` のコードブロック 37 個（`text` を除く）。それぞれ約 440〜1,330 バイトで、言語は対応している 34 言語です。言語を初めて使うときの時間は、新しいプロセスでその言語の最初のスニペットをハイライトした時間です。
- **出力:** fasthighlight は `Highlight`、syntect は `ClassedHTMLGenerator`（`ClassStyle::Spaced`）、giallo は `css_class_prefix` を指定した `HtmlRenderer`。3 つともクラスを書き出します。
- **環境:** 2026 年 11 月 29 日、v0.7.2、4 コアのクラウドマシン、Go 1.27.4、Rust 1.100.1（リリースビルド）、syntect 5.3.0、giallo 0.5.2。スニペットごとに 200 回の実行を 9 ラウンド行った中央値です。3 つを同じセッションで 3 回ずつ交互に実行し、測定全体を 2 回行いました。測定のコードはリポジトリにあります（[`scripts/bench-highlight.sh`](https://github.com/toshi-kuji/fasthighlight/blob/main/scripts/bench-highlight.sh)）。
- **注意:** 出力は細部が違います（`<span>` の数は言語によってどちらが多いこともあり、色分けも 3 つで違います）。syntect の標準の文法には、Bash Session、Docker、GraphQL、HTTP、INI、Kotlin、PowerShell、Protocol Buffer、SCSS、Swift、TOML、TypeScript、react がありません。giallo は 220 以上の言語に対応していて、fasthighlight よりずっと多くの言語を扱えます。測ったのは小さなスニペットだけです。測定のコードは私たちが自分で書いたもので、各ライブラリを作者の推奨どおりに使えているかは確かめていません。

</div>

<div class="langs">

## 対応言語

fasthighlight は <!-- LANG-COUNT --> 言語に対応しています。

<!-- LANGS -->

言語の名前、エイリアス、ファイル名のパターンは [Chroma](https://github.com/alecthomas/chroma) と同じです。ハイライトは Chroma 2.27.0 に合わせていて、[いくつかの点は意図して直しています](compatibility.html)。

プレーンテキストと指定したコードブロック（`text`、`plaintext`、`plain`、`no-highlight`。Chroma のプレーンテキストのレキサーの名前です）は、色を付けずにエスケープします。もともと色を付けないことを求めているので、色が付かなかったブロックとしては報告しません。コマンドの出力やログなど、そのままにしておきたいものには ` ```text ` と書いてください。

</div>

<div class="pages">

## ほかのページ

- [コマンド `fhl`](cli.html): インストール、入力と出力、オプション、AI エージェント。リファレンスは `fhl --help`。
- [ライブラリ](library.html): 2 つのパッケージ、変換、ハイライト、言語。リファレンスは [pkg.go.dev](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight)。
- [使い方の例](use-cases.html): よくある作業で実行するコマンドとコード。
- [テーマと CSS](themes.html): 配色のテーマ、CSS 変数、トークンのクラス。
- [Chroma との互換性](compatibility.html): Chroma と同じところ、変えたところ、速い理由。

このサイトは、Markdown から `fhl` で作っています。リリースのたびに [GitHub Actions のワークフロー](https://github.com/toshi-kuji/fasthighlight/blob/main/.github/workflows/pages.yml)が[ビルドスクリプト](https://github.com/toshi-kuji/fasthighlight/blob/main/website/build.sh)を実行して、GitHub Pages に公開します。コードブロックの色付けも fasthighlight です。ソースは [GitHub](https://github.com/toshi-kuji/fasthighlight/tree/main/website) で見られます。

</div>
