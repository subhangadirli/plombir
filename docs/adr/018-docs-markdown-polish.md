# ADR-018: Docs Markdown polish (list code blocks, tabs, heading anchors, autolinks, refs, footnotes)

- Status: accepted
- Date: 2026-12-07
- Phase: Phase 7 (docs polish)

## Context

Real-world self-hosting documentation (such as multi-step container
walkthroughs and ActivityPub API references) hits five authoring patterns
that ADR-012 did not yet cover:

1. Indented fenced code blocks and callouts inside numbered list steps
   (`1. Create compose.yml:` + indented ```` ```yaml ```` + `2. Start:`)
   previously terminated the `<ol>` and restarted numbering at `1.`.
2. Alternative-channel snippets (e.g., Podman vs Docker) benefit from
   native Markdown tabs without allowing arbitrary raw HTML in `.md`.
3. `h2`–`h6` headings had `id` slugs but no clickable anchor link inside
   the heading for one-click deep-link copying.
4. Existing Markdown docs frequently use bare `<https://...>` autolinks,
   reference-style links (`[label][ref]`), and footnotes (`[^1]`).
5. Self-hosting & API docs need syntax highlighting for `http`, `caddy`,
   and `systemd`/`service` snippets alongside `nginx`/`yaml`/`bash`.

## Decision

Extend `Plombir::Markdown` and `Plombir::Markdown::Highlighter` with zero
new dependencies:

- **Indented blocks in list items:** `render_list` tracks fenced blocks
  and dedents indented child content (`indent > base_indent`), rendering
  nested blocks (code blocks, callouts, paragraphs, tables, tabs, sub-lists)
  recursively inside the same `<li>` without splitting `<ol>` numbering.
- **Markdown tabs:** `:::tabs [group="name"]` / `:::tab Label` / `:::`
  emits WAI-ARIA `tablist`/`tab`/`tabpanel` markup with `data-tab-label`
  and `hidden` on inactive panels (progressive JS switches/syncs tabs;
  `<noscript>` CSS reveals all panels cleanly).
- **Heading anchors:** `h2`–`h6` emit an empty
  `<a class="heading-anchor" href="#id" aria-label="Link to ..."></a>`
  styled via CSS `::before { content: "#"; }`, keeping `search.json`
  plain-text bodies and text selection clean.
- **Autolinks, reference links/images, footnotes:** pre-scan top-level
  link and footnote definitions (skipping fenced blocks), resolve
  `<https://...>`, `<user@host>`, `[text][ref]`, and `[^id]`, and append
  `<section class="footnotes">` when footnotes are referenced.
- **Highlighter additions:** add `http`, `caddy`/`caddyfile`, `systemd`/
  `service`, and `curl` aliases.

## Consequences

- Existing HTML/XML goldens stay 100% byte-identical (none use `h2`–`h6`,
  tabs, or footnotes).
- Multi-step setup guides and Podman/Docker tabs author cleanly in pure
  Markdown.

## Tests

- `crystal spec spec/markdown/ spec/build/pipeline_spec.cr --error-on-warnings`
- Full suite green (`crystal tool format --check`, `crystal spec --error-on-warnings`, `shards build`).
