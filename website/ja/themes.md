# テーマと CSS

`fhl` は、コードの配色を `highlight.css` に書き出します（`--single-html` を付けたときは `<style>` の中に書きます）。ライブラリは CSS を書き出しません。`fhl` が書き出す CSS か、自分で用意した CSS を使ってください。

## テーマを選ぶ

```sh
fhl --theme dark:github docs/       # GitHub のダークの配色だけ
fhl --theme light docs/             # 既定のテーマのライトの配色だけ
fhl --theme both:tokyo-night docs/  # Tokyo Night のライトとダークの配色
fhl --list-themes
fhl --print-css --theme both:github > highlight.css  # CSS だけを書き出す（自分のビルドで使う）
```

どのテーマにも、ライトとダークの配色があります。`--theme MODE:THEME` で、どちらを書き出すかとテーマを選びます。

| `MODE` | 書き出すもの |
| --- | --- |
| `light` | ライトの配色だけ |
| `dark` | ダークの配色だけ |
| `both` | ライトの配色。閲覧者のデバイスがダークを優先する設定（`prefers-color-scheme`）のときは、ダークの配色に切り替わる |

`THEME` を省略すると `default` になります。`--theme` を指定しなければ `both:default` です。`both` は、既定では閲覧者のデバイスの設定に従います。

サイトに独自のライトとダークの切り替えがある場合は、`--theme-selector MODE:SELECTOR` を使います。`MODE`（`light` か `dark`）の配色を、指定した CSS セレクターの下に追加します。最初はデバイスの設定に従い、セレクターが当てはまるときはそちらが優先されます。ライトとダークの両方にセレクターを付けるには、1 つのコマンドの中で、このオプションをセレクターごとに 1 回ずつ繰り返します（両方の CSS が 1 回の実行で書き出されます）。

| 配色を決めるもの | オプション |
| --- | --- |
| デバイスの設定だけ | なし |
| デバイスの設定、次にサイトの切り替え（`<html data-theme="light">` か `"dark"`） | `--theme-selector dark:':root[data-theme="dark"]' --theme-selector light:':root[data-theme="light"]'` |
| サイトの切り替えだけ（`<html data-theme="dark">` か、指定なし） | `--theme-selector dark:':root[data-theme="dark"]' --theme-selector light:':root:not([data-theme="dark"])'` |

ヒント: デバイスの設定を完全に上書きするには、最後の行のように、ライトの配色に `:not(…)` を使ったセレクターを付けて、ダークのセレクターが当てはまらないときには必ず当てはまるようにします。こうすると、CSS に `@media (prefers-color-scheme: dark)` のブロックが残っていても、デバイスの設定が表に出ることはありません。

`--no-frame` を付けると、`pre.highlight` の背景色と文字色を書き出さないので、コードブロックに自分のスタイルを当てられます。

```sh
fhl --print-css --theme both:github \
  --theme-selector dark:':root[data-theme="dark"]' \
  --theme-selector light:':root[data-theme="light"]' --no-frame > highlight.css
```

1 つのセレクターで、複数の要素に当てはめることもできます。CSS のカンマと同じく、`dark:':root[data-theme="dark"], .dark-mode'` と書けば、その両方の下にダークの配色が入ります。

既定のテーマ `default` は fhl 独自の配色で、キーワードを太字にします。どの色も、背景とのコントラスト比が 6 以上あります（WCAG の AA を上回ります）。ほかのテーマは元のテーマの色をそのまま使っているので、コントラストがそれより低い色もあります。

<!-- THEMES -->

## サンプル

同じコードを、テーマごとに表示しています。

<!-- THEME-SAMPLES -->

## CSS の仕組み

```css
:root {
  --highlight-keyword: #a3195b; /* keyword (if, func, etc.) */
  --highlight-string: #17663a; /* string */
  /* … */
}
/* nf: function name (Name.Function) */
pre.highlight .nf { color: var(--highlight-function); }
```

- 色は `:root` に置いた CSS 変数で決まります。どのクラスも、そのうちの 1 つから色を取ります。
- どの変数とクラスにも、それが何かを説明するコメントが付いています。そのため、人も AI エージェントも CSS を読むだけで意味がわかります。
- セレクターは `pre.highlight` で始まるので、ページのほかの場所で `highlight` クラスを使っていても影響しません。
- コードブロックは `<pre class="highlight" data-lang="…"><code class="language-…">` で、各トークンはクラスの付いた `<span>` です。行や空白は要素で囲みません。

## CSS 変数

説明は `fhl` が書き出す `highlight.css` のコメントそのままです。

<!-- CSS-VARS -->

## トークンのクラス

クラス名は Pygments、Chroma、Rouge と同じ短い名前なので、それらのために書いた CSS もほとんどそのまま使えます。意味の列は `fhl` が書き出す `highlight.css` のコメントそのままです。

<!-- TOKEN-CLASSES -->

## 配色を自分で変える

変数を変えてください。クラスのルールに手を加える必要はありません。

```css
:root {
  --highlight-background: #fffdf5;
  --highlight-keyword: #b00040;
}
```

自分のファイルを `highlight.css` のあとに読み込むか、`highlight.css` の変数を直接書き換えます。同じ変数を使うほかのクラスと違う色を、あるクラスだけに付けたいときは、`pre.highlight .nb { color: … }` のように、そのクラスのルールを追加します。

このサイトの上のサンプルも、同じ考え方で作っています。各テーマの変数を `:root` ではなくクラス（`.theme-github` など）の下に置いているので、サンプルごとに別の配色になります。
