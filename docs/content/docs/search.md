---
title: Search
description: Build-time full-text search.json index, /search/ page, and check validation.
section: Production
order: 11
layout: doc
edit_path: docs/search.md
---

# Search

Every build emits a `search.json` index at the output root covering
every HTML route — content pages, pagination siblings, taxonomy
archives — with `url`, `title`, `excerpt`, `date`, `tags`, `headings`
(`h2`–`h4` section titles), and `body` (plain-text full content, capped
at 8,000 characters per page). Fresh scaffolds also ship a `/search/`
page that ranks title/heading matches above body matches and displays
matching snippets. No server, no configuration, no JavaScript on any
other page.

## The index

`search.json` regenerates on every `build` and on every `dev`
rebuild (tiered single-page rebuilds refresh it too). Rows sort by
URL so diffs stay stable. Drafts and future-dated posts are
excluded, exactly like the render.

A hand-written `public/search.json` overrides the generated one
(same seam as `sitemap.xml`): useful for staging, but `check`
fails when it drifts from the sitemap — every sitemap URL must be
indexed, and every indexed URL must be built.

## The search page

`content/search.md` (layout `search`) renders the page;
`layouts/search.html` holds the form and the filter script. The
form submits with `GET`, so `/search/?q=term` pre-fills and runs
the query — shareable links work. Without JavaScript, a note
points back to the home page instead of a dead form.

The script fetches `../search.json` (one request), matches every
query word case-insensitively against `title`, `headings`, `tags`,
`excerpt`, and `body`, ranks title/heading hits first, and shows the
top 20 hits with context snippets. To customize: edit the layout like
any other — the index schema is the contract (`docs/adr/011-search.md`,
`docs/adr/015-fulltext-search.md`).

Sites built before search landed get both pieces by adding the two
files; no pipeline or config change needed.

## Validation

`plombir check` runs a Search section after SEO: a missing or
unparsable `search.json` is an error, as is any URL mismatch
against the sitemap (lists cap at 5, then `+N more`).
