# ADR-019: Custom `404.html` route support (`content/404.md` → `dist/404.html`)

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs polish)

## Context

Static hosts (Cloudflare Pages, GitHub Pages, Netlify, Nginx
`error_page 404 /404.html`) and Plombir's own dev/preview server
(`src/server/server.cr`) serve `dist/404.html` for missing routes.
Previously, `Plombir::Router` turned `content/404.md` into
`dist/404/index.html`, forcing authors to maintain a separate unstyled
`public/404.html` outside layouts.

## Decision

- `Router.route("404.md")` resolves by convention to `url: "/404.html"`
  and `output_path: "404.html"`. Explicit `.html` permalinks
  (e.g. `permalink: /404.html`) likewise preserve their `.html` filename
  instead of appending `/index.html`.
- `/404.html` is excluded from `sitemap.xml`, `search.json`, and
  `collections.root`.
- `Seo::Head` emits `<meta name="robots" content="noindex">` and omits
  `<link rel="canonical">` for `/404.html`.
- `Server::Handler` already serves `dist/404.html` with HTTP `404` status
  in `dev` and `preview`, and `Check::LinksCheck` validates links inside
  `dist/404.html`.

## Consequences

- Authors write `content/404.md` with their site's normal layout, theme,
  and navigation, and every static host picks up `dist/404.html`
  automatically.
- Existing sites without `content/404.md` stay byte-identical.

## Tests

- `crystal spec spec/router/router_spec.cr spec/build/pipeline_spec.cr --error-on-warnings`
- Full suite green (`crystal tool format --check`, `crystal spec --error-on-warnings`, `shards build`).
