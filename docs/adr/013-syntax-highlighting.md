# ADR-013: Built-in pure-Crystal syntax highlighting & code block wrappers

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs readiness)

## Context

Technical and self-hosting documentation relies heavily on readable
code blocks (`bash`, `yaml`, `dockerfile`, `nginx`, `json`, `toml`,
`crystal`, `js`/`ts`, `html`, `css`, `sql`, `diff`). Emitting plain
escaped `<pre><code>` forces every site to ship a client-side
JavaScript highlighter or run an external Node.js tool (violating
Plombir's zero-JS-runtime, single-binary philosophy).

## Options

1. **Built-in pure-Crystal tokenizer + `.code-block` wrapper (chosen):**
   highlight common documentation languages at build time into minimal
   `<span class="hl-*">` tokens using linear scans with zero external
   dependencies. Wrap language/titled fenced blocks in
   `<div class="code-block" data-lang="...">` so CSS themes and
   opt-in copy-button scripts have a clean hook without emitting dead
   `<button>` elements on zero-JS pages.
2. **External CLI / Shiki integration:** requires Node.js or external
   binaries on every build host and slows 200-page builds by orders of
   magnitude.
3. **Client-side JS highlighter only:** ships runtime JS on every docs
   page and causes flash-of-unstyled code.

## Decision

Option 1. New `src/markdown/highlighter.cr` (`Plombir::Markdown::Highlighter`):

- `.highlight(code, language)` emits HTML-escaped text with 9 semantic
  token classes (`hl-k` keyword, `hl-s` string, `hl-c` comment, `hl-n`
  number/literal, `hl-t` type/tag/section, `hl-p` property/key/attr,
  `hl-v` variable/flag/symbol, `hl-a` diff add, `hl-d` diff delete).
- Built-in aliases: `sh/bash/shell/zsh/console`, `yaml/yml`,
  `json/jsonc`, `toml/ini/env/dotenv`, `dockerfile/docker`,
  `nginx/conf`, `crystal/cr/ruby/rb`, `js/javascript/ts/typescript`,
  `html/xml/svg`, `css`, `sql`, `diff/patch`.
- Unknown or plain languages pass through `Markdown.escape(code)` untouched.
- Stripping `.hl-*` span tags and unescaping HTML always reproduces the
  exact input code byte-for-byte.
- Fenced code blocks with a language or `title="..."` wrap their
  `<pre><code class="language-...">` inside
  `<div class="code-block" data-lang="...">`. Plain blocks stay bare
  `<pre><code>`.

## Consequences

- Zero runtime JavaScript required for syntax highlighting.
- Existing fixture goldens stay byte-identical (none include fenced code).
- Sites style `.hl-k`..`.hl-d` in CSS for both light and dark modes,
  and optionally attach copy buttons to `.code-block` progressively.

## Tests

- `crystal spec spec/markdown/highlighter_spec.cr spec/markdown/renderer_spec.cr --error-on-warnings`
- Full suite green (`crystal tool format --check`, `crystal spec --error-on-warnings`, `shards build`).
