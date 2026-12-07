# ADR-015: Full-text docs search index (`headings` + `body` in `search.json`)

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs readiness, extending ADR-011)

## Context

ADR-011 introduced `search.json` indexing `url`, `title`, ~200-char
`excerpt`, `date`, and `tags`. That works for blog post discovery,
but technical documentation readers regularly search for CLI flags,
environment variable names, YAML keys, error messages, and section
headings deep inside long pages.

## Options

1. **Extend `search.json` rows with `headings` and stripped `body` (chosen):**
   add `headings : Array(String)` (`h2`–`h4` plain titles) and
   `body : String` (plain text extracted from rendered HTML with inline
   highlight spans stripped contiguously and capped at 8,000 chars per
   page). Both fields default to empty so hand-written `public/search.json`
   overrides stay backward-compatible. Upgrade the `/search/` client script
   to rank title/heading matches above body hits and display context snippets.
2. **Require an external WASM/Pagefind post-build step:** still works
   for huge multi-thousand-page sites, but leaves Plombir's built-in
   search blind to commands and flags out of the box.

## Decision

Option 1. `Search::Index::Row` adds `headings` and `body` (defaulting
to `[]` and `""`), populated via `Markdown.render_with_toc` and
`Search::Index.plain_body`. Inline tags (`<span>`, `<code>`, `<strong>`,
etc.) strip without inserting spaces so highlighted tokens like
`--port` or `services:` remain intact for substring search; block
boundaries collapse to single spaces.

## Consequences

- Zero-config `/search/` finds commands, flags, config keys, and section
  headings anywhere in a page with ranked results and context snippets.
- Fixture `expected/search.json` goldens gain the two additive fields
  (`headings`, `body`) — regenerated from reviewed build output; all HTML
  goldens stay byte-identical.

## Tests

- `crystal spec spec/build/search_spec.cr spec/check/search_spec.cr --error-on-warnings`
- Full suite green after regenerating fixture `expected/search.json` goldens.
