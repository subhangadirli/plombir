# ADR-021: Rich `_data/` rows, `forloop.*`, `| join` / `| raw`, `site.image`, and data-driven layout checks

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (portfolio & data-driven site readiness)

## Context

Data-driven portfolio and personal sites (such as `jkgadirli.dev`) author
structured sections in `_data/*.yml|json` — project cards with nested logo
metadata and tag arrays (`logo: {src, mode}`, `tags: [Crystal, CLI]`),
skill groups (`label` + `items: [TypeScript, ...]`), timeline entries
(`meta: [Part-time, Remote]`), and standalone layouts (`home`, `resume`)
that render entirely from `_data/` and includes without Markdown body copy.

Four small gaps surfaced when mapping those patterns onto Plombir v1.1:

1. `_data/` `GroupRow` accepted nested lists of maps, but rejected string
   lists (`Array(String)`) and nested flat objects (`logo: {src, mode}`)
   inside a list of objects.
2. `{% for %}` loops lacked `forloop.*` metadata (`first`, `last`,
   `index`, `index0`, `length`) and a `| join` filter for inline dividers,
   and templates lacked an explicit `| raw` filter for trusted author-supplied
   HTML/CSS/SVG fragments (referenced in `agents.md §11`).
3. `plombir.yml` had no `site.image` fallback for a site-wide default
   `og:image` / `summary_large_image` card.
4. `Check::ContentCheck` warned `"Empty body"` even on pages whose layout
   never uses `{{ content }}` (causing false failures under `check --strict`).

## Decision

1. **Rich `_data/` rows (`src/content/data.cr`, `src/template/engine_v0.cr`):**
   widen `GroupRow` to `Hash(String, String | Array(String) | Array(LeafRow))`
   and flatten nested flat sub-maps inside rows via dot keys (`logo.src`,
   `logo.mode`). Deeper nested arrays (`- - nested`) continue to fail fast.
2. **Loop metadata & filters (`src/template/*`):**
   - Bind `forloop.first`, `forloop.last` (`Bool`), `forloop.index`,
     `forloop.index0`, and `forloop.length` (`String`) in every `{% for %}`
     iteration.
   - Add `| join` (optional separator arg, default `", "`; output escaped)
     and `| raw` (no arg; explicit unescaped output per `agents.md §11`).
3. **Site default OG image (`src/config/config.cr`, `src/build/pipeline.cr`):**
   add optional `site.image` in `plombir.yml` (exposed as `site.image` and
   used by `{{ seo_head }}` when a page sets no `image:` frontmatter,
   resolved through the fingerprinted asset manifest).
4. **Data-driven layout check (`src/check/content.cr`):**
   only emit `"Empty body"` warnings when the page's layout references
   `{{ content }}` or `{{ page.content }}`.

## Consequences

- Existing builds, goldens, and error contracts stay backward-compatible.
- Portfolio sites with rich `_data/` cards, timelines, standalone layouts,
  and default OG cards pass `plombir build --strict --minify` and
  `plombir check --strict` with zero workarounds.

## Tests

- `crystal spec spec/content/data_spec.cr spec/template/ spec/config/config_spec.cr spec/check/content_routes_spec.cr spec/e2e/site_spec.cr --error-on-warnings`
- Full suite green (`crystal tool format --check`, `crystal spec --error-on-warnings`, `shards build --release`).
