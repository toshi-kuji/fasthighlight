#!/usr/bin/env bash
# build.sh builds the documentation site from the Markdown in website/ with fhl --static-site.
#
# Usage: website/build.sh [OUT]   (OUT defaults to _site at the top of the repository)
#
# OUT is deleted and written again. So that a wrong OUT does not delete other files, an OUT that already
# exists must be an empty folder, the default _site, or a folder that build.sh wrote (it holds .build-sh-site).
#
# Steps:
#  1. Build fhl from this repository, so the site always uses the current engine.
#  2. Copy only the Markdown of website/ (and of its translations, website/ja/) and the logo into a
#     temporary work folder, and replace the markers (<!-- LANGS --> and so on) with lists made from
#     fhl's own output, with the table headings in the language of the page.
#  3. Convert the work folder with fhl --static-site.
#  4. Append the site styles (website/style.css, if it exists) and the theme sample CSS to the
#     highlight.css that every page reads.
#  5. Copy the Google Search Console verification file (website/google*.html) as it is, and write
#     sitemap.xml, listing every page under SITE_URL (default: the GitHub Pages address).
#  6. Copy the icon (website/favicon.png) and link it from every page, and add the site name to the
#     title of every page but the top one (as search results and tabs show the title alone).
#     Also copy the share image (website/og.png) and add Open Graph and Twitter card tags, so that a
#     link to a page shows the image, the title and a description on social media.
#     Then put the header common to every page (links, the link to the same page in the other language,
#     and the button that switches between light and dark) at the top of each page.
#     The pages under ja/ get lang="ja", Japanese texts, and links (hreflang) to the English page with
#     the same file name, and the English page links back; see "Translations" below.
#  7. Build the demo page (website/demo): fasthighlight compiled to WebAssembly, only for this page,
#     with the CSS of every theme, one sample per language and the latest release tag filled in,
#     and add it to sitemap.xml.
#     It is a page of its own, built after steps 4 to 6, which leave it alone.
#  8. Check the links between the pages: every relative link must reach a file of the site, and a
#     #fragment must be the id of an element of that page (heading ids come from the heading text, so
#     changing a heading, or translating it, breaks the links to it).
#
# Translations: website/ja/ holds pages in Japanese, with the same file names as the English pages they
# translate, and every one of them must have its English page. Pages that are not translated yet are
# only in English, and the Japanese pages link to them (../cli.html). Headings in Japanese get ids in
# Japanese, so links to a Japanese page use those ids.
#
# Light and dark: the site follows the viewer's device, and the button overrides it. The choice is
# saved in localStorage ("theme") and set as data-theme="light" or "dark" on <html> before the page
# is drawn; without a saved choice there is no data-theme, and the device setting decides.
#
# Language: the link to the other language in the header saves it in localStorage ("lang"), and a page
# that the site has in the saved language opens in it (location.replace before the page is drawn).
# Without a saved choice, every page stays in the language of its link.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/_site}"
marker=".build-sh-site"
if [ -e "$out" ] && ! { [ -d "$out" ] && { [ -z "$(ls -A "$out")" ] || [ -f "$out/$marker" ] ||
	[ "$(cd "$out" && pwd -P)" = "$(cd "$root" && pwd -P)/_site" ]; }; }; then
	echo "build.sh: $out exists and was not written by build.sh; give a new or empty folder, or delete it first" >&2
	exit 1
fi
site_url="${SITE_URL:-https://toshi-kuji.github.io/fasthighlight/}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# 1. fhl
fhl="$work/bin/fhl"
(cd "$root" && go build -o "$fhl" ./cmd/fhl)

# 2. The work folder: the Markdown pages and the logo only (not build.sh or style.css).
src="$work/src"
mkdir -p "$src/assets"
cp "$root"/website/*.md "$src/"
if [ -d "$root/website/ja" ]; then
	mkdir -p "$src/ja"
	shopt -s nullglob
	for f in "$root"/website/ja/*.md; do
		if [ ! -f "$root/website/$(basename "$f")" ]; then
			echo "build.sh: website/ja/$(basename "$f") has no English page website/$(basename "$f")" >&2
			exit 1
		fi
		cp "$f" "$src/ja/"
	done
	shopt -u nullglob
fi
cp "$root/assets/logo-light.webp" "$root/assets/logo-dark.webp" "$src/assets/"

"$fhl" --list-langs --json >"$work/langs.json"
"$fhl" --list-themes --json >"$work/themes.json"
# The light and the dark CSS of each theme (for the samples), and the default CSS (for the lists of
# variables and classes).
for name in $(python3 -c 'import json,sys; print(" ".join(t["name"] for t in json.load(open(sys.argv[1]))))' "$work/themes.json"); do
	"$fhl" --print-css --theme "light:$name" >"$work/css-light-$name.css"
	"$fhl" --print-css --theme "dark:$name" >"$work/css-dark-$name.css"
done
"$fhl" --print-css >"$work/css-default.css"

python3 - "$work" "$src" <<'PY'
import json, os, re, sys

work, src = sys.argv[1], sys.argv[2]

def style(path):
    return open(path, encoding="utf-8").read()

def cell(s):
    return s.replace("|", "\\|")

langs = json.load(open(f"{work}/langs.json"))
themes = json.load(open(f"{work}/themes.json"))

# The headings of the tables, in the language of each page: English at the top, Japanese under ja/.
HEADINGS = {
    "": {"LANGS": ["Language", "Names in code blocks", "File names"],
         "THEMES": ["`THEME`", "Name", "Light", "Dark"],
         "CSS-VARS": ["Variable", "What it colors"],
         "TOKEN-CLASSES": ["Class", "Meaning", "Token type"]},
    "ja/": {"LANGS": ["言語", "コードブロックに書く名前", "ファイル名"],
            "THEMES": ["`THEME`", "名前", "ライト", "ダーク"],
            "CSS-VARS": ["変数", "色を付けるもの"],
            "TOKEN-CLASSES": ["クラス", "意味", "トークンの種類"]},
}
tables = {}  # marker -> the rows of its table, without the headings

# <!-- LANGS -->: the supported languages.
rows = []
for l in langs:
    names = ", ".join(f"`{a}`" for a in l["aliases"])
    files = ", ".join(f"`{f}`" for f in l["filenames"])
    rows.append(f"| {cell(l['name'])} | {cell(names)} | {cell(files)} |")
tables["LANGS"] = rows
markers = {"LANG-COUNT": str(len(langs))}

# <!-- THEMES -->: the themes.
rows = []
for t in themes:
    rows.append(f"| `{t['name']}` | {cell(t['label'])} | {cell(t['light'])} | {cell(t['dark'])} |")
tables["THEMES"] = rows

# <!-- THEME-SAMPLES -->: the same code in each theme, in its light or dark colors as the site is shown.
# Each block is in a <div> whose class (theme-NAME) carries that theme's variables (themes.css,
# appended to highlight.css).
sample = '''```go
// Greet says hello to name.
func Greet(name string) string {
	if name == "" {
		return "hello, world\\n"
	}
	return fmt.Sprintf("hello, %s (%d)", name, 42)
}
```'''
parts = []
for t in themes:
    title = f"`{t['name']}`" if t["label"] == t["name"] else f"{t['label']} (`{t['name']}`)"
    parts.append(f"### {title}")
    parts.append(f'<div class="theme-sample theme-{t["name"]}">\n\n{sample}\n\n</div>')
markers["THEME-SAMPLES"] = "\n\n".join(parts)

# <!-- CSS-VARS --> and <!-- TOKEN-CLASSES -->: from the comments of the default highlight.css.
css = style(f"{work}/css-default.css")
root = css[css.index(":root {"):css.index("\n}\n")]
tables["CSS-VARS"] = [f"| `{name}` | {cell(comment)} |"
                     for name, comment in re.findall(r"(--highlight-[a-z]+): [^;]+; /\* (.*?) \*/", root)]
tables["TOKEN-CLASSES"] = [f"| `{cls}` | {cell(meaning)} | {token} |"
                          for cls, meaning, token in re.findall(r"/\* ([a-z0-9]+): (.*) \(([A-Za-z.]+)\) \*/", css)]

for folder, headings in HEADINGS.items():
    for page in ("index.md", "themes.md"):
        path = f"{src}/{folder}{page}"
        if not os.path.exists(path):
            continue
        text = open(path, encoding="utf-8").read()
        values = dict(markers)
        for name, rows in tables.items():
            head = headings[name]
            values[name] = "\n".join(["| " + " | ".join(head) + " |", "|" + " --- |" * len(head)] + rows)
        for name, value in values.items():
            text = text.replace(f"<!-- {name} -->", value)
        open(path, "w", encoding="utf-8").write(text)

# themes.css: the variables of each theme under .theme-NAME instead of :root: the light ones, and the
# dark ones where the site is dark (the same conditions as the site colors in style.css).
def variables(mode, name, selector):
    c = style(f"{work}/css-{mode}-{name}.css")
    start = c.index(":root {")
    return c[start:c.index("\n}\n", start) + 2].replace(":root {", f"{selector} {{", 1)

out = ["", "/* theme samples (website/build.sh): each theme's variables under .theme-NAME */"]
dark = []
for t in themes:
    out.append(variables("light", t["name"], f".theme-{t['name']}"))
    dark.append(variables("dark", t["name"], f':root:not([data-theme="light"]) .theme-{t["name"]}'))
out.append("@media (prefers-color-scheme: dark) {")
out += dark
out.append("}")
for t in themes:
    out.append(variables("dark", t["name"], f':root[data-theme="dark"] .theme-{t["name"]}'))
open(f"{work}/themes.css", "w", encoding="utf-8").write("\n".join(out) + "\n")

pages = [f"{src}/{folder}{page}" for folder in HEADINGS for page in ("index.md", "themes.md")]
left = [m for p in pages if os.path.exists(p) for m in re.findall(r"<!-- ([A-Z-]+) -->", open(p, encoding="utf-8").read())]
if left:
    sys.exit(f"build.sh: markers left: {left}")
PY

# 3. Convert. --force, because the output is rebuilt every time. The code colors follow the device, and
#    data-theme (set by the button) overrides it.
rm -rf "$out"
mkdir -p "$out"
: >"$out/$marker"
"$fhl" -q --static-site --raw-html unsafe --force -o "$out/" \
	--theme both --theme-selector dark:':root[data-theme="dark"]' --theme-selector light:':root[data-theme="light"]' \
	"$src"

# 4. The site styles and the theme samples go after the code colors in the one highlight.css.
if [ -f "$root/website/style.css" ]; then
	{ echo; cat "$root/website/style.css"; } >>"$out/highlight.css"
fi
cat "$work/themes.css" >>"$out/highlight.css"

# 5. The Search Console verification file, byte for byte (Google compares its contents), and sitemap.xml.
shopt -s nullglob
for f in "$root"/website/google*.html; do
	cp "$f" "$out/"
done
shopt -u nullglob
python3 - "$out" "$site_url" <<'PY'
import os, sys
from xml.sax.saxutils import escape

out, base = sys.argv[1], sys.argv[2].rstrip("/") + "/"
pages = []
for dirpath, _, files in os.walk(out):
    for name in files:
        rel = os.path.relpath(os.path.join(dirpath, name), out).replace(os.sep, "/")
        if not name.endswith(".html") or (dirpath == out and name.startswith("google")):
            continue
        if rel == "index.html":
            rel = ""
        elif rel.endswith("/index.html"):
            rel = rel[: -len("index.html")]
        pages.append(rel)
lines = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
for rel in sorted(pages):
    lines.append(f"  <url><loc>{escape(base + rel)}</loc></url>")
lines.append("</urlset>")
open(os.path.join(out, "sitemap.xml"), "w", encoding="utf-8").write("\n".join(lines) + "\n")
PY

# 6. The icon, the page titles and the header. fhl writes <title> from the first heading and a <link> to
#    highlight.css (with a relative path); the icon link goes after it, with the same path, and the
#    header after the tags of <head>, at the start of the page.
#    fhl writes <html lang="en"> on every page; the pages under ja/ get lang="ja" here.
cp "$root/website/favicon.png" "$root/website/og.png" "$out/"
python3 - "$out" "$site_url" <<'PY'
import html as h, os, re, sys

out, base, site = sys.argv[1], sys.argv[2].rstrip("/") + "/", "fasthighlight"

# The languages of the site: English at the top, each translation in its folder (website/ja/ and so on).
LANGS = {
    "en": {
        "folder": "", "locale": "en_US", "name": "English",
        "description": ("Fast syntax highlighting written in Go, without regular expressions. A goldmark extension, "
                        "and the command fhl that turns Markdown into HTML or a basic static site."),
        "contents": "Contents", "image_alt": "The fasthighlight logo",
        "to_light": "Switch to light mode", "to_dark": "Switch to dark mode",
        "switch_to": "Read this page in English",
    },
    "ja": {
        "folder": "ja/", "locale": "ja_JP", "name": "日本語",
        "description": ("正規表現を使わずに Go で書いた、高速なシンタックスハイライト。goldmark の拡張と、"
                        "Markdown を HTML や簡単な静的サイトに変換するコマンド fhl。"),
        "contents": "目次", "image_alt": "fasthighlight のロゴ",
        "to_light": "ライトモードに切り替える", "to_dark": "ダークモードに切り替える",
        "switch_to": "このページを日本語で読む",
    },
}

def page_lang(rel):
    """page_lang returns the language of the page at rel (relative to out) and its path in English."""
    for code, l in LANGS.items():
        if l["folder"] and rel.startswith(l["folder"]):
            return code, rel[len(l["folder"]):]
    return "en", rel

def page_url(rel):
    return base + (rel[: -len("index.html")] if rel.endswith("index.html") else rel)

# Before the page is drawn: the saved choices, if any. The theme goes on <html> as data-theme; the language
# ("lang") opens the same page in that language when the site has it. localStorage can be unavailable
# (blocked, private windows); then the device setting decides the theme, and the page stays as it is.
THEME_INIT = ('<script>try{var t=localStorage.getItem("theme");'
              'if(t==="light"||t==="dark")document.documentElement.dataset.theme=t}catch(e){}</script>')

def lang_init(others):
    """lang_init returns the script that opens the page in the saved language, others mapping each other
    language of this page to its relative link."""
    cases = ";".join(f'if(l==="{code}")location.replace("{href}")' for code, href in others.items())
    return f'<script>try{{var l=localStorage.getItem("lang");{cases}}}catch(e){{}}</script>'

# The button shows the mode it switches to (a moon in light, a sun in dark). It is hidden until the script
# runs, as it does nothing without it. Its labels are in the language of the page (data-to-light and
# data-to-dark).
MOON = ('<svg class="icon-moon" viewBox="0 0 24 24" width="18" height="18" aria-hidden="true">'
        '<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/></svg>')
SUN = ('<svg class="icon-sun" viewBox="0 0 24 24" width="18" height="18" aria-hidden="true">'
       '<circle cx="12" cy="12" r="4.5"/><path d="M12 1.5v3M12 19.5v3M1.5 12h3M19.5 12h3M4.6 4.6l2.1 2.1'
       'M17.3 17.3l2.1 2.1M4.6 19.4l2.1-2.1M17.3 6.7l2.1-2.1"/></svg>')
GLOBE = ('<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><circle cx="12" cy="12" r="9.5"/>'
         '<path d="M2.5 12h19M12 2.5c2.6 2.8 3.9 6 3.9 9.5s-1.3 6.7-3.9 9.5c-2.6-2.8-3.9-6-3.9-9.5s1.3-6.7 3.9-9.5z"/></svg>')
# The language links are plain links, which work without the script; the script also saves the choice.
TOGGLE = """<script>(function(){
var r=document.documentElement,b=document.querySelector(".theme-toggle"),m=matchMedia("(prefers-color-scheme: dark)");
function now(){return r.dataset.theme||(m.matches?"dark":"light")}
function show(){var d=now()==="dark",l=d?b.dataset.toLight:b.dataset.toDark;b.dataset.current=d?"dark":"light";b.setAttribute("aria-label",l);b.title=l}
b.addEventListener("click",function(){var t=now()==="dark"?"light":"dark";r.dataset.theme=t;try{localStorage.setItem("theme",t)}catch(e){}show()});
m.addEventListener("change",show);show();b.hidden=false;
document.querySelectorAll(".lang-switch").forEach(function(a){a.addEventListener("click",function(){try{localStorage.setItem("lang",a.hreflang)}catch(e){}})})})()</script>"""

def header(prefix, lang, others):
    l = LANGS[lang]
    home = prefix + l["folder"] + "index.html"
    contents = l["folder"] + "contents.html"
    contents = prefix + (contents if os.path.exists(os.path.join(out, contents)) else "contents.html")
    switches = "".join(
        f'<a class="lang-switch" href="{href}" hreflang="{code}" lang="{code}" title="{h.escape(LANGS[code]["switch_to"])}">'
        f'{GLOBE}<span>{h.escape(LANGS[code]["name"])}</span></a>'
        for code, href in others.items())
    return (f'<header class="site-header"><nav><a href="{home}">fasthighlight</a> · '
            f'<a href="{contents}">{h.escape(l["contents"])}</a></nav>'
            f'<div class="site-tools">{switches}'
            f'<button type="button" class="theme-toggle" data-to-light="{h.escape(l["to_light"])}" '
            f'data-to-dark="{h.escape(l["to_dark"])}" hidden>{MOON}{SUN}</button></div></header>\n{TOGGLE}')

for dirpath, _, files in os.walk(out):
    for name in files:
        if not name.endswith(".html") or (dirpath == out and name.startswith("google")):
            continue
        path = os.path.join(dirpath, name)
        html = open(path, encoding="utf-8").read()
        rel = os.path.relpath(path, out).replace(os.sep, "/")
        lang, english = page_lang(rel)
        if html.count('<html lang="en">') != 1:
            sys.exit(f'build.sh: {path} has no <html lang="en">')
        html = html.replace('<html lang="en">', f'<html lang="{lang}">', 1)
        if english != "index.html":
            html = re.sub(r"<title>(.*?)</title>", lambda m: f"<title>{m.group(1)} – {site}</title>", html, count=1)
        # Find the style sheet link after the title is changed, so the position below is still right.
        css = re.search(r'<link rel="stylesheet" href="([^"]*)highlight\.css">\n', html)
        if not css:
            sys.exit(f"build.sh: no highlight.css link in {path}")
        prefix = css.group(1)
        # The same page in every language the site has it in.
        versions = {code: l["folder"] + english for code, l in LANGS.items()
                    if os.path.exists(os.path.join(out, l["folder"] + english))}
        others = {code: prefix + p for code, p in versions.items() if code != lang}
        title = h.unescape(re.search(r"<title>(.*?)</title>", html).group(1))
        l = LANGS[lang]
        meta = {
            "og:type": "website", "og:site_name": site, "og:title": title, "og:description": l["description"],
            "og:url": page_url(rel), "og:image": base + "og.png", "og:image:width": "1200", "og:image:height": "630",
            "og:image:alt": l["image_alt"], "og:locale": l["locale"],
        }
        tags = [f'<link rel="icon" type="image/png" href="{prefix}favicon.png">']
        if len(versions) > 1:
            tags += [f'<link rel="alternate" hreflang="{code}" href="{page_url(p)}">' for code, p in versions.items()]
            tags.append(f'<link rel="alternate" hreflang="x-default" href="{page_url(versions["en"])}">')
        tags += [f'<meta property="{k}" content="{h.escape(v)}">' for k, v in meta.items()]
        tags += [f'<meta property="og:locale:alternate" content="{LANGS[code]["locale"]}">' for code in others]
        tags.append('<meta name="twitter:card" content="summary_large_image">')
        tags.append(THEME_INIT)
        if others:
            tags.append(lang_init(others))
        tags.append(header(prefix, lang, others))
        html = html[:css.end()] + "\n".join(tags) + "\n" + html[css.end():]
        if not re.search(r'<link rel="stylesheet" href="[^"<>]*highlight\.css">\n<link rel="icon"', html):
            sys.exit(f"build.sh: the head of {path} came out broken")
        open(path, "w", encoding="utf-8").write(html)
PY

# 7. The demo: demo/index.html (the themes and samples filled in), demo/fasthighlight.wasm and Go's
#    demo/wasm_exec.js, which loads it.
mkdir -p "$out/demo"
(cd "$root" && GOOS=js GOARCH=wasm go build -trimpath -ldflags "-s -w" -o "$out/demo/fasthighlight.wasm" ./website/demo/wasm)
goroot="$(cd "$root" && go env GOROOT)"
if [ -f "$goroot/lib/wasm/wasm_exec.js" ]; then
	install -m 644 "$goroot/lib/wasm/wasm_exec.js" "$out/demo/"
else
	install -m 644 "$goroot/misc/wasm/wasm_exec.js" "$out/demo/"
fi
# The version shown on the demo, linked to its release page: the latest release tag ("dev" when no tags
# were fetched).
version="$(git -C "$root" tag --list 'v*' --sort=-version:refname 2>/dev/null | head -n 1)"
version="${version:-dev}"
python3 - "$work" "$root/website/demo" "$out" "$site_url" "$version" <<'PY'
import json, sys
from html import escape as hesc
from xml.sax.saxutils import escape

work, src, out, base, version = sys.argv[1:6]
read = lambda path: open(path, encoding="utf-8").read()

# The CSS of every theme and the languages, as step 2 wrote them.
themes = {t["name"]: {"label": t["label"], "light": read(f"{work}/css-light-{t['name']}.css"),
                      "dark": read(f"{work}/css-dark-{t['name']}.css")}
          for t in json.load(open(f"{work}/themes.json"))}
langs = json.load(open(f"{work}/langs.json"))

# One sample per language: each name a supported language, once, with a lang that names it.
samples = json.loads(read(src + "/samples.json"))
by_name = {l["name"]: l for l in langs}
problems, seen = [], set()
for s in samples:
    l = by_name.get(s.get("name"))
    if l is None:
        problems.append(f"{s.get('name')!r} is not a supported language")
    elif s["name"] in seen:
        problems.append(f"{s['name']!r} has more than one sample")
    elif s.get("lang", "").lower() not in [a.lower() for a in l["aliases"]] + [l["name"].lower()]:
        problems.append(f"the lang of {s['name']!r}, {s.get('lang')!r}, is not one of its names or aliases")
    seen.add(s.get("name"))
problems += [f"{n!r} has no sample" for n in sorted(set(by_name) - seen)]
if problems:
    sys.exit("build.sh: website/demo/samples.json: " + "; ".join(problems))

page = read(src + "/index.html")
for marker, value in (("/*THEMES*/", themes), ("/*SAMPLES*/", samples)):
    if page.count(marker) != 1:
        sys.exit(f"build.sh: website/demo/index.html needs one {marker}")
    # Nothing in the data may end the <script> it goes into or start an HTML comment in it.
    js = json.dumps(value, ensure_ascii=False).replace("</", "<\\/").replace("<!--", "<\\!--")
    page = page.replace(marker, js)
page = page.replace("__LANG_COUNT__", str(len(langs)))
if page.count("__VERSION__") != 1:
    sys.exit("build.sh: website/demo/index.html needs one __VERSION__")
# A release version links to its release page; "dev" (no tags fetched) has no page, so it stays plain text.
if version.startswith("v"):
    url = "https://github.com/toshi-kuji/fasthighlight/releases/tag/" + version
    version_html = f'<a href="{hesc(url)}">{hesc(version)}</a>'
else:
    version_html = hesc(version)
page = page.replace("__VERSION__", version_html)
open(out + "/demo/index.html", "w", encoding="utf-8").write(page)

sitemap = out + "/sitemap.xml"
url = "  <url><loc>" + escape(base.rstrip("/") + "/demo/") + "</loc></url>\n"
xml = read(sitemap)  # read before opening it for writing, which empties it
open(sitemap, "w", encoding="utf-8").write(xml.replace("</urlset>", url + "</urlset>", 1))
PY

# 8. The links between the pages. Every relative link (<a href>) must reach a file of the site (a folder
#    stands for its index.html), and its #fragment must be the id of an element of that page.
python3 - "$out" <<'PY'
import os, sys
from html.parser import HTMLParser
from urllib.parse import unquote, urlsplit

out = sys.argv[1]

class Page(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids, self.links = set(), []
    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if a.get("id"):
            self.ids.add(a["id"])
        if tag == "a" and a.get("href") is not None:
            self.links.append(a["href"])

pages = {}
for dirpath, _, files in os.walk(out):
    for name in files:
        if name.endswith(".html") and not (dirpath == out and name.startswith("google")):
            path = os.path.join(dirpath, name)
            p = Page()
            p.feed(open(path, encoding="utf-8").read())
            pages[os.path.normpath(path)] = p

broken = []
for path, p in sorted(pages.items()):
    for href in p.links:
        u = urlsplit(href)
        if u.scheme or u.netloc:
            continue
        where = f"{os.path.relpath(path, out)}: {href}"
        if u.path.startswith("/"):
            broken.append(f"{where} (root-relative link)")
            continue
        target = os.path.normpath(os.path.join(os.path.dirname(path), unquote(u.path))) if u.path else path
        if os.path.isdir(target):
            target = os.path.join(target, "index.html")
        if not os.path.exists(target):
            broken.append(f"{where} (no such file)")
        elif u.fragment and target in pages and unquote(u.fragment) not in pages[target].ids:
            broken.append(f"{where} (no such id)")
if broken:
    sys.exit("build.sh: broken links:\n  " + "\n  ".join(broken))
PY

echo "build.sh: wrote $out"
