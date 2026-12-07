# ADR-014: Docs navigation (template `==`/`!=`, nested `_data`, custom frontmatter, collection `sort:`, prev/next)

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs readiness)

## Context

Building a multi-section documentation site in static HTML requires
five capabilities that v1.0 deliberately deferred:

1. Active-page highlighting in sidebars without client JS (`{% if item.url == url %}`).
2. Grouped navigation data (`_data/sidebar.yml` with sections containing `items` lists).
3. Reading custom frontmatter metadata (`order`, `section`, `badge`) in templates and `collections.*` rows.
4. Ordering documentation collections by explicit weight (`order:`) or title instead of strictly newest-first by date.
5. Automatic Previous / Next sequential guide links (`prev.title`/`prev.url`, `next.title`/`next.url`) walking across sections.

## Options

1. **Minimal targeted extensions across templates, `_data`, config, and navigation (chosen):**
   - Add `==` and `!=` to `{% if %}` / `{% elsif %}` (LHS lookup, RHS lookup or quoted literal), keeping templates HTML-shaped and non-Turing-complete.
   - Extend `_data` and `EngineV0::Value` by one nesting level (`GroupRow = Hash(String, String | Array(LeafRow))`) so `_data/sidebar.yml` supports grouped sections cleanly while still rejecting deeper arbitrary trees.
   - Forward non-reserved custom frontmatter fields into page template vars and `collections.*` rows.
   - Add `collections.<name>.sort` (`date-desc` default, `date-asc`, `order`, `title`) to `plombir.yml`.
   - Add `Plombir::Content::Navigation` computing `prev.*`/`next.*` from `_data/sidebar.*` order, falling back to non-root collection order, with per-page `prev:`/`next:` overrides (`url` or `false`).
2. **Full expression grammar + arbitrary nested `YAML::Any` in templates:** rejected — violates the small, bounded template contract (ADR-005) and complicates error diagnostics.

## Decision

Option 1. Every addition stays strictly additive:

- Existing sites without `sort:`, `_data/sidebar.*`, or custom frontmatter
  produce byte-identical HTML.
- Unknown `collections.<name>.sort` values raise `Config::Error` listing
  valid options (`date-asc`, `date-desc`, `order`, `title`).
- Direct interpolation of grouped `_data` lists still raises
  `✖ Cannot interpolate a collection`.

## Consequences

- Multi-section collapsible sidebars, active-link `aria-current="page"`,
  ordered guide lists, and sequential prev/next footers work in pure
  static HTML with zero client JavaScript.

## Tests

- `crystal spec spec/template/ spec/content/data_spec.cr spec/content/navigation_spec.cr spec/config/config_spec.cr spec/build/pipeline_spec.cr --error-on-warnings`
- Full suite green (`crystal tool format --check`, `crystal spec --error-on-warnings`, `shards build`).
