# Plombir Documentation Site

This directory is the official Plombir documentation site, built with
Plombir itself and styled with [Bits Docs](https://github.com/subhangadirli/bits-docs)
(`remote_theme: subhangadirli/bits-docs@v1.0.0`).

> Architecture Decision Records stay in `docs/adr/` (outside `content/`).

## Local preview

```bash
cd docs
../bin/plombir dev   # or: plombir dev
```

## Deploy

Set the **Root Directory** to `docs`:

- **Vercel:** Import the repository with Root Directory `docs` (`vercel.json` configures `sh build.sh`, output `dist`, clean URLs, and immutable `/assets/*` caching automatically).
- **Cloudflare Workers (Static Assets):** Path `/docs/`, build command `sh build.sh`, deploy command `npx wrangler deploy`, preview command `npx wrangler preview` (`wrangler.jsonc` serves `dist/` with custom `404.html` handling automatically).
- **Cloudflare Pages:** Root directory `docs`, build command `sh build.sh`, build output directory `dist`.
- **Netlify:** Base directory `docs`, build command `sh build.sh`, publish directory `dist`.

Update `site.url` in `docs/plombir.yml` to your custom domain once deployed.
