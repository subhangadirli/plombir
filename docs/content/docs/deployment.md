---
title: Deployment
description: Deploy Plombir dist/ to Vercel, Cloudflare Pages, Netlify, GitHub Pages, or any static host.
section: Production
order: 12
layout: doc
edit_path: docs/deployment.md
---

# Deployment

`plombir build` emits a self-contained `dist/` directory: static HTML
(pretty URLs as `.../index.html`), fingerprinted assets, `sitemap.xml`,
`robots.txt`, `search.json`, `404.html`, and `rss.xml`. No server code,
no runtime — deploy it to any static host.

## Vercel

Import your repository on Vercel and configure:

- **Root Directory:** `.` (or `docs` for a monorepo)
- **Build Command:** `sh build.sh` (downloads the static Plombir binary and runs `plombir build --strict --minify`)
- **Output Directory:** `dist`

Add a `vercel.json` for clean URLs and immutable asset caching:

```json title="vercel.json"
{
  "buildCommand": "sh build.sh",
  "outputDirectory": "dist",
  "cleanUrls": true,
  "trailingSlash": true,
  "headers": [
    {
      "source": "/assets/(.*)",
      "headers": [
        { "key": "Cache-Control", "value": "public, max-age=31536000, immutable" }
      ]
    }
  ]
}
```

## Cloudflare Pages

Connect your repository in Cloudflare Pages:

- **Root directory:** `.` (or `docs` for a monorepo)
- **Build command:** `sh build.sh`
- **Build output directory:** `dist`

Cloudflare Pages serves `dist/404.html` automatically for missing routes.

## Copy `dist/` to any static server

```bash
plombir build --strict --minify
rsync -av --delete dist/ my-server:/var/www/site/
```

Any static file server works (`caddy`, `nginx`, S3/R2 buckets, GitHub
Pages, Netlify). Pretty URLs need no rewrite rules: `/about/` resolves
from `dist/about/index.html`. Run `plombir preview` locally for a final
production check.

## Checklist before going live

- `plombir check --strict` exits `0` (no broken links, missing assets, or SEO warnings).
- `site.url` is set in `plombir.yml` so canonical tags, sitemap, and feeds use absolute URLs (see [SEO & feeds](/docs/seo/)).
- `plombir build --strict --minify` passes cleanly for the exact output you deploy.
