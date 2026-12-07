# ADR-017: Docs site scaffold (`plombir new <name> --template docs`)

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs readiness)

## Context

ADRs 012–016 added the core primitives needed for technical and
self-hosting documentation (GFM tables, callouts, heading IDs + TOC,
build-time pure-Crystal syntax highlighting, `==`/`!=` template checks,
grouped `_data/sidebar.yml`, ordered collections, prev/next navigation,
full-text `search.json`, and static redirects). Users migrating a docs
site should be able to scaffold a complete, clean starter in one command
without adding boilerplate to the default `plombir new` minimal site.

## Options

1. **Opt-in `--template docs` flag on `plombir new` (chosen):** keep
   `plombir new <name>` (`default`/`minimal`) completely unchanged, and
   add `plombir new <name> --template docs` (`-t docs`) powered by
   `Plombir::Scaffold::DocsTemplates`.
2. **Add docs layouts to the default scaffold:** rejected — bloats minimal
   blog/personal sites and breaks the zero-bloat rule (`agents.md §4`).

## Decision

Option 1. `plombir new <name> --template docs` generates:

- `plombir.yml` with `collections.docs` (`sort: order`, frontmatter schema)
  and an example `redirects:` rule.
- `_data/sidebar.yml` with grouped navigation sections.
- Sample docs guides (`quick-start`, `installation`, `configuration`,
  `architecture`) demonstrating GFM tables, callouts, nested/task lists,
  syntax-highlighted code blocks, heading anchors, and `redirect_from:`.
- Responsive 3-column `layouts/doc.html` (collapsible `<details>` sidebar
  with build-time `aria-current="page"`, readable prose column with
  prev/next guide footer, sticky right-hand "On this page" TOC), plus
  `layouts/home.html` and `layouts/search.html`.
- Fingerprinted `assets/docs.css` (light/dark token palette + syntax
  highlight colors + responsive breakpoints) and progressive `assets/docs.js`
  (theme toggle, mobile drawer, one-click code copy buttons, `/` and
  `Ctrl/Cmd+K` full-text search modal over `/search.json`).

## Consequences

- Default `plombir new <name>` stays byte-identical.
- Fresh `--template docs` sites pass `plombir build --strict --minify`
  and `plombir check` cleanly on day one.

## Tests

- `crystal spec spec/scaffold/site_spec.cr spec/cli/new_spec.cr spec/e2e/site_spec.cr --error-on-warnings`
- Manual release-binary smoke test on `/tmp/docs-smoke`.
