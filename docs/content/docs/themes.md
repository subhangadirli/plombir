---
title: Themes & templates
description: Installable themes, remote_theme, theme_config deep-merging, overrides, and external templates.
section: Authoring
order: 8
layout: doc
edit_path: docs/themes.md
---

# Themes and external templates

Plombir supports reusable, Jekyll/VitePress-style themes with zero
compiler or Node.js toolchain. A theme is a plain directory (or Git
repository) using the same conventions as a Plombir site — your site
inherits its layouts, components, assets, and default configuration,
and overrides only the files and settings you choose.

## Installing a local theme

Install a theme from GitHub (`owner/repo`, `owner/repo@ref`), any Git
URL, or a local directory into `themes/<name>/`:

```bash
plombir theme add owner/vitepress-theme
# Pin a tag, branch, or commit and pick a local directory name:
plombir theme add owner/vitepress-theme@v1.0.0 vitepress
```

Enable it in `plombir.yml`:

```yaml
theme: vitepress
```

You can also point `theme:` directly at a relative or absolute path
containing `/` (useful in monorepos or while authoring a theme):

```yaml
theme: ../my-shared-theme
```

Manage installed themes with:

```bash
plombir theme list              # active theme + installed themes/
plombir theme update            # git pull themes/* and refresh remote_theme
plombir theme update vitepress  # update one git-backed theme
plombir theme remove vitepress  # delete themes/vitepress/
```

## Remote themes (`remote_theme:`)

Like Jekyll's `remote_theme:`, you can reference a GitHub repo or Git
URL directly in `plombir.yml` without checking it into `themes/`:

```yaml
remote_theme: owner/vitepress-theme@v1.0.0
```

- On the first `plombir build`, `plombir dev`, or `plombir check`,
  Plombir clones the repo into `.plombir/themes/<slug>/` (gitignored).
- Subsequent builds reuse the cache completely offline.
- Run `plombir theme update` (or `plombir clean`) to refresh the
  cached checkout.
- `theme:` and `remote_theme:` are mutually exclusive.

## Configuring a theme (`theme.yml` + `theme_config:`)

A theme can ship default settings in `theme.yml` under `config:`, and
any site can override individual keys under `theme_config:` in
`plombir.yml`. Nested mappings deep-merge recursively so you only set
what you want to change; all merged keys are exposed in templates as
`theme.*`.

Theme defaults (`themes/vitepress/theme.yml`):

```yaml
name: vitepress
version: 1.0.0
description: VitePress-inspired documentation theme
author: Jane Doe
license: MPL-2.0

config:
  branding:
    site_title: My Docs
    logo: /assets/logo.svg
  typography:
    body_font: "'Inter', system-ui, sans-serif"
    code_font: "'JetBrains Mono', ui-monospace, monospace"
  appearance:
    default_mode: auto
  nav:
    - label: Guide
      url: /docs/quick-start/
```

Site overrides (`plombir.yml`):

```yaml
theme: vitepress
theme_config:
  branding:
    site_title: Plombir Docs
  appearance:
    default_mode: dark
```

In layouts and includes:

```html
<html data-mode="{{ theme.appearance.default_mode }}">
  <body>
    <img src="{{ theme.branding.logo | asset_url }}" alt="{{ theme.branding.site_title }}">
    <nav>
      {% for item in theme.nav %}
        <a href="{{ item.url }}">{{ item.label }}</a>
      {% end %}
    </nav>
  </body>
</html>
```

Here `theme.branding.site_title` is `"Plombir Docs"` while
`theme.branding.logo` inherits `"/assets/logo.svg"` from `theme.yml`.

## Overriding theme files (site wins)

Every asset and template layer checks your site first and falls back to
the active theme:

| Directory | Layering rule |
|---|---|
| `layouts/*.html` | Site layout wins; `layout:` parent chains resolve across both layers; taxonomy gating (`tag`/`tags`/`category`/`categories`) checks both |
| `{% include %}` | Site partial overrides theme partial by basename — themes can expose empty hooks such as `layouts/head_custom.html` |
| `components/*.html` | Site component overrides theme component by basename |
| `assets/**` | Merged by relative path (site wins); CSS `url(/assets/...)` rewrites against the combined fingerprinted manifest |
| `public/**` | Theme `public/` copies first, then site `public/` overwrites on collision |

During `plombir dev`, edits under `themes/` (or an external local
`theme:` directory) and edits to `plombir.yml` trigger an automatic
full rebuild and live reload.

## External project templates (`plombir new --template`)

In addition to built-in `default` and `docs` starters, `plombir new`
can scaffold a full project from any local directory, GitHub repo, or
Git URL (stripping `.git/`, `dist/`, and `.plombir/`):

```bash
plombir new my-docs --template owner/plombir-docs-starter
plombir new my-docs --template owner/plombir-docs-starter@v1.0.0
plombir new my-site --template ../my-local-starter
```

## Authoring a theme

Create a repository with any subset of these paths:

```text
my-theme/
├── theme.yml          # optional metadata + default config:
├── layouts/           # default.html, post.html, head_custom.html, ...
├── components/        # reusable isolated components
├── assets/            # CSS, JS, fonts, images (fingerprinted)
└── public/            # verbatim static files (favicons, etc.)
```

Tip: include empty extension partials (e.g. `layouts/head_custom.html`
and `layouts/footer_custom.html`) in your theme's `layouts/default.html`
with `{% include "head_custom" %}` so sites can inject custom fonts,
CSS tokens, or scripts by creating a single file without forking
`default.html`.
