require "../spec_helper"

describe Plombir::Markdown do
  it "renders headings and paragraphs" do
    Plombir::Markdown.render("# Hello\n\nWorld.\n").should eq("<h1>Hello</h1>\n<p>World.</p>\n")
  end

  it "renders emphasis, strikethrough, code, links, and images" do
    html = Plombir::Markdown.render("**bold**, *italic*, ~~old~~, `code`, [link](/a_b_c), and ![alt](/i_1.png).\n")

    html.should contain("<strong>bold</strong>")
    html.should contain("<em>italic</em>")
    html.should contain("<del>old</del>")
    html.should contain("<code>code</code>")
    html.should contain("<a href=\"/a_b_c\">link</a>")
    html.should contain("<img src=\"/i_1.png\" alt=\"alt\">")
  end

  it "handles multi-backtick inline code spans" do
    html = Plombir::Markdown.render("Use `` `code` `` here.\n")

    html.should eq("<p>Use <code>`code`</code> here.</p>\n")
  end

  it "renders lists, quotes, code blocks, and rules" do
    source = "- a\n- b\n\n1. one\n2. two\n\n> quoted\n\n```crystal\nputs 1\n```\n\n---\n"
    html = Plombir::Markdown.render(source)

    html.should contain("<ul>")
    html.should contain("<ol>")
    html.should contain("<blockquote>")
    html.should contain("<pre><code class=\"language-crystal\">")
    html.should contain("<hr>")
  end

  it "preserves blank lines inside fenced code blocks and supports tilde fences" do
    source = <<-MD
    ```
    line one

    line two
    ```

    ```yaml
    services:
      app:
        image: omicron:latest

        ports:
          - "8080:8080"
    ```

    ~~~sh title="install.sh"
    echo "line 1"

    echo "line 2"
    ~~~
    MD

    html = Plombir::Markdown.render(source)

    html.should contain("<pre><code>line one\n\nline two</code></pre>")
    html.should contain("<div class=\"code-block\" data-lang=\"yaml\">\n<pre><code class=\"language-yaml\">")
    html.should contain("<span class=\"hl-p\">services</span>:")
    html.should contain("\n\n    <span class=\"hl-p\">ports</span>:")
    html.should contain("<div class=\"code-block\" data-lang=\"sh\">")
    html.should contain("<span class=\"code-title\">install.sh</span>")
    html.should contain("<span class=\"hl-s\">&quot;line 1&quot;</span>\n\necho <span class=\"hl-s\">&quot;line 2&quot;</span>")
  end

  it "generates unique heading IDs and extracts TOC rows" do
    source = <<-MD
    # Page Title

    ## Quick Start

    ### Install `podman`

    ## Quick Start

    #### Deep Note

    ##### Too Deep For TOC
    MD

    result = Plombir::Markdown.render_with_toc(source)

    result.html.should contain("<h1>Page Title</h1>")
    result.html.should contain("<h2 id=\"quick-start\">Quick Start<a class=\"heading-anchor\" href=\"#quick-start\" aria-label=\"Link to Quick Start\"></a></h2>")
    result.html.should contain("<h3 id=\"install-podman\">Install <code>podman</code><a class=\"heading-anchor\" href=\"#install-podman\" aria-label=\"Link to Install podman\"></a></h3>")
    result.html.should contain("<h2 id=\"quick-start-2\">Quick Start<a class=\"heading-anchor\" href=\"#quick-start-2\" aria-label=\"Link to Quick Start\"></a></h2>")
    result.html.should contain("<h4 id=\"deep-note\">Deep Note<a class=\"heading-anchor\" href=\"#deep-note\" aria-label=\"Link to Deep Note\"></a></h4>")
    result.html.should contain("<h5 id=\"too-deep-for-toc\">Too Deep For TOC<a class=\"heading-anchor\" href=\"#too-deep-for-toc\" aria-label=\"Link to Too Deep For TOC\"></a></h5>")

    result.toc_rows.should eq([
      {"id" => "quick-start", "text" => "Quick Start", "level" => "2"},
      {"id" => "install-podman", "text" => "Install podman", "level" => "3"},
      {"id" => "quick-start-2", "text" => "Quick Start", "level" => "2"},
      {"id" => "deep-note", "text" => "Deep Note", "level" => "4"},
    ])
  end

  it "renders GFM tables with alignment and inline code pipes" do
    source = <<-MD
    | Flag | Default | Meaning |
    | :--- | :---: | ---: |
    | `--port` | `3000` | Listen port (`a | b`) |
    | `--strict` | `false` | Fail on warnings |
    MD

    html = Plombir::Markdown.render(source)

    html.should contain("<table>\n<thead>")
    html.should contain("<th style=\"text-align:left\">Flag</th>")
    html.should contain("<th style=\"text-align:center\">Default</th>")
    html.should contain("<th style=\"text-align:right\">Meaning</th>")
    html.should contain("<td style=\"text-align:left\"><code>--port</code></td>")
    html.should contain("<td style=\"text-align:right\">Listen port (<code>a | b</code>)</td>")
    html.should contain("</tbody>\n</table>")
  end

  it "renders GitHub-style callouts with default and custom titles" do
    source = <<-MD
    > [!WARNING]
    > Back up your database before upgrading.
    >
    > Second paragraph inside warning.

    > [!TIP] Pro tip
    > Run `plombir check --strict` in CI.
    MD

    html = Plombir::Markdown.render(source)

    html.should contain("<aside class=\"callout callout-warning\">\n<p class=\"callout-title\">Warning</p>\n<p>Back up your database before upgrading.</p>\n<p>Second paragraph inside warning.</p>\n</aside>")
    html.should contain("<aside class=\"callout callout-tip\">\n<p class=\"callout-title\">Pro tip</p>\n<p>Run <code>plombir check --strict</code> in CI.</p>\n</aside>")
  end

  it "renders nested lists and task lists" do
    source = <<-MD
    - Parent one
      - Child A
      - Child B
    - Parent two
      1. Step 1
      2. Step 2

    - [x] Done item
    - [ ] Open item
    MD

    html = Plombir::Markdown.render(source)

    html.should contain("<li>Parent one\n<ul>\n<li>Child A</li>\n<li>Child B</li>\n</ul>\n</li>")
    html.should contain("<li>Parent two\n<ol>\n<li>Step 1</li>\n<li>Step 2</li>\n</ol>\n</li>")
    html.should contain("<li class=\"task-list-item\"><input type=\"checkbox\" checked disabled> Done item</li>")
    html.should contain("<li class=\"task-list-item\"><input type=\"checkbox\" disabled> Open item</li>")
  end

  it "ignores leading blank lines before blocks" do
    Plombir::Markdown.render("\n# Hello\n\nWorld.\n").should eq("<h1>Hello</h1>\n<p>World.</p>\n")
  end

  it "escapes raw HTML instead of injecting it" do
    html = Plombir::Markdown.render("<script>alert(1)</script>\n")

    html.should contain("&lt;script&gt;")
    html.should_not contain("<script>")
  end

  it "keeps indented fenced code blocks and callouts inside numbered list items" do
    source = <<-MD
    1. Create `compose.yml`:

       ```yaml title="compose.yml"
       services:
         app:
           image: omicron:latest

           ports:
             - "8080:8080"
       ```

       > [!NOTE]
       > Adjust ports if `8080` is busy.

    2. Start the stack:

       ```bash
       podman compose up -d
       ```
    MD

    html = Plombir::Markdown.render(source)

    html.scan("<ol>").size.should eq(1)
    html.scan("</ol>").size.should eq(1)
    html.scan("<li>").size.should eq(2)
    html.should contain("<span class=\"code-title\">compose.yml</span>")
    html.should contain("<aside class=\"callout callout-note\">")
    html.should contain(%(podman compose up <span class="hl-v">-d</span>))
  end

  it "renders Markdown tabs with ARIA attributes, group sync, and fenced blocks" do
    source = <<-MD
    :::tabs group="container"
    :::tab Podman
    ```bash
    podman compose up -d
    ```
    :::tab Docker
    ```bash
    docker compose up -d
    ```
    :::
    MD

    html = Plombir::Markdown.render(source)

    html.should contain(%(<div class="tabs" data-tabs data-tab-group="container">))
    html.should contain(%(<button type="button" class="tab-btn" role="tab" aria-selected="true" data-tab-index="0">Podman</button>))
    html.should contain(%(<button type="button" class="tab-btn" role="tab" aria-selected="false" data-tab-index="1">Docker</button>))
    html.should contain(%(<div class="tab-panel" role="tabpanel" data-tab-panel="0" data-tab-label="Podman">))
    html.should contain(%(<div class="tab-panel" role="tabpanel" data-tab-panel="1" data-tab-label="Docker" hidden>))
    html.should contain(%(podman compose up <span class="hl-v">-d</span>))
    html.should contain(%(docker compose up <span class="hl-v">-d</span>))
  end

  it "renders bare autolinks, reference-style links, and footnotes" do
    source = <<-MD
    Visit <https://docs.omicron.blog> or email <ops@omicron.blog>.

    See the [ActivityPub spec][ap] and [Quick Start][^1].

    [ap]: https://www.w3.org/TR/activitypub/ "W3C ActivityPub"
    [Quick Start]: /docs/quick-start/
    [^1]: Federation requires a public HTTPS domain.
    MD

    html = Plombir::Markdown.render(source)

    html.should contain(%(<a href="https://docs.omicron.blog">https://docs.omicron.blog</a>))
    html.should contain(%(<a href="mailto:ops@omicron.blog">ops@omicron.blog</a>))
    html.should contain(%(<a href="https://www.w3.org/TR/activitypub/" title="W3C ActivityPub">ActivityPub spec</a>))
    html.should contain(%(<a href="/docs/quick-start/">Quick Start</a>))
    html.should contain(%(<sup class="footnote-ref"><a href="#fn-1" id="fnref-1">1</a></sup>))
    html.should contain(%(<section class="footnotes" aria-label="Footnotes">))
    html.should contain(%(<li id="fn-1"><p>Federation requires a public HTTPS domain.))
    html.should_not contain("[ap]:")
  end
end
