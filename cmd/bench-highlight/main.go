// Command bench-highlight measures how long fasthighlight takes to highlight single code snippets into HTML
// (Highlight), without Markdown, on one thread. It is the fasthighlight side of the comparison with the Rust
// libraries in bench/highlight-rs, and reads the same snippets in the same way: every fenced code block of
// the given Markdown files except text.
//
//	bench-highlight warm FILE...    for each snippet, the median time per run over 9 rounds of 200 runs
//	bench-highlight first FILE...   in a new process, the time of highlighting each snippet once, in order
//	                                (the first snippet of each language includes preparing the language)
//
// It prints one line of JSON per snippet. scripts/bench-highlight.sh runs it
// with the Rust programs and sums the results; docs/benchmark.md describes the procedure.
package main

import (
	"bytes"
	"fmt"
	"os"
	"regexp"
	"slices"
	"strconv"
	"time"

	fh "github.com/toshi-kuji/fasthighlight"
	_ "github.com/toshi-kuji/fasthighlight/lang/all"
)

// The same rules as bench/highlight-rs: a fence of three backticks, an info string of word characters, and
// the closing fence alone on its line.
var fence = regexp.MustCompile("(?ms)^```(\\w+)\\n(.*?)^```$")

type snippet struct{ alias, code string }

func snippets(files []string) []snippet {
	var out []snippet
	for _, f := range files {
		src, err := os.ReadFile(f)
		if err != nil {
			fail(err)
		}
		for _, m := range fence.FindAllStringSubmatch(string(src), -1) {
			if m[1] != "text" {
				out = append(out, snippet{m[1], m[2]})
			}
		}
	}
	return out
}

const (
	warmup = 20
	rounds = 9
	runs   = 200
)

func main() {
	if len(os.Args) < 3 || (os.Args[1] != "warm" && os.Args[1] != "first") {
		fail(fmt.Errorf("usage: bench-highlight warm|first FILE..."))
	}
	ss := snippets(os.Args[2:])
	var buf bytes.Buffer
	highlight := func(s snippet) {
		buf.Reset()
		if err := fh.Highlight(&buf, s.alias, s.code); err != nil {
			fail(err)
		}
	}
	if os.Args[1] == "first" {
		// Every snippet once, in order; the summary keeps the first snippet of each language.
		for i, s := range ss {
			l := fh.LookupRegistered(s.alias)
			if l == nil {
				continue
			}
			t := time.Now()
			highlight(s)
			fmt.Printf(`{"impl":"fasthighlight","index":%d,"alias":%s,"lang":%s,"ns":%d}`+"\n",
				i, strconv.Quote(s.alias), strconv.Quote(l.Name), time.Since(t).Nanoseconds())
		}
		return
	}
	for i, s := range ss {
		if fh.LookupRegistered(s.alias) == nil {
			fmt.Printf(`{"impl":"fasthighlight","index":%d,"alias":%s,"supported":false}`+"\n", i, strconv.Quote(s.alias))
			continue
		}
		for range warmup {
			highlight(s)
		}
		per := make([]float64, rounds)
		for r := range per {
			t := time.Now()
			for range runs {
				highlight(s)
			}
			per[r] = float64(time.Since(t).Nanoseconds()) / runs
		}
		slices.Sort(per)
		fmt.Printf(`{"impl":"fasthighlight","index":%d,"alias":%s,"lang":%s,"bytes":%d,"supported":true,"ns":%.0f}`+"\n",
			i, strconv.Quote(s.alias), strconv.Quote(fh.LookupRegistered(s.alias).Name), len(s.code), per[rounds/2])
	}
}

func fail(err error) {
	fmt.Fprintln(os.Stderr, "bench-highlight:", err)
	os.Exit(1)
}
