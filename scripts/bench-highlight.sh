#!/usr/bin/env bash
# Compares highlighting code alone (no Markdown) with two highlighting libraries written in Rust, syntect and
# giallo. For the procedure and what is measured, see docs/benchmark.md.
#
#   scripts/bench-highlight.sh [Markdown files]   (default: testdata/multilang.md testdata/input.md)
#
# The snippets are the fenced code blocks of the files, except text. cmd/bench-highlight measures fasthighlight
# and bench/highlight-rs measures syntect and giallo, all three by the same rules: for each snippet, 20 runs to
# warm up, then 9 rounds of 200 runs, and the median time per run of the rounds. The three are run in turn,
# three times each; the summary gives the median of the three totals. "first" runs each program in a new
# process 3 times and reports the median: the initialization, and the first highlight of each language.
#
# It needs Go and Rust (cargo). The binaries go to bench-bin/ (not tracked by Git).
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
if [ $# -eq 0 ]; then
  set -- testdata/multilang.md testdata/input.md
fi
bin="$root/bench-bin"
mkdir -p "$bin"
out="$bin/highlight"
rm -rf "$out"
mkdir -p "$out"

go build -o "$bin/bench-highlight" ./cmd/bench-highlight
(cd bench/highlight-rs && cargo build --release --quiet)
rs="$root/bench/highlight-rs/target/release/highlight-rs"

for i in 1 2 3; do
  "$bin/bench-highlight" warm "$@" >"$out/warm-fasthighlight-$i.jsonl"
  "$rs" syntect warm "$@" >"$out/warm-syntect-$i.jsonl"
  "$rs" giallo warm "$@" >"$out/warm-giallo-$i.jsonl"
done
for i in 1 2 3; do
  "$bin/bench-highlight" first "$@" >"$out/first-fasthighlight-$i.jsonl"
  "$rs" syntect first "$@" >"$out/first-syntect-$i.jsonl"
  "$rs" giallo first "$@" >"$out/first-giallo-$i.jsonl"
done

python3 - "$out" <<'PY'
import json, statistics, sys

out = sys.argv[1]
impls = ["fasthighlight", "syntect", "giallo"]

def read(kind, impl, i):
    return [json.loads(l) for l in open(f"{out}/{kind}-{impl}-{i}.jsonl", encoding="utf-8")]

warm = {impl: [read("warm", impl, i) for i in (1, 2, 3)] for impl in impls}
first = {impl: [read("first", impl, i) for i in (1, 2, 3)] for impl in impls}

# The language of each snippet, by index, as fasthighlight names it, and which snippets each library supports.
lang = {r["index"]: r["lang"] for r in warm["fasthighlight"][0] if r.get("supported")}
supported = {impl: {r["index"] for r in warm[impl][0] if r.get("supported")} for impl in impls}
alias = {r["index"]: r["alias"] for r in warm["fasthighlight"][0]}
sets = {
    "all three": supported["fasthighlight"] & supported["syntect"] & supported["giallo"],
    "fasthighlight and giallo": supported["fasthighlight"] & supported["giallo"],
}
total = len(alias)
print(f"{total} snippets; syntect has no grammar for: "
      + ", ".join(sorted({lang[i] for i in alias if i in lang and i not in supported['syntect']})))

def ms(ns):
    return f"{ns / 1e6:.3f} ms"

for name, idx in sets.items():
    print(f"\nwarm, {len(idx)} snippets {name} support (total per run; median of 3, then the 3 totals)")
    for impl in impls:
        if not idx <= supported[impl]:
            continue
        totals = [sum(r["ns"] for r in run if r.get("supported") and r["index"] in idx) for run in warm[impl]]
        print(f"  {impl:14} {ms(statistics.median(totals))}   ({', '.join(ms(t) for t in totals)})")

print("\ninitialization (median of 3)")
for impl in ("syntect", "giallo"):
    print(f"  {impl:14} {ms(statistics.median(next(r['init_ns'] for r in run if 'init_ns' in r) for run in first[impl]))}")

for name, idx in sets.items():
    langs = {}
    for i in sorted(idx):
        langs.setdefault(lang[i], i)  # the first snippet of each language
    print(f"\nfirst use of each language, {len(langs)} languages {name} support (total; median of 3)")
    for impl in impls:
        if not idx <= supported[impl]:
            continue
        totals = []
        for run in first[impl]:
            by_index = {r["index"]: r["ns"] for r in run if "index" in r}
            totals.append(sum(by_index[i] for i in langs.values()))
        print(f"  {impl:14} {ms(statistics.median(totals))}   ({', '.join(ms(t) for t in totals)})")
PY
