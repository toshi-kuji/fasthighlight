//! highlight-rs measures how long syntect and giallo, two highlighting libraries written in Rust, take to
//! highlight single code snippets into HTML with classes, without Markdown, on one thread. It is the Rust side
//! of the comparison with cmd/bench-highlight (fasthighlight), and reads the same snippets in the same way:
//! every fenced code block of the given Markdown files except text.
//!
//!     highlight-rs syntect|giallo warm FILE...    for each snippet, the median time per run over 9 rounds of 200 runs
//!     highlight-rs syntect|giallo first FILE...   in a new process, the time to initialize, then of highlighting
//!                                                 each snippet once, in order
//!
//! It prints one line of JSON per snippet (and one for the initialization). scripts/bench-highlight.sh runs it
//! with cmd/bench-highlight and sums the results; docs/benchmark.md describes the procedure.

use std::time::Instant;

use giallo::{HighlightOptions, HtmlRenderer, Registry, RenderOptions, ThemeVariant};
use syntect::html::{ClassStyle, ClassedHTMLGenerator};
use syntect::parsing::SyntaxSet;
use syntect::util::LinesWithEndings;

const WARMUP: usize = 20;
const ROUNDS: usize = 9;
const RUNS: usize = 200;

/// The language of each info string used in testdata/: the tokens to look up in syntect's default syntaxes
/// (by name or file extension; the first one found is used), and giallo's grammar name.
const LANGS: &[(&str, &[&str], &str)] = &[
    ("bash", &["bash", "sh"], "shellscript"),
    ("console", &[], "shellsession"),
    ("c", &["c"], "c"),
    ("cpp", &["cpp", "c++"], "cpp"),
    ("csharp", &["cs", "c#"], "csharp"),
    ("css", &["css"], "css"),
    ("diff", &["diff"], "diff"),
    ("dockerfile", &["dockerfile"], "docker"),
    ("go", &["go"], "go"),
    ("graphql", &["graphql"], "graphql"),
    ("html", &["html"], "html"),
    ("http", &["http"], "http"),
    ("ini", &["ini"], "ini"),
    ("java", &["java"], "java"),
    ("javascript", &["javascript", "js"], "javascript"),
    ("js", &["javascript", "js"], "javascript"),
    ("json", &["json"], "json"),
    ("jsx", &["jsx"], "jsx"),
    ("kotlin", &["kotlin", "kt"], "kotlin"),
    ("makefile", &["makefile", "make"], "make"),
    ("markdown", &["markdown", "md"], "markdown"),
    ("php", &["php"], "php"),
    ("powershell", &["powershell", "ps1"], "powershell"),
    ("protobuf", &["protobuf", "proto"], "proto"),
    ("python", &["python", "py"], "python"),
    ("r", &["r"], "r"),
    ("ruby", &["ruby", "rb"], "ruby"),
    ("rust", &["rust", "rs"], "rust"),
    ("scss", &["scss"], "scss"),
    ("sql", &["sql"], "sql"),
    ("swift", &["swift"], "swift"),
    ("toml", &["toml"], "toml"),
    ("ts", &["typescript", "ts"], "typescript"),
    ("typescript", &["typescript", "ts"], "typescript"),
    ("xml", &["xml"], "xml"),
    ("yaml", &["yaml", "yml"], "yaml"),
];

struct Snippet {
    alias: String,
    code: String,
}

/// snippets returns the fenced code blocks of the files, except text, by the same rules as
/// cmd/bench-highlight: a line of three backticks and an info string of word characters, up to a line that is
/// only three backticks.
fn snippets(files: &[String]) -> Vec<Snippet> {
    let mut out = Vec::new();
    for f in files {
        let src = std::fs::read_to_string(f).unwrap_or_else(|e| fail(&format!("{f}: {e}")));
        let mut lines = src.split_inclusive('\n');
        while let Some(line) = lines.next() {
            let Some(info) = line.strip_prefix("```").map(|s| s.trim_end_matches('\n')) else { continue };
            if info.is_empty() || !info.chars().all(|c| c.is_alphanumeric() || c == '_') {
                continue;
            }
            let mut code = String::new();
            for l in lines.by_ref() {
                if l.trim_end_matches('\n') == "```" {
                    break;
                }
                code.push_str(l);
            }
            if info != "text" {
                out.push(Snippet { alias: info.to_string(), code });
            }
        }
    }
    out
}

fn fail(msg: &str) -> ! {
    eprintln!("highlight-rs: {msg}");
    std::process::exit(1)
}

/// A highlighter: the syntax set or registry, loaded once, and a function that highlights one snippet.
trait Highlighter {
    /// name returns the language this library uses for the info string, or None if it has none.
    fn name(&self, alias: &str) -> Option<String>;
    fn highlight(&self, name: &str, code: &str) -> String;
}

struct Syntect {
    set: SyntaxSet,
}

impl Highlighter for Syntect {
    fn name(&self, alias: &str) -> Option<String> {
        let (_, tokens, _) = LANGS.iter().find(|l| l.0 == alias)?;
        tokens.iter().find_map(|t| self.set.find_syntax_by_token(t)).map(|s| s.name.clone())
    }
    fn highlight(&self, name: &str, code: &str) -> String {
        let syntax = self.set.find_syntax_by_name(name).unwrap();
        let mut g = ClassedHTMLGenerator::new_with_class_style(syntax, &self.set, ClassStyle::Spaced);
        for line in LinesWithEndings::from(code) {
            g.parse_html_for_line_which_includes_newline(line).unwrap();
        }
        g.finalize()
    }
}

struct Giallo {
    registry: Registry,
    renderer: HtmlRenderer,
}

impl Highlighter for Giallo {
    fn name(&self, alias: &str) -> Option<String> {
        let (_, _, grammar) = LANGS.iter().find(|l| l.0 == alias)?;
        self.registry.contains_grammar(grammar).then(|| grammar.to_string())
    }
    fn highlight(&self, name: &str, code: &str) -> String {
        let options = HighlightOptions::new(name, ThemeVariant::Single("github-light"));
        let highlighted = self.registry.highlight(code, &options).unwrap();
        self.renderer.render(&highlighted, &RenderOptions::default())
    }
}

fn load(which: &str) -> Box<dyn Highlighter> {
    match which {
        "syntect" => Box::new(Syntect { set: SyntaxSet::load_defaults_newlines() }),
        "giallo" => {
            let mut registry = Registry::builtin().unwrap_or_else(|e| fail(&e.to_string()));
            registry.link_grammars();
            let renderer = HtmlRenderer { css_class_prefix: Some("g-".to_string()), ..Default::default() };
            Box::new(Giallo { registry, renderer })
        }
        _ => usage(),
    }
}

fn usage() -> ! {
    fail("usage: highlight-rs syntect|giallo warm|first FILE...")
}

fn quote(s: &str) -> String {
    format!("\"{}\"", s.replace('\\', "\\\\").replace('"', "\\\""))
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() < 4 || !matches!(args[2].as_str(), "warm" | "first") {
        usage();
    }
    let which = args[1].as_str();
    let ss = snippets(&args[3..]);

    let t = Instant::now();
    let h = load(which);
    let init = t.elapsed().as_nanos();

    if args[2] == "first" {
        println!("{{\"impl\":{},\"init_ns\":{init}}}", quote(which));
        for (i, s) in ss.iter().enumerate() {
            let Some(name) = h.name(&s.alias) else { continue };
            let t = Instant::now();
            std::hint::black_box(h.highlight(&name, &s.code));
            let ns = t.elapsed().as_nanos();
            println!("{{\"impl\":{},\"index\":{i},\"alias\":{},\"syntax\":{},\"ns\":{ns}}}", quote(which), quote(&s.alias), quote(&name));
        }
        return;
    }
    for (i, s) in ss.iter().enumerate() {
        let Some(name) = h.name(&s.alias) else {
            println!("{{\"impl\":{},\"index\":{i},\"alias\":{},\"supported\":false}}", quote(which), quote(&s.alias));
            continue;
        };
        for _ in 0..WARMUP {
            std::hint::black_box(h.highlight(&name, &s.code));
        }
        let mut per: Vec<f64> = (0..ROUNDS)
            .map(|_| {
                let t = Instant::now();
                for _ in 0..RUNS {
                    std::hint::black_box(h.highlight(&name, &s.code));
                }
                t.elapsed().as_nanos() as f64 / RUNS as f64
            })
            .collect();
        per.sort_by(|a, b| a.partial_cmp(b).unwrap());
        println!(
            "{{\"impl\":{},\"index\":{i},\"alias\":{},\"syntax\":{},\"bytes\":{},\"supported\":true,\"ns\":{:.0}}}",
            quote(which),
            quote(&s.alias),
            quote(&name),
            s.code.len(),
            per[ROUNDS / 2]
        );
    }
}
