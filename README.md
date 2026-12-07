<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/plombir.svg">
    <img src="assets/plombir.svg" alt="Plombir logo" width="120" height="120">
  </picture>
</p>

<h1 align="center">Plombir</h1>

<p align="center">
  <a href="#readme"><img src="https://img.shields.io/badge/version-1.2.0-black" alt="Version"></a>
  <a href="#readme"><img src="https://img.shields.io/badge/crystal-%3E%3D_1.21-black" alt="Crystal"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MPL--2.0-black" alt="License"></a>
  <a href="https://shardbox.org/shards/plombir"><img src="https://img.shields.io/badge/shardbox-plombir-black" alt="Shardbox"></a>
</p>

<p align="center">
  A modern, extremely fast static site generator written in <strong>Crystal</strong>.
</p>

<p align="center">
  <em>Write. Build. Ship.</em>
</p>

---

Plain Markdown in, pure static HTML out. Plombir pairs convention-first
authoring (frontmatter, typed collections, layouts, and layered themes) with
native Crystal speed in a single binary — zero Node.js required. Also listed
on [Shardbox](https://shardbox.org/shards/plombir).

Licensed under the **Mozilla Public License 2.0 (MPL-2.0)**. See `LICENSE`.

## Quick start

Install (Linux x86_64/ARM64) or [build from source](docs/content/docs/installation.md):

```bash
sh install.sh
```

Zero to deployed site:

```bash
plombir new my-site
# or: plombir new my-docs --template docs
cd my-site
plombir dev       # live preview at http://localhost:3000
plombir build     # static HTML -> dist/
plombir check     # links, assets, feeds: must exit 0
```

Ship `dist/` to any static host ([deployment guide](docs/content/docs/deployment.md)):

```bash
rsync -av --delete dist/ my-server:/var/www/site/
```

A minimal page (`content/hello.md`):

```markdown
---
title: Hello, world
date: 2026-09-13
---

# Hello, world

Your content here.
```

## Status

Pre-1.0 and feature-complete for the milestone: `new`, `dev`, `build`,
`check`, `preview`, `clean`, `doctor`, `serve`, and `version` all work.
`crystal spec`, `crystal tool format --check`, and `shards build --release`
are green in CI on Crystal 1.21 and latest. See `roadmap.md` for the v1.0
checklist.

## Development

Requires Crystal `>= 1.21.0`.

```bash
shards install
shards build          # debug binary -> bin/plombir
crystal spec          # full test suite, must stay green
crystal tool format   # format sources before every commit
```

CI runs `shards install --frozen`, `crystal tool format --check`,
`crystal spec --error-on-warnings`, and `shards build --release`
on Crystal `1.21` and `latest`.

## Documentation

The `docs/` directory is a Plombir documentation site powered by
[Bits Docs](https://github.com/subhangadirli/bits-docs) (`cd docs && plombir dev`):

- `docs/content/docs/getting-started.md`: first site in under five minutes.
- `docs/content/docs/installation.md`: build from source, dev setup.
- `docs/content/docs/project-structure.md`: generated tree and conventions.
- `docs/content/docs/cli.md`: every command, flag, and exit code.
- `docs/content/docs/content.md`: collections, frontmatter, permalinks, schemas, `check`.
- `docs/content/docs/markdown.md`: supported Markdown subset.
- `docs/content/docs/layouts.md`: layouts, inheritance, includes, components.
- `docs/content/docs/themes.md`: reusable themes, `remote_theme`, `theme_config`, external templates.
- `docs/content/docs/config.md`: every `plombir.yml` key and default.
- `docs/content/docs/deployment.md`: ship `dist/` to Vercel, Cloudflare Pages, or any static host.
- `docs/content/docs/troubleshooting.md`: every common error and its fix.
- `docs/content/docs/templates.md`: template language, filters, components, error gallery.
- `docs/content/docs/assets.md`: `assets/` vs `public/`, fingerprinting.
- `docs/content/docs/seo.md`: meta tags, sitemap, feeds.
- `docs/content/docs/search.md`: build-time index, `/search/` page, validation.
- `docs/content/docs/benchmarks.md`: measured timings and budgets.
- `roadmap.md`: what gets built, in what order, and what "done" means.
- `agents.md`: how to work in this repo (commands, style, tests, PR rules).
- `docs/adr/`: architecture decision records.

## License

MPL-2.0, see [LICENSE](LICENSE).

## Contributors

- [Subhan Gadirli](https://github.com/The-Cry-Labs) - creator and maintainer
