# ADR-012: Documentation-ready Markdown (tables, callouts, nested lists, heading IDs + TOC)

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs readiness)

## Context

ADR-001 intentionally kept `Plombir::Markdown` to a minimal MVP subset
built by splitting source text on blank lines (`/\n{2,}/`). That works
for short blog posts, but hits real walls on technical documentation:

- Fenced code blocks containing blank lines (e.g., `docker-compose.yml`
  or shell scripts) split into broken blocks.
- Configuration references need GFM tables and nested/task lists.
- Guides rely on callout blocks (`> [!NOTE]`, `> [!WARNING]`, etc.)
  and deep-linkable section headings with a table of contents (`h2`–`h4`).
- Links containing underscores in URLs could be mangled by inline
  emphasis matching.

## Options

1. **Line-based pure-Crystal renderer + `render_with_toc` (chosen):**
   replace the blank-line splitter in `src/markdown/renderer.cr` with a
   clean line-oriented block parser. Keep zero dependencies, keep raw
   HTML escaped, keep `<h1>` plain (preserving existing golden HTML),
   assign unique `id` slugs to `h2`–`h6`, and expose `h2`–`h4` rows as
   `toc` / `page.toc` in layouts.
2. **Adopt an external CommonMark/C binding shard:** adds native build
   friction to single-binary static releases and still requires custom
   passes for callouts, heading deduplication, and TOC extraction.

## Decision

Option 1. Additions inside `Plombir::Markdown`:

- `Heading` (`level`, `text`, `id`) and `Result` (`html`, `headings`,
  `#toc_rows` filtering `h2`–`h4`). `Markdown.render` delegates to
  `Markdown.render_with_toc(source).html` so existing callers stay
  unchanged.
- Fenced code blocks support `` ``` `` and `~~~` delimiters, preserve
  internal blank lines, and parse optional `title="..."` attributes in
  the info string (wrapping titled blocks in `<div class="code-block">`).
- `h2`–`h6` headings receive unique `Utils.slugify` IDs (`-2`, `-3` on
  duplicates); `h1` stays bare `<h1>` so page titles and existing
  goldens stay byte-identical.
- GFM tables support alignment (`:---`, `:---:`, `---:`), inline code
  containing pipes, and escaped `\|`.
- GitHub-style callouts (`> [!NOTE|TIP|IMPORTANT|WARNING|CAUTION]`,
  optional custom title) emit `<aside class="callout callout-<kind>">`
  and recursively render nested blocks inside.
- Indentation-aware nested lists (`<ul>`/`<ol>`) and GFM task lists
  (`- [ ]` / `- [x]`), plus `~~strikethrough~~`, multi-backtick inline
  code spans, and tag-placeholder protection so URLs with underscores
  stay intact.
- `Build::Pipeline#render_one` injects `toc` (`Array(Hash(String, String))`,
  aliased to `page.toc`) with `id`, `text`, and `level` keys.

## Consequences

- Existing HTML goldens stay byte-identical (no `h2`–`h6` in existing
  fixtures; `h1` unchanged; raw HTML still escaped).
- Layouts can render a right-hand table of contents with zero JS via
  `{% if toc %}{% for h in toc %}...{% end %}{% end %}`.
- Syntax highlighting hooks cleanly onto the same fenced-block renderer
  in a follow-up slice.

## Tests

- `crystal spec spec/markdown/renderer_spec.cr spec/build/pipeline_spec.cr --error-on-warnings`
- Full suite green (`crystal tool format --check`, `crystal spec --error-on-warnings`, `shards build`).
