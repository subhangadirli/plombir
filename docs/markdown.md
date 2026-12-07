# Markdown

Plombir renders a documentation-ready CommonMark/GFM subset with a
zero-dependency built-in renderer (see `adr/001-markdown-renderer.md`
and `adr/012-docs-markdown.md`).

Supported:

- Headings (`#`–`######`): `h2`–`h6` automatically get unique `id`
  slugs (`setup`, `setup-2`, …) for deep linking; `h2`–`h4` headings
  are exposed to layouts as `toc` (`page.toc`) with `id`, `text`, and
  `level` keys.
- Paragraphs and horizontal rules (`---`, `***`, `___`).
- Inline formatting: `**bold**`, `*italic*`, `~~strikethrough~~`,
  `` `inline code` `` (including multi-backtick spans),
  `[links](/url/)`, `![images](/assets/i.png)`.
- Lists: `-`/`*`/`+` unordered, `1.` ordered, nested sub-lists, and
  task lists (`- [ ]` / `- [x]`).
- GFM tables with optional `:---`, `:---:`, and `---:` column
  alignment.
- Blockquotes (`> …`, including multi-paragraph blocks) and
  GitHub-style callouts (`> [!NOTE]`, `> [!TIP]`, `> [!IMPORTANT]`,
  `> [!WARNING]`, `> [!CAUTION]`, with optional custom titles).
- Fenced code blocks (`` ``` `` or `~~~`, preserving internal blank
  lines, optional language class, and optional `title="filename"`),
  with built-in zero-JS syntax highlighting (see `adr/013-syntax-highlighting.md`).

## Syntax highlighting

Fenced blocks with a language or `title="..."` render inside
`<div class="code-block" data-lang="...">` wrapping
`<pre><code class="language-...">`. Built-in tokenizers cover `bash`/`sh`,
`yaml`/`yml`, `json`/`jsonc`, `toml`/`ini`/`env`, `dockerfile`, `nginx`/`conf`,
`crystal`/`ruby`, `js`/`ts`, `html`/`xml`/`svg`, `css`, `sql`, and `diff`.
Unknown languages render escaped plain text.

Style tokens in CSS with `.hl-k` (keyword), `.hl-s` (string), `.hl-c`
(comment), `.hl-n` (number/literal), `.hl-t` (type/tag/section),
`.hl-p` (property/key/attribute), `.hl-v` (variable/flag), `.hl-a`
(diff added), and `.hl-d` (diff removed).

Notes:

- Raw HTML in Markdown is **escaped, not injected** — write
  presentational markup in layouts/components instead.
- The first `# heading` becomes the page `title` when frontmatter
  has none (see `content.md`).
- `<!--more-->` splits the excerpt (see `content.md`); everything
  else stays escaped in the rendered body.
