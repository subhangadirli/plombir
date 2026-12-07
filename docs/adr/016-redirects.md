# ADR-016: Static redirects (`redirect_from:` frontmatter + `plombir.yml` `redirects:`)

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs readiness)

## Context

Documentation URLs evolve across releases. When a guide moves from
`/install/` to `/docs/installation/`, old bookmarks and external links
should keep working on any static host (Nginx, S3, GitHub Pages,
Cloudflare Pages, containers) without host-specific config.

## Options

1. **Zero-JS static HTML redirect stubs + build/check validation (chosen):**
   support both per-page `redirect_from:` frontmatter (string or list)
   and top-level `redirects:` mappings in `plombir.yml`. Emit static
   `<meta http-equiv="refresh" content="0; url=...">` + `<link rel="canonical">`
   + `<meta name="robots" content="noindex">` + `<a href="...">` HTML files
   under `dist/<from>/index.html`. Exclude redirects from `sitemap.xml`,
   `search.json`, and `rss.xml`.
2. **Host-specific `_redirects` file only:** works on Netlify/Cloudflare
   Pages, fails on plain Nginx, S3, GitHub Pages, and `plombir preview`.

## Decision

Option 1. New `src/router/redirects.cr` (`Plombir::Router::Redirects`):

- Source paths normalize to `/path/`; internal targets normalize to
  `/target/` while external `http://`/`https://` URLs pass through.
- Collisions with content pages, pagination siblings, taxonomy archives,
  or duplicate redirect sources raise `Router::Conflict`.
- Self-redirects (`from == to`) raise `Router::InvalidRedirect`.
- `Check::LinksCheck` validates every internal redirect target via its
  `<a href>` fallback; `Check::SeoCheck` skips refresh stubs so
  `plombir check --strict` never warns about missing meta descriptions
  on redirect pages.

## Consequences

- Zero-JS redirects work identically in `plombir dev`, `plombir preview`,
  and every static host.
- Existing builds without redirects stay 100% byte-identical.

## Tests

- `crystal spec spec/router/redirects_spec.cr spec/config/config_spec.cr --error-on-warnings`
- Full suite green (`crystal tool format --check`, `crystal spec --error-on-warnings`, `shards build`).
