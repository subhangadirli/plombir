# ADR-022: Layered Themes, Remote Themes, Theme Config, and External Templates

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (themes & templates)

## Context

Plombir sites currently resolve `layouts/`, `components/`, `assets/`, and
`public/` strictly from the site root, and `plombir new --template` only
accepts the built-in `default`, `minimal`, and `docs` scaffolds compiled into
the binary. Authors cannot ship reusable, upgradeable themes (such as
Jekyll's `theme:` / `remote_theme:` ecosystem, e.g. `jekyll-vitepress-theme`)
where a theme owns the layouts, components, assets, and default configuration
while individual sites override only selected files and tune settings from
`plombir.yml`.

## Options

1. **Fork-only starter repos:** keep the engine single-root and tell users to
   copy starter repos. Rejected — theme updates require manual file diffs and
   cannot be consumed declaratively via `plombir.yml`.
2. **Crystal-shard / compiled plugin themes:** package themes as compiled
   Crystal code. Rejected — breaks Plombir's single-binary, zero-toolchain
   principle (users should never need a Crystal compiler to install a theme).
3. **Directory-layered themes + `theme.yml`/`theme_config:` + explicit CLI &
   cached `remote_theme:` (chosen):**
   - A theme is a plain directory (or Git repository) using Plombir's exact
     conventions: optional `theme.yml` plus any of `layouts/`, `components/`,
     `assets/`, and `public/`.
   - Local themes live under `themes/<name>/` (or an explicit path containing
     `/`) via `theme:` in `plombir.yml`.
   - Remote themes opt in via `remote_theme: owner/repo[@ref]` (or a Git URL)
     in `plombir.yml`, cached under `.plombir/themes/<slug>/` so repeated
     `build`/`dev`/`check` runs make zero network calls until `plombir theme
     update` or `plombir clean` runs.
   - `plombir theme add|list|update|remove` manages local `themes/<name>/`
     installations and updates.
   - `plombir new <name> --template <path|owner/repo|git-url>` scaffolds a
     new project from any local directory or Git repository (stripping `.git/`)
     while keeping built-in `default`, `minimal`, and `docs` offline.

## Decision

Option 3.

### 1. Configuration (`plombir.yml`)

Three optional top-level keys are added to `plombir.yml`:

- `theme`: local theme name (resolved under `themes/<name>/`) or explicit path
  containing `/` (resolved relative to the site root).
- `remote_theme`: GitHub shorthand (`owner/repo`, `owner/repo@ref`) or Git URL
  (`https://...`, `http://...`, `git@...`, `ssh://...`, `file://...`, with
  optional `@ref`). Mutually exclusive with `theme:`.
- `theme_config`: optional YAML mapping deep-merged over the active theme's
  `theme.yml` `config:` defaults and exposed to templates as `theme.*`.

### 2. Theme manifest (`theme.yml`) and `theme.*` variables

A theme may ship an optional `theme.yml` with metadata (`name`, `version`,
`description`, `author`, `license`, `homepage`) and a `config:` mapping of
default settings. At build time, `plombir.yml`'s `theme_config:` deep-merges
over `theme.yml`'s `config:` (mappings merge recursively; scalars, booleans,
numbers, lists, and `nil` replace defaults). The merged tree flattens via
`Content::Data`'s YAML value rules under the `theme.` prefix, supporting
scalars, booleans, string lists, flat object lists, and grouped rows in every
layout, include, and taxonomy template.

### 3. Site-wins layering

When a theme is active, Plombir layers theme directories underneath the site's
own directories:

- **`layouts/`:** every layout lookup (including `layout:` parent chains and
  taxonomy gating `tag`/`tags`/`category`/`categories`) checks site `layouts/`
  first, then theme `layouts/`. `{% include %}` merges both directories with
  site partials overriding theme partials by basename.
- **`components/`:** merges theme `components/` and site `components/` with
  site components winning by basename.
- **`assets/`:** merges theme `assets/` and site `assets/` by relative path
  (site wins), fingerprints non-CSS assets first, then rewrites CSS
  `url(/assets/...)` against the combined manifest before fingerprinting CSS.
- **`public/`:** copies theme `public/` first, then site `public/` on top;
  HTML `/assets/...` rewrite checks both `public/` roots before warning.
- **`dev` / `check` / `doctor`:** `Watcher` classifies `themes/` as
  `Kind::Theme` (plus watches external local theme paths outside root) and
  `Incremental` performs a full rebuild on theme changes; `plombir dev` also
  reloads `plombir.yml` config/theme on config edits. `check` and `doctor`
  resolve layered layouts cleanly (with `doctor` remaining strictly offline).

### 4. CLI & security guardrails

- `plombir theme list|add|update|remove` manages local themes in `themes/` and
  refreshes cached `remote_theme` checkouts.
- `plombir new <name> --template <source>` keeps `default`, `minimal`, and
  `docs` built-in, rejects unknown bare names (exit 2), and scaffolds from
  existing local paths, Git URLs, or `owner/repo[@ref]` shorthands.
- Git invocations reject leading-`-` URLs/refs (argument-injection guard) and
  pass `--` before positional operands. Remote caches clone into a temp
  sibling directory and atomically rename on success.

## Consequences

- Sites without `theme:` / `remote_theme:` / `theme_config:` remain
  byte-identical in output, timing, and diagnostics.
- Theme authors can build full-featured, configurable themes (such as
  VitePress-style documentation or portfolio themes) in pure HTML, CSS, JS,
  and `theme.yml` without touching Crystal.
- `remote_theme:` is explicit opt-in in `plombir.yml` and cached in
  `.plombir/themes/`, preserving fast offline rebuilds after initial fetch.

## Tests

- `spec/config/config_spec.cr`
- `spec/theme/source_spec.cr`, `spec/theme/manifest_spec.cr`,
  `spec/theme/resolver_spec.cr`, `spec/theme/manager_spec.cr`
- `spec/renderer/page_spec.cr`, `spec/assets/pipeline_spec.cr`,
  `spec/assets/rewrite_spec.cr`, `spec/build/theme_spec.cr`
- `spec/watcher/watcher_spec.cr`, `spec/check/content_routes_spec.cr`,
  `spec/doctor/doctor_spec.cr`
- `spec/cli/theme_spec.cr`, `spec/cli/new_spec.cr`,
  `spec/scaffold/site_spec.cr`, `spec/errors/audit_spec.cr`,
  `spec/e2e/site_spec.cr`
