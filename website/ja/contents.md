# 目次

## ページ

- [fasthighlight](index.html): どんなものか、始め方、速さ、対応言語
- [コマンド `fhl`](cli.html): インストール、入力と出力、静的サイト、上書き、オプション、結果の出力、AI エージェント
- [ライブラリ](library.html): 2 つのパッケージ、Markdown の変換、コードのハイライト、言語の選び方、並列ハイライト
- [使い方の例](use-cases.html): 速さが効く場面と、よくある作業で実行するコマンドとコード
- [テーマと CSS](themes.html): 配色のテーマ、CSS 変数、トークンのクラス
- [Chroma との互換性](compatibility.html): Chroma と同じところ、変えたところ、速い理由
- [デモ](../demo/): ブラウザーで試せます（デモのためだけにビルドした WebAssembly 版）

## リファレンス

- `fhl --help`: `fhl` のすべてのオプションと使用例
- [pkg.go.dev: fasthighlight](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight): コードをハイライトする API
- [pkg.go.dev: fasthighlight/markdown](https://pkg.go.dev/github.com/toshi-kuji/fasthighlight/markdown): goldmark で Markdown を変換する API

## ソース

- [GitHub](https://github.com/toshi-kuji/fasthighlight)
- [ライセンス（MIT）](https://github.com/toshi-kuji/fasthighlight/blob/main/LICENSE)と[サードパーティーのライセンス表記](https://github.com/toshi-kuji/fasthighlight/blob/main/THIRD_PARTY_NOTICES.md)

このサイトは、Markdown から `fhl` で作っています。リリースのたびに [GitHub Actions のワークフロー](https://github.com/toshi-kuji/fasthighlight/blob/main/.github/workflows/pages.yml)が[ビルドスクリプト](https://github.com/toshi-kuji/fasthighlight/blob/main/website/build.sh)を実行して、GitHub Pages に公開します。コードブロックの色付けも fasthighlight です。ソースは [GitHub](https://github.com/toshi-kuji/fasthighlight/tree/main/website) で見られます。
