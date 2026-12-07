# ADR-020: CSS `url(/assets/...)` rewriting & docs scaffold polish

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs polish)

## Context

Previously `Assets::Pipeline` copied `.css` files verbatim without
rewriting `url(/assets/...)` references, so self-hosted fonts or images
referenced from stylesheets had to bypass fingerprinting under `public/`.
At the same time, ADRs 018 and 019 added list-indented code blocks,
ARIA Markdown tabs, heading anchors, footnotes, and `404.html` routing
that the `--template docs` starter should wire up out of the box.

## Decision

1. **Two-phase asset fingerprinting (`src/assets/pipeline.cr` + `src/assets/rewrite.cr`):**
   fingerprint non-CSS files first (fonts, images, JS), then rewrite
   `url(/assets/...)` references inside `.css` files against that
   manifest before computing the CSS file's own content hash and writing
   it to `dist/assets/`. Changing a referenced font or image updates
   both its own hash and the referencing CSS file's hash automatically.
2. **Docs scaffold polish (`src/scaffold/docs_templates.cr`):**
   - Ship `content/404.md` → `dist/404.html` served automatically on 404.
   - Demonstrate numbered walkthroughs with indented code blocks,
     cross-page synced `:::tabs` (Podman/Docker and Caddy/Nginx),
     clickable `.heading-anchor` hover/focus styles, footnotes,
     `<noscript>` tab fallback CSS, WAI-ARIA tab keyboard navigation,
     and `IntersectionObserver` active TOC scroll-spy.

## Consequences

- Existing CSS files without `url(/assets/...)` produce byte-identical
  output and identical hashes.
- `--template docs` sites exercise every production docs feature out of
  the box and pass `plombir build --strict --minify` and
  `plombir check --strict` with zero issues.

## Tests

- `crystal spec spec/assets/ spec/scaffold/site_spec.cr spec/e2e/site_spec.cr --error-on-warnings`
- Full suite green (`crystal tool format --check`, `crystal spec --error-on-warnings`, `shards build --release`).
