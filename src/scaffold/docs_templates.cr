# File templates for `plombir new <name> --template docs`
# (see `docs/adr/017-docs-scaffold.md`).
#
# Ships a responsive, accessible technical documentation starter with
# grouped collapsible sidebar, build-time active highlighting, right-hand
# TOC, prev/next walkthrough links, full-text search, dark/light theme
# toggle, zero-JS syntax highlighting, callouts, tables, copy buttons,
# and static redirects — with zero external dependencies.
module Plombir
  module Scaffold
    module DocsTemplates
      FILES = {
        "plombir.yml"                   => :config,
        ".gitignore"                    => :gitignore,
        "_data/sidebar.yml"             => :sidebar,
        "content/index.md"              => :index,
        "content/docs/quick-start.md"   => :quick_start,
        "content/docs/installation.md"  => :installation,
        "content/docs/configuration.md" => :configuration,
        "content/docs/architecture.md"  => :architecture,
        "content/search.md"             => :search,
        "content/404.md"                => :not_found,
        "layouts/default.html"          => :layout_default,
        "layouts/home.html"             => :layout_home,
        "layouts/doc.html"              => :layout_doc,
        "layouts/search.html"           => :layout_search,
        "assets/docs.css"               => :css,
        "assets/docs.js"                => :js,
        "components/.gitkeep"           => :gitkeep,
        "public/.gitkeep"               => :gitkeep,
      }

      def self.render(template : Symbol, name : String) : String
        render_template(template).gsub("__SITE_NAME__", name)
      end

      private def self.render_template(template : Symbol) : String
        case template
        when :config         then config
        when :gitignore      then gitignore
        when :sidebar        then sidebar
        when :index          then index
        when :quick_start    then quick_start
        when :installation   then installation
        when :configuration  then configuration
        when :architecture   then architecture
        when :search         then search_page
        when :not_found      then not_found_page
        when :layout_default then layout_default
        when :layout_home    then layout_home
        when :layout_doc     then layout_doc
        when :layout_search  then layout_search
        when :css            then stylesheet
        when :js             then script
        when :gitkeep        then ""
        else
          raise ArgumentError.new("Unknown docs scaffold template #{template.inspect}")
        end
      end

      private def self.config : String
        <<-'YAML'
        site:
          title: __SITE_NAME__
          description: Technical documentation for __SITE_NAME__.
          # url: https://docs.example.com

        build:
          output: dist

        collections:
          docs:
            sort: order
            schema:
              title: {type: string, required: true}
              description: {type: string, required: true}
              order: {type: number}

        redirects:
          /start/: /docs/quick-start/
        YAML
      end

      private def self.gitignore : String
        <<-'TEXT'
        /dist/
        /.plombir/
        TEXT
      end

      private def self.sidebar : String
        <<-'YAML'
        - title: Getting Started
          items:
            - title: Quick Start
              url: /docs/quick-start/
            - title: Installation
              url: /docs/installation/
        - title: Self-Hosting
          items:
            - title: Configuration
              url: /docs/configuration/
            - title: Architecture
              url: /docs/architecture/
        YAML
      end

      private def self.index : String
        <<-'MARKDOWN'
        ---
        title: __SITE_NAME__
        description: Fast, self-hostable documentation built with Plombir.
        layout: home
        ---

        # __SITE_NAME__

        Clear, fast technical documentation built with static HTML, zero framework bloat, and instant full-text search.

        - Start with the [Quick Start](/docs/quick-start/) guide
        - Review [Installation](/docs/installation/) channels and container setup
        - Configure runtime options in [Configuration](/docs/configuration/)
        MARKDOWN
      end

      private def self.quick_start : String
        <<-'MARKDOWN'
        ---
        title: Quick Start
        description: Launch __SITE_NAME__ locally in under five minutes.
        layout: doc
        order: 1
        redirect_from: /quick-start/
        tags:
          - guide
          - quick-start
        ---

        # Quick Start

        Get a local instance running with Podman (or Docker) in a few commands.

        ## Prerequisites

        - [x] Linux, macOS, or BSD host
        - [x] Podman `>= 4.9` (or Docker Compose v2)
        - [ ] A public domain with TLS for production federation

        ## Start with Compose

        1. Create a `compose.yml` file:

           ```yaml title="compose.yml"
           services:
             app:
               image: ghcr.io/example/__SITE_NAME__:latest
               restart: unless-stopped

               ports:
                 - "8080:8080"
               environment:
                 APP_HOST: "0.0.0.0"
                 APP_PORT: 8080
           ```

        2. Start the container stack using your preferred runtime[^1]:

           :::tabs group="container"
           :::tab Podman
           ```bash
           podman compose up -d
           podman compose logs -f --tail 50
           ```
           :::tab Docker
           ```bash
           docker compose up -d
           docker compose logs -f --tail 50
           ```
           :::

        > [!TIP]
        > Use `plombir check --strict` in CI to catch broken links, missing assets, and invalid frontmatter before publishing.

        ### Verify health

        ```bash
        curl -fsS http://127.0.0.1:8080/health
        ```

        [^1]: Rootless Podman is recommended on Linux servers; switching the tab above syncs across all guides.
        MARKDOWN
      end

      private def self.installation : String
        <<-'MARKDOWN'
        ---
        title: Installation
        description: Compare container, package, and source installation channels.
        layout: doc
        order: 2
        tags:
          - install
          - containers
        ---

        # Installation

        Choose the deployment channel that fits your infrastructure.

        ## Channel comparison

        | Channel | Upgrades | Rootless | Best for |
        | :--- | :---: | :---: | :--- |
        | Podman / OCI | Pull & restart | Yes | Production self-hosting |
        | Static binary | Replace file | Yes | Minimal VMs and systemd |
        | Build from source | Git rebuild | Yes | Contributors & custom patches |

        ## Reverse proxy example

        :::tabs group="proxy"
        :::tab Caddy
        ```caddy title="Caddyfile"
        docs.example.com {
          encode gzip
          reverse_proxy 127.0.0.1:8080
        }
        ```
        :::tab Nginx
        ```nginx title="/etc/nginx/sites-available/site.conf"
        server {
          listen 443;
          server_name docs.example.com;

          location / {
            proxy_pass http://127.0.0.1:8080;
            proxy_set_header Host $host;
            proxy_set_header X-Forwarded-Proto $scheme;
          }
        }
        ```
        :::

        > [!WARNING]
        > Always terminate TLS before exposing administrative endpoints to the public internet.
        MARKDOWN
      end

      private def self.configuration : String
        <<-'MARKDOWN'
        ---
        title: Configuration
        description: Environment variables and configuration file reference.
        layout: doc
        order: 3
        tags:
          - config
          - reference
        ---

        # Configuration

        Configure runtime settings through environment variables or a TOML file.

        ## Environment variables

        | Variable | Default | Required | Purpose |
        | :--- | :--- | :---: | :--- |
        | `APP_URL` | — | Yes | Public canonical origin |
        | `APP_PORT` | `8080` | No | Internal HTTP bind port |
        | `LOG_LEVEL` | `info` | No | Verbosity (`debug`, `info`, `warn`) |

        ### Example `.env`

        ```env title=".env"
        # Core public origin
        APP_URL="https://example.com"
        APP_PORT=8080
        LOG_LEVEL="info"
        ```

        > [!NOTE]
        > Environment variables take precedence over keys set in `config.toml`.
        MARKDOWN
      end

      private def self.architecture : String
        <<-'MARKDOWN'
        ---
        title: Architecture
        description: High-level overview of components and data flow.
        layout: doc
        order: 4
        tags:
          - architecture
        ---

        # Architecture

        Understand how static generation, routing, and search fit together.

        ## Pipeline stages

        1. Content discovery and frontmatter validation
           - Schema rules fail builds early on missing metadata
           - Drafts and future-dated entries stay excluded by default
        2. Markdown rendering and TOC extraction
           - Unique `id` anchors on `h2`–`h6`
           - Zero-JS build-time syntax highlighting
        3. Static asset fingerprinting and search indexing
           - Deterministic hashes under `dist/assets/`
           - Full-text `search.json` validated against `sitemap.xml`

        ## Search index schema

        ```json
        {
          "url": "/docs/quick-start/",
          "title": "Quick Start",
          "headings": ["Prerequisites", "Start with Compose"],
          "tags": ["guide", "quick-start"]
        }
        ```
        MARKDOWN
      end

      private def self.search_page : String
        <<-'MARKDOWN'
        ---
        title: Search
        description: Full-text search across every documentation page.
        layout: search
        ---

        # Search

        Search headings, commands, flags, and full page content.
        MARKDOWN
      end

      private def self.not_found_page : String
        <<-'MARKDOWN'
        ---
        title: Page not found
        description: The requested documentation page could not be found.
        layout: home
        ---

        # Page not found

        The page you requested does not exist or may have moved.

        - Return to the [home page](/)
        - Jump to the [Quick Start](/docs/quick-start/) guide
        - [Search the documentation](/search/)
        MARKDOWN
      end

      private def self.layout_default : String
        <<-'HTML'
        <!DOCTYPE html>
        <html lang="en">
          <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            {{ seo_head }}
            <script>
              (function () {
                var saved = localStorage.getItem("theme");
                if (saved === "dark" || saved === "light") {
                  document.documentElement.setAttribute("data-theme", saved);
                }
              })();
            </script>
            <link rel="stylesheet" href="/assets/docs.css">
            <noscript>
              <style>
                .tab-panel[hidden] { display: block !important; margin-top: 0.75rem; }
                .tab-panel::before { content: attr(data-tab-label); display: block; font-weight: 700; font-size: 0.85rem; margin-bottom: 0.35rem; color: var(--fg-muted); }
              </style>
            </noscript>
          </head>
          <body>
            <header class="topbar">
              <div class="topbar-inner">
                <div class="topbar-left">
                  <button type="button" class="icon-btn menu-btn" data-menu-toggle aria-label="Toggle navigation" aria-expanded="false">☰</button>
                  <a class="brand" href="/">{{ site.title }}</a>
                </div>
                <div class="topbar-right">
                  <a class="search-trigger" href="/search/" data-search-open>
                    <span>Search docs…</span>
                    <kbd>/</kbd>
                  </a>
                  <button type="button" class="icon-btn theme-btn" data-theme-toggle aria-label="Toggle dark mode">◐</button>
                </div>
              </div>
            </header>
            {{ content }}
            <dialog class="search-modal" data-search-modal aria-label="Search documentation">
              <div class="search-modal-head">
                <input type="search" data-modal-input placeholder="Search docs, flags, commands…" autocomplete="off">
                <button type="button" class="icon-btn" data-search-close aria-label="Close search">✕</button>
              </div>
              <ul class="search-modal-results" data-modal-results></ul>
            </dialog>
            <script src="/assets/docs.js" defer></script>
          </body>
        </html>
        HTML
      end

      private def self.layout_home : String
        <<-'HTML'
        ---
        layout: default
        ---

        <main class="home-shell">
          <section class="hero prose">
            {{ content }}
            <p class="hero-actions">
              <a class="btn-primary" href="/docs/quick-start/">Get started →</a>
              <a class="btn-secondary" href="/search/">Search docs</a>
            </p>
          </section>
          {% if data.sidebar %}
          <section class="home-grid" aria-label="Documentation sections">
            {% for sec in data.sidebar %}
            <div class="home-card">
              <h2>{{ sec.title }}</h2>
              <ul>
                {% for item in sec.items %}
                <li><a href="{{ item.url }}">{{ item.title }}</a></li>
                {% end %}
              </ul>
            </div>
            {% end %}
          </section>
          {% end %}
        </main>
        HTML
      end

      private def self.layout_doc : String
        <<-'HTML'
        ---
        layout: default
        ---

        <div class="docs-shell">
          <aside class="sidebar" data-sidebar aria-label="Documentation navigation">
            <nav>
              {% for sec in data.sidebar %}
              <details class="nav-group" open>
                <summary>{{ sec.title }}</summary>
                <ul>
                  {% for item in sec.items %}
                  <li>
                    <a href="{{ item.url }}"{% if item.url == url %} aria-current="page"{% end %}>{{ item.title }}</a>
                  </li>
                  {% end %}
                </ul>
              </details>
              {% end %}
            </nav>
          </aside>

          <main class="doc-main">
            <article class="prose">
              {{ content }}
            </article>
            {% if prev.url %}
            <nav class="pager" aria-label="Guide pagination">
              <a class="pager-link pager-prev" rel="prev" href="{{ prev.url }}">
                <span class="pager-label">← Previous</span>
                <span class="pager-title">{{ prev.title }}</span>
              </a>
              {% if next.url %}
              <a class="pager-link pager-next" rel="next" href="{{ next.url }}">
                <span class="pager-label">Next →</span>
                <span class="pager-title">{{ next.title }}</span>
              </a>
              {% end %}
            </nav>
            {% elsif next.url %}
            <nav class="pager" aria-label="Guide pagination">
              <span></span>
              <a class="pager-link pager-next" rel="next" href="{{ next.url }}">
                <span class="pager-label">Next →</span>
                <span class="pager-title">{{ next.title }}</span>
              </a>
            </nav>
            {% end %}
          </main>

          <aside class="toc" aria-label="On this page">
            {% if toc %}
            <p class="toc-heading">On this page</p>
            <ul>
              {% for h in toc %}
              <li class="toc-l{{ h.level }}"><a href="#{{ h.id }}">{{ h.text }}</a></li>
              {% end %}
            </ul>
            {% end %}
          </aside>
        </div>
        HTML
      end

      private def self.layout_search : String
        <<-'HTML'
        ---
        layout: default
        ---

        <main class="search-shell prose">
          {{ content }}
          <form action="/search/" method="get" role="search" class="search-form">
            <label for="q" class="sr-only">Search documentation</label>
            <input type="search" id="q" name="q" placeholder="Search commands, flags, config keys…" autocomplete="off" autofocus>
          </form>
          <noscript>
            <p>Search requires JavaScript. Browse guides from the <a href="/">home page</a>.</p>
          </noscript>
          <ul id="results" class="search-results"></ul>
        </main>
        HTML
      end

      private def self.stylesheet : String
        <<-'CSS'
        :root {
          color-scheme: light dark;
          --bg: #ffffff;
          --bg-subtle: #f7f8fa;
          --bg-code: #f4f5f7;
          --fg: #111827;
          --fg-muted: #4b5563;
          --border: #e5e7eb;
          --accent: #0f766e;
          --accent-soft: #ccfbf1;
          --hl-k: #9333ea;
          --hl-s: #0f766e;
          --hl-c: #6b7280;
          --hl-n: #c2410c;
          --hl-t: #1d4ed8;
          --hl-p: #0369a1;
          --hl-v: #b45309;
          --hl-a: #15803d;
          --hl-d: #b91c1c;
          --header-h: 3.5rem;
          --font-sans: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
          --font-mono: ui-monospace, "SFMono-Regular", Menlo, Consolas, monospace;
        }

        @media (prefers-color-scheme: dark) {
          :root:not([data-theme="light"]) {
            --bg: #0d1117;
            --bg-subtle: #161b22;
            --bg-code: #161b22;
            --fg: #e6edf3;
            --fg-muted: #9da7b3;
            --border: #30363d;
            --accent: #2dd4bf;
            --accent-soft: #134e4a;
            --hl-k: #d2a8ff;
            --hl-s: #7ee787;
            --hl-c: #8b949e;
            --hl-n: #ffa657;
            --hl-t: #79c0ff;
            --hl-p: #a5d6ff;
            --hl-v: #f2cc60;
            --hl-a: #7ee787;
            --hl-d: #ff7b72;
          }
        }

        :root[data-theme="dark"] {
          color-scheme: dark;
          --bg: #0d1117;
          --bg-subtle: #161b22;
          --bg-code: #161b22;
          --fg: #e6edf3;
          --fg-muted: #9da7b3;
          --border: #30363d;
          --accent: #2dd4bf;
          --accent-soft: #134e4a;
          --hl-k: #d2a8ff;
          --hl-s: #7ee787;
          --hl-c: #8b949e;
          --hl-n: #ffa657;
          --hl-t: #79c0ff;
          --hl-p: #a5d6ff;
          --hl-v: #f2cc60;
          --hl-a: #7ee787;
          --hl-d: #ff7b72;
        }

        * { box-sizing: border-box; }
        html { scroll-padding-top: calc(var(--header-h) + 1rem); }
        body {
          margin: 0;
          background: var(--bg);
          color: var(--fg);
          font-family: var(--font-sans);
          line-height: 1.65;
        }
        a { color: var(--accent); text-decoration: none; }
        a:hover { text-decoration: underline; }
        .sr-only {
          position: absolute; width: 1px; height: 1px; overflow: hidden;
          clip: rect(0, 0, 0, 0); white-space: nowrap;
        }

        .topbar {
          position: sticky; top: 0; z-index: 20;
          height: var(--header-h);
          background: var(--bg);
          border-bottom: 1px solid var(--border);
        }
        .topbar-inner {
          max-width: 86rem; height: 100%; margin: 0 auto; padding: 0 1.25rem;
          display: flex; align-items: center; justify-content: space-between; gap: 1rem;
        }
        .topbar-left, .topbar-right { display: flex; align-items: center; gap: 0.75rem; }
        .brand { font-weight: 700; color: var(--fg); letter-spacing: -0.02em; }
        .brand:hover { text-decoration: none; }
        .icon-btn {
          border: 1px solid var(--border); background: var(--bg-subtle); color: var(--fg);
          border-radius: 6px; padding: 0.3rem 0.55rem; cursor: pointer; font-size: 0.95rem;
        }
        .menu-btn { display: none; }
        .search-trigger {
          display: inline-flex; align-items: center; gap: 0.75rem;
          border: 1px solid var(--border); background: var(--bg-subtle); color: var(--fg-muted);
          border-radius: 6px; padding: 0.3rem 0.65rem; font-size: 0.875rem;
        }
        .search-trigger:hover { text-decoration: none; border-color: var(--accent); }
        kbd {
          font-family: var(--font-mono); font-size: 0.75rem;
          border: 1px solid var(--border); border-radius: 4px; padding: 0.05rem 0.35rem;
        }

        .docs-shell {
          max-width: 86rem; margin: 0 auto;
          display: grid; grid-template-columns: 16rem minmax(0, 1fr) 14rem;
          gap: 2rem; padding: 1.5rem 1.25rem 4rem;
        }
        .sidebar, .toc {
          position: sticky; top: calc(var(--header-h) + 1.5rem);
          align-self: start; max-height: calc(100vh - var(--header-h) - 2rem); overflow-y: auto;
        }
        .nav-group { margin-bottom: 1rem; }
        .nav-group summary {
          font-size: 0.8rem; font-weight: 700; text-transform: uppercase;
          letter-spacing: 0.04em; color: var(--fg-muted); cursor: pointer; margin-bottom: 0.35rem;
        }
        .nav-group ul, .toc ul { list-style: none; margin: 0; padding: 0; }
        .nav-group a {
          display: block; padding: 0.3rem 0.6rem; border-radius: 6px;
          color: var(--fg); font-size: 0.92rem;
        }
        .nav-group a[aria-current="page"] {
          background: var(--accent-soft); color: var(--fg); font-weight: 600;
        }
        .toc-heading {
          margin: 0 0 0.5rem; font-size: 0.8rem; font-weight: 700;
          text-transform: uppercase; letter-spacing: 0.04em; color: var(--fg-muted);
        }
        .toc a { display: block; padding: 0.2rem 0; font-size: 0.85rem; color: var(--fg-muted); }
        .toc a:hover, .toc a.is-active { color: var(--accent); font-weight: 600; }
        .toc-l3 { padding-left: 0.75rem; }
        .toc-l4 { padding-left: 1.5rem; }

        .doc-main { min-width: 0; max-width: 46rem; }
        .prose h1 { margin-top: 0; font-size: 2rem; letter-spacing: -0.025em; line-height: 1.2; }
        .prose h2 { margin-top: 2.25rem; font-size: 1.4rem; border-bottom: 1px solid var(--border); padding-bottom: 0.3rem; }
        .prose h3 { margin-top: 1.6rem; font-size: 1.12rem; }
        .prose img { max-width: 100%; height: auto; border-radius: 8px; }
        .heading-anchor {
          margin-left: 0.45rem; color: var(--fg-muted); opacity: 0;
          font-weight: 400; text-decoration: none; transition: opacity 0.12s ease;
        }
        .heading-anchor::before { content: "#"; }
        .prose :is(h2, h3, h4, h5, h6):hover .heading-anchor,
        .heading-anchor:focus { opacity: 1; text-decoration: none; color: var(--accent); }
        .prose code {
          font-family: var(--font-mono); font-size: 0.88em;
          background: var(--bg-code); padding: 0.12rem 0.35rem; border-radius: 4px;
        }
        .prose pre {
          margin: 0; padding: 1rem; overflow-x: auto;
          background: var(--bg-code); border-radius: 8px;
        }
        .prose pre code { background: none; padding: 0; font-size: 0.86rem; line-height: 1.55; }
        .code-block {
          position: relative; margin: 1.25rem 0;
          border: 1px solid var(--border); border-radius: 8px; overflow: hidden;
        }
        .code-block pre { border-radius: 0; }
        .code-header {
          display: flex; align-items: center; justify-content: space-between;
          padding: 0.4rem 0.85rem; background: var(--bg-subtle);
          border-bottom: 1px solid var(--border); font-size: 0.8rem; color: var(--fg-muted);
          font-family: var(--font-mono);
        }
        .copy-btn {
          position: absolute; top: 0.45rem; right: 0.5rem;
          border: 1px solid var(--border); background: var(--bg); color: var(--fg-muted);
          border-radius: 5px; padding: 0.2rem 0.5rem; font-size: 0.75rem; cursor: pointer;
        }
        .code-block:has(.code-header) .copy-btn { top: 2.55rem; }
        .copy-btn:hover { color: var(--fg); border-color: var(--accent); }

        .hl-k { color: var(--hl-k); font-weight: 600; }
        .hl-s { color: var(--hl-s); }
        .hl-c { color: var(--hl-c); font-style: italic; }
        .hl-n { color: var(--hl-n); }
        .hl-t { color: var(--hl-t); }
        .hl-p { color: var(--hl-p); }
        .hl-v { color: var(--hl-v); }
        .hl-a { color: var(--hl-a); }
        .hl-d { color: var(--hl-d); }

        .prose table { width: 100%; border-collapse: collapse; margin: 1.25rem 0; font-size: 0.92rem; }
        .prose th, .prose td { border: 1px solid var(--border); padding: 0.55rem 0.75rem; text-align: left; }
        .prose th { background: var(--bg-subtle); font-weight: 600; }
        .task-list-item { list-style: none; margin-left: -1.2rem; }

        .callout {
          margin: 1.25rem 0; padding: 0.85rem 1rem;
          border-left: 4px solid var(--accent); background: var(--bg-subtle); border-radius: 0 8px 8px 0;
        }
        .callout-title { margin: 0 0 0.35rem; font-weight: 700; font-size: 0.9rem; }
        .callout p:last-child { margin-bottom: 0; }
        .callout-warning, .callout-caution { border-left-color: #d97706; }

        .tabs { margin: 1.25rem 0; border: 1px solid var(--border); border-radius: 8px; overflow: hidden; }
        .tab-list {
          display: flex; gap: 0.25rem; padding: 0.35rem 0.5rem 0;
          background: var(--bg-subtle); border-bottom: 1px solid var(--border);
        }
        .tab-btn {
          border: none; border-bottom: 2px solid transparent; background: transparent;
          color: var(--fg-muted); padding: 0.45rem 0.75rem; font-size: 0.85rem;
          font-weight: 600; cursor: pointer; font-family: inherit;
        }
        .tab-btn:hover { color: var(--fg); }
        .tab-btn[aria-selected="true"] { color: var(--accent); border-bottom-color: var(--accent); }
        .tab-panel { padding: 0.85rem 1rem; }
        .tab-panel > :first-child { margin-top: 0; }
        .tab-panel > :last-child { margin-bottom: 0; }

        .footnotes {
          margin-top: 2.5rem; padding-top: 1rem; border-top: 1px solid var(--border);
          font-size: 0.88rem; color: var(--fg-muted);
        }
        .footnote-ref a { padding: 0 0.15rem; font-weight: 600; }
        .footnote-backref { margin-left: 0.35rem; }

        .pager {
          margin-top: 3rem; padding-top: 1.5rem; border-top: 1px solid var(--border);
          display: grid; grid-template-columns: 1fr 1fr; gap: 1rem;
        }
        .pager-link {
          display: flex; flex-direction: column; gap: 0.2rem;
          border: 1px solid var(--border); border-radius: 8px; padding: 0.85rem 1rem;
        }
        .pager-link:hover { border-color: var(--accent); text-decoration: none; }
        .pager-next { text-align: right; }
        .pager-label { font-size: 0.8rem; color: var(--fg-muted); }
        .pager-title { font-weight: 600; color: var(--fg); }

        .home-shell, .search-shell { max-width: 60rem; margin: 0 auto; padding: 2.5rem 1.25rem 4rem; }
        .hero-actions { display: flex; gap: 0.75rem; margin-top: 1.5rem; }
        .btn-primary, .btn-secondary {
          display: inline-block; padding: 0.55rem 1rem; border-radius: 7px; font-weight: 600;
        }
        .btn-primary { background: var(--accent); color: #ffffff; }
        .btn-secondary { border: 1px solid var(--border); color: var(--fg); }
        .home-grid {
          margin-top: 2.5rem; display: grid; gap: 1rem;
          grid-template-columns: repeat(auto-fit, minmax(15rem, 1fr));
        }
        .home-card { border: 1px solid var(--border); border-radius: 8px; padding: 1.1rem; }
        .home-card h2 { margin: 0 0 0.65rem; font-size: 1rem; }
        .home-card ul { margin: 0; padding-left: 1.1rem; }

        .search-form input, .search-modal input {
          width: 100%; padding: 0.65rem 0.85rem; font-size: 1rem;
          border: 1px solid var(--border); border-radius: 7px;
          background: var(--bg); color: var(--fg);
        }
        .search-results, .search-modal-results { list-style: none; padding: 0; margin: 1rem 0 0; }
        .search-results li, .search-modal-results li {
          padding: 0.65rem 0; border-bottom: 1px solid var(--border);
        }
        .search-results p, .search-modal-results p {
          margin: 0.25rem 0 0; font-size: 0.88rem; color: var(--fg-muted);
        }
        .search-modal {
          width: min(38rem, 92vw); padding: 1rem;
          border: 1px solid var(--border); border-radius: 10px;
          background: var(--bg); color: var(--fg);
        }
        .search-modal::backdrop { background: rgba(0, 0, 0, 0.45); }
        .search-modal-head { display: flex; gap: 0.5rem; }

        @media (max-width: 68rem) {
          .docs-shell { grid-template-columns: 15rem minmax(0, 1fr); }
          .toc { display: none; }
        }
        @media (max-width: 48rem) {
          .menu-btn { display: inline-flex; }
          .docs-shell { grid-template-columns: 1fr; }
          .sidebar {
            display: none; position: fixed; left: 0; top: var(--header-h); bottom: 0;
            width: 17rem; z-index: 30; background: var(--bg);
            border-right: 1px solid var(--border); padding: 1rem;
          }
          .sidebar.is-open { display: block; }
          .pager { grid-template-columns: 1fr; }
        }
        CSS
      end

      private def self.script : String
        <<-'JS'
        (function () {
          // 1. Light/dark theme toggle
          var themeBtn = document.querySelector("[data-theme-toggle]");
          if (themeBtn) {
            themeBtn.addEventListener("click", function () {
              var current = document.documentElement.getAttribute("data-theme");
              var prefersDark = window.matchMedia("(prefers-color-scheme: dark)").matches;
              var next = current ? (current === "dark" ? "light" : "dark") : (prefersDark ? "light" : "dark");
              document.documentElement.setAttribute("data-theme", next);
              localStorage.setItem("theme", next);
            });
          }

          // 2. Mobile sidebar toggle
          var menuBtn = document.querySelector("[data-menu-toggle]");
          var sidebar = document.querySelector("[data-sidebar]");
          if (menuBtn && sidebar) {
            menuBtn.addEventListener("click", function () {
              var open = sidebar.classList.toggle("is-open");
              menuBtn.setAttribute("aria-expanded", open ? "true" : "false");
            });
          }

          // 3. Progressive one-click copy buttons on highlighted code blocks
          document.querySelectorAll(".code-block").forEach(function (block) {
            var code = block.querySelector("pre code");
            if (!code) return;
            var btn = document.createElement("button");
            btn.type = "button";
            btn.className = "copy-btn";
            btn.textContent = "Copy";
            btn.addEventListener("click", function () {
              navigator.clipboard.writeText(code.textContent || "").then(function () {
                btn.textContent = "Copied";
                setTimeout(function () { btn.textContent = "Copy"; }, 1600);
              });
            });
            block.appendChild(btn);
          });

          // 4. WAI-ARIA Markdown tabs with optional cross-page group sync
          function activateTab(container, index) {
            var btns = container.querySelectorAll(":scope > .tab-list > [role='tab']");
            var panels = container.querySelectorAll(":scope > [role='tabpanel']");
            btns.forEach(function (btn, i) {
              var active = i === index;
              btn.setAttribute("aria-selected", active ? "true" : "false");
              btn.tabIndex = active ? 0 : -1;
            });
            panels.forEach(function (panel, i) {
              panel.hidden = i !== index;
            });
          }

          function syncTabGroup(group, label) {
            if (!group) return;
            localStorage.setItem("plombir-tab:" + group, label);
            document.querySelectorAll("[data-tabs][data-tab-group='" + group + "']").forEach(function (other) {
              var btns = other.querySelectorAll(":scope > .tab-list > [role='tab']");
              btns.forEach(function (btn, idx) {
                if (btn.textContent === label) activateTab(other, idx);
              });
            });
          }

          document.querySelectorAll("[data-tabs]").forEach(function (container) {
            var group = container.getAttribute("data-tab-group");
            var btns = Array.prototype.slice.call(container.querySelectorAll(":scope > .tab-list > [role='tab']"));
            if (!btns.length) return;
            if (group) {
              var saved = localStorage.getItem("plombir-tab:" + group);
              if (saved) {
                btns.forEach(function (btn, idx) {
                  if (btn.textContent === saved) activateTab(container, idx);
                });
              }
            }
            btns.forEach(function (btn, idx) {
              btn.addEventListener("click", function () {
                activateTab(container, idx);
                syncTabGroup(group, btn.textContent || "");
              });
              btn.addEventListener("keydown", function (e) {
                var next = idx;
                if (e.key === "ArrowRight") next = (idx + 1) % btns.length;
                else if (e.key === "ArrowLeft") next = (idx - 1 + btns.length) % btns.length;
                else if (e.key === "Home") next = 0;
                else if (e.key === "End") next = btns.length - 1;
                else return;
                e.preventDefault();
                btns[next].focus();
                activateTab(container, next);
                syncTabGroup(group, btns[next].textContent || "");
              });
            });
          });

          // 5. Active right-hand TOC scroll-spy
          var tocLinks = Array.prototype.slice.call(document.querySelectorAll(".toc a[href^='#']"));
          if (tocLinks.length && "IntersectionObserver" in window) {
            var byId = {};
            tocLinks.forEach(function (a) { byId[a.getAttribute("href").slice(1)] = a; });
            var headings = Object.keys(byId).map(function (id) { return document.getElementById(id); }).filter(Boolean);
            var observer = new IntersectionObserver(function (entries) {
              entries.forEach(function (entry) {
                if (entry.isIntersecting) {
                  tocLinks.forEach(function (a) { a.classList.remove("is-active"); });
                  var link = byId[entry.target.id];
                  if (link) link.classList.add("is-active");
                }
              });
            }, { rootMargin: "0px 0px -70% 0px" });
            headings.forEach(function (h) { observer.observe(h); });
          }

          // 6. Shared full-text search ranking over /search.json
          var indexPromise = null;
          function loadIndex() {
            if (!indexPromise) {
              indexPromise = fetch("/search.json").then(function (r) { return r.json(); }).catch(function () { return []; });
            }
            return indexPromise;
          }

          function score(page, words) {
            var title = (page.title || "").toLowerCase();
            var headings = (page.headings || []).join(" ").toLowerCase();
            var tags = (page.tags || []).join(" ").toLowerCase();
            var body = ((page.excerpt || "") + " " + (page.body || "")).toLowerCase();
            var hay = title + " " + headings + " " + tags + " " + body;
            if (!words.every(function (w) { return hay.indexOf(w) !== -1; })) return 0;
            var pts = 1;
            words.forEach(function (w) {
              if (title.indexOf(w) !== -1) pts += 10;
              if (headings.indexOf(w) !== -1) pts += 5;
              if (tags.indexOf(w) !== -1) pts += 3;
            });
            return pts;
          }

          function snippet(page, words) {
            var src = page.body || page.excerpt || "";
            if (!src) return "";
            var lower = src.toLowerCase();
            var pos = -1;
            for (var i = 0; i < words.length; i++) {
              var idx = lower.indexOf(words[i]);
              if (idx !== -1 && (pos === -1 || idx < pos)) pos = idx;
            }
            if (pos === -1) return src.slice(0, 140);
            var start = Math.max(0, pos - 40);
            var out = src.slice(start, start + 140).trim();
            return (start > 0 ? "..." : "") + out + (start + 140 < src.length ? "..." : "");
          }

          function renderHits(pages, query, target) {
            target.innerHTML = "";
            var words = query.trim().toLowerCase().split(/\s+/).filter(Boolean);
            if (!words.length) return;
            var hits = pages.map(function (page) { return { page: page, score: score(page, words) }; })
              .filter(function (entry) { return entry.score > 0; })
              .sort(function (a, b) { return b.score - a.score; })
              .slice(0, 20);
            hits.forEach(function (entry) {
              var li = document.createElement("li");
              var a = document.createElement("a");
              a.href = entry.page.url;
              a.textContent = entry.page.title;
              li.appendChild(a);
              var text = snippet(entry.page, words);
              if (text) {
                var p = document.createElement("p");
                p.textContent = text;
                li.appendChild(p);
              }
              target.appendChild(li);
            });
            if (!target.children.length) {
              var empty = document.createElement("li");
              empty.textContent = "No matching pages.";
              target.appendChild(empty);
            }
          }

          // Dedicated /search/ page wiring
          var pageInput = document.getElementById("q");
          var pageResults = document.getElementById("results");
          if (pageInput && pageResults) {
            loadIndex().then(function (pages) {
              var preset = new URLSearchParams(window.location.search).get("q");
              if (preset) { pageInput.value = preset; renderHits(pages, preset, pageResults); }
              pageInput.addEventListener("input", function (e) { renderHits(pages, e.target.value, pageResults); });
            });
          }

          // Quick-search modal ("/" or Ctrl/Cmd+K)
          var modal = document.querySelector("[data-search-modal]");
          var openBtn = document.querySelector("[data-search-open]");
          var closeBtn = document.querySelector("[data-search-close]");
          var modalInput = document.querySelector("[data-modal-input]");
          var modalResults = document.querySelector("[data-modal-results]");
          function openModal() {
            if (!modal || !modal.showModal) return;
            modal.showModal();
            modalInput.focus();
            loadIndex().then(function (pages) {
              modalInput.oninput = function (e) { renderHits(pages, e.target.value, modalResults); };
            });
          }
          if (openBtn && modal && modal.showModal) {
            openBtn.addEventListener("click", function (e) { e.preventDefault(); openModal(); });
          }
          if (closeBtn && modal) {
            closeBtn.addEventListener("click", function () { modal.close(); });
          }
          document.addEventListener("keydown", function (e) {
            if ((e.key === "k" && (e.metaKey || e.ctrlKey)) || (e.key === "/" && document.activeElement.tagName !== "INPUT" && document.activeElement.tagName !== "TEXTAREA")) {
              if (modal && modal.showModal && !modal.open) {
                e.preventDefault();
                openModal();
              }
            }
          });
        })();
        JS
      end
    end
  end
end
