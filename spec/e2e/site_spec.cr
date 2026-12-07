require "../spec_helper"
require "http/client"

# End-to-end smoke: `new → build → check → preview` on temp dirs.
# In-process (CLI entrypoints + real HTTP server) so it stays
# deterministic and under 60s; the release binary path is covered by
# manual smoke in the PR transcript.
describe "E2E site lifecycle" do
  it "new builds, checks, and previews byte-identical output" do
    with_tempdir do |dir|
      root = Plombir::Scaffold::Site.new("site", dir).create

      build_io, build_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Build.call([] of String, root, build_io, build_err).should eq(0)
      build_io.to_s.should contain("✓ Rendered 4 pages")

      dist = File.join(root, "dist")
      File.exists?(File.join(dist, "index.html")).should be_true
      File.exists?(File.join(dist, "posts", "hello-world", "index.html")).should be_true
      File.exists?(File.join(dist, "pages", "about", "index.html")).should be_true
      File.exists?(File.join(dist, "search", "index.html")).should be_true
      File.exists?(File.join(dist, "search.json")).should be_true
      File.exists?(File.join(dist, "sitemap.xml")).should be_true
      File.exists?(File.join(dist, "robots.txt")).should be_true

      check_io, check_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Check.call([] of String, root, check_io, check_err).should eq(0)

      with_static_server(dist) do |port|
        home = HTTP::Client.get("http://127.0.0.1:#{port}/")
        home.status.should eq(HTTP::Status::OK)
        home.body.should eq(File.read(File.join(dist, "index.html")))

        post = HTTP::Client.get("http://127.0.0.1:#{port}/posts/hello-world/")
        post.status.should eq(HTTP::Status::OK)
        post.body.should eq(File.read(File.join(dist, "posts", "hello-world", "index.html")))
      end
    end
  end

  it "scaffolds, builds strictly, checks cleanly, and serves a --template docs site" do
    with_tempdir do |dir|
      root = Plombir::Scaffold::Site.new("omicron-docs", dir, "docs").create
      # Set site.url to verify zero warnings under --strict check too.
      cfg_path = File.join(root, "plombir.yml")
      File.write(cfg_path, File.read(cfg_path).sub("# url: https://docs.example.com", "url: https://docs.omicron.blog"))

      build_io, build_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Build.call(["--strict", "--minify"], root, build_io, build_err).should eq(0)
      build_err.to_s.should be_empty

      check_io, check_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Check.call(["--strict"], root, check_io, check_err).should eq(0)
      check_io.to_s.should contain("No problems found.")

      dist = File.join(root, "dist")
      qs = File.read(File.join(dist, "docs", "quick-start", "index.html"))
      qs.should contain(%(href="/docs/quick-start/" aria-current="page"))
      qs.should contain(%(href="#start-with-compose"))
      qs.should contain(%(<h2 id="start-with-compose">))
      qs.should contain(%(class="heading-anchor"))
      qs.should contain(%(data-tab-group="container"))
      qs.should contain(%(class="footnotes"))
      qs.should contain(%(class="callout callout-tip"))
      qs.should contain(%(class="hl-p"))
      qs.should contain(%(rel="next" href="/docs/installation/"))

      install = File.read(File.join(dist, "docs", "installation", "index.html"))
      install.should contain("<table>")
      install.should contain(%(data-tab-group="proxy"))
      install.should contain(%(rel="prev" href="/docs/quick-start/"))
      install.should contain(%(rel="next" href="/docs/configuration/"))

      File.exists?(File.join(dist, "404.html")).should be_true
      with_static_server(dist) do |port|
        missing = HTTP::Client.get("http://127.0.0.1:#{port}/does-not-exist/")
        missing.status.should eq(HTTP::Status::NOT_FOUND)
        missing.body.should contain("Page not found")
      end

      redirect = File.read(File.join(dist, "quick-start", "index.html"))
      redirect.should contain(%(content="0; url=/docs/quick-start/"))
      File.exists?(File.join(dist, "start", "index.html")).should be_true

      search = File.read(File.join(dist, "search.json"))
      search.should contain("podman compose up -d")
      search.should contain("Start with Compose")
    end
  end

  it "builds and strictly checks a data-driven portfolio site with nested _data, forloop, join, raw, and site.image" do
    with_tempdir do |dir|
      files = {
        "plombir.yml" => <<-YAML,
          site:
            title: Subhan Gadirli
            description: Full-stack developer and Linux enthusiast.
            url: https://jkgadirli.dev
            image: /assets/images/pp.jpeg
          YAML
        "assets/images/pp.jpeg"     => "fake-jpeg-bytes",
        "assets/images/plombir.svg" => "<svg></svg>",
        "_data/projects.yml"        => "- title: plombir\n  href: https://github.com/subhangadirli/plombir\n  logo:\n    src: /assets/images/plombir.svg\n    mode: mark\n  tags:\n    - Crystal\n    - CLI\n",
        "_data/skills.yml"          => "- label: Languages\n  items:\n    - Crystal\n    - TypeScript\n",
        "_data/journey.yml"         => "- title: Founder\n  lead: Omicron\n  year_marker: \"2026\"\n  meta:\n    - Self-employed\n    - Remote\n",
        "_data/socials.yml"         => "- label: Mastodon\n  href: https://mastodon.social/@subhanqedirli\n  me: true\n",
        "_data/resume.json"         => %({"css": ".paper h1 { color: #111; }", "body": "<h1>Subhan Gadirli</h1>"}),
        "content/index.md"          => "---\ntitle: Subhan Gadirli\ndescription: Portfolio.\nlayout: home\n---\n",
        "content/resume.md"         => "---\ntitle: Resume\ndescription: Developer resume.\nlayout: resume\n---\n",
        "layouts/home.html"         => <<-HTML,
        <!DOCTYPE html>
        <html lang="en">
          <head>
            {{ seo_head }}
            {% for s in data.socials %}{% if s.me %}<link rel="me" href="{{ s.href }}">{% end %}{% end %}
          </head>
          <body>
            {% for p in data.projects %}
              <a href="{{ p.href }}"><img src="{{ p.logo.src }}" class="{% if p.logo.mode == "mark" %}mark{% end %}">{{ p.title }}</a>
              <span>{{ p.tags | join: " / " }}</span>
            {% end %}
            {% for g in data.skills %}
              <h3>{{ g.label }}</h3>
              {% for item in g.items %}{% if forloop.first == "false" %}, {% end %}{{ item }}{% end %}
            {% end %}
            {% for j in data.journey %}
              {% if j.year_marker %}<span>{{ j.year_marker }}</span>{% end %}
              <p>{{ j.lead }} / {{ j.meta | join: " / " }}</p>
            {% end %}
            <a href="/resume/">Resume</a>
          </body>
        </html>
        HTML
        "layouts/resume.html" => <<-HTML,
        <!DOCTYPE html>
        <html lang="en">
          <head>{{ seo_head }}<style>{{ data.resume.css | raw }}</style></head>
          <body><div class="paper">{{ data.resume.body | raw }}</div><a href="/">Home</a></body>
        </html>
        HTML
      }
      files.each do |relative, body|
        path = File.join(dir, relative)
        Dir.mkdir_p(File.dirname(path))
        File.write(path, body)
      end

      build_io, build_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Build.call(["--strict", "--minify"], dir, build_io, build_err).should eq(0)
      build_err.to_s.should be_empty

      check_io, check_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Check.call(["--strict"], dir, check_io, check_err).should eq(0)
      check_io.to_s.should contain("No problems found.")

      pp_hash = Plombir::Assets::Fingerprint.hash8("fake-jpeg-bytes")
      svg_hash = Plombir::Assets::Fingerprint.hash8("<svg></svg>")

      home = File.read(File.join(dir, "dist", "index.html"))
      home.should contain(%(property="og:image" content="https://jkgadirli.dev/assets/images/pp.#{pp_hash}.jpeg"))
      home.should contain(%(rel="me" href="https://mastodon.social/@subhanqedirli"))
      home.should contain(%(src="/assets/images/plombir.#{svg_hash}.svg" class="mark"))
      home.should contain("<span>Crystal / CLI</span>")
      home.should contain("Crystal, TypeScript")
      home.should contain("<p>Omicron / Self-employed / Remote</p>")

      resume = File.read(File.join(dir, "dist", "resume", "index.html"))
      resume.should contain("<style>.paper h1 { color: #111; }</style>")
      resume.should contain("<div class=\"paper\"><h1>Subhan Gadirli</h1></div>")
    end
  end

  it "builds 200 pages within the 1s budget" do
    with_tempdir do |dir|
      layouts = File.join(dir, "layouts")
      Dir.mkdir_p(File.join(dir, "content", "posts"))
      Dir.mkdir_p(layouts)
      File.write(File.join(layouts, "default.html"), "<main>{{ content }}</main>")
      200.times do |i|
        name = "page-%03d" % (i + 1)
        File.write(
          File.join(dir, "content", "posts", "#{name}.md"),
          "---\ntitle: #{name}\ndate: 2026-09-13\n---\n\n# #{name}\n\nBody #{name}.\n"
        )
      end

      result = Plombir::Build::Pipeline.run(Plombir::Build::Context.new(dir))

      result.pages.should eq(200)
      result.elapsed_ms.should be < 1000
      File.exists?(File.join(dir, "dist", "posts", "page-200", "index.html")).should be_true
    end
  end

  it "installs a theme via CLI, overrides files and theme_config, builds, checks, and serves it" do
    with_tempdir do |dir|
      theme_repo = File.join(dir, "vitepress-style")
      create_spec_git_repo(theme_repo, {
        "theme.yml" => <<-YAML,
          name: vitepress-style
          version: 1.0.0
          description: VitePress-inspired docs theme
          config:
            branding:
              site_title: Default Title
              accent: "#42b883"
            nav:
              - label: Home
                url: /
          YAML
        "layouts/default.html" => <<-HTML,
          <!DOCTYPE html>
          <html lang="en">
          <head>
            {{ seo_head }}
            <link rel="stylesheet" href="/assets/theme.css">
            <style>:root { --vp-brand: {{ theme.branding.accent }}; }</style>
            {% include "head_custom" %}
          </head>
          <body>
            <header><span>{{ theme.branding.site_title }}</span></header>
            <main>{{ content }}</main>
          </body>
          </html>
          HTML
        "layouts/head_custom.html" => "",
        "assets/theme.css"         => "body { font-family: system-ui, sans-serif; }\n",
      }, tag: "v1.0.0")

      site = File.join(dir, "my-docs")
      Dir.mkdir_p(File.join(site, "content"))
      Dir.mkdir_p(File.join(site, "layouts"))
      File.write(File.join(site, "content", "index.md"), "---\ntitle: Docs Home\ndescription: Getting started.\n---\n\n# Docs Home\n\nWelcome.\n")
      File.write(File.join(site, "layouts", "head_custom.html"), %(<meta name="x-site" content="override">))
      File.write(File.join(site, "plombir.yml"), <<-YAML)
      site:
        title: My Docs
        description: Project documentation.
        url: https://docs.example.com
      theme: vitepress
      theme_config:
        branding:
          site_title: My Custom Docs
      YAML

      Plombir::CLI::Theme.call(["add", "file://#{theme_repo}@v1.0.0", "vitepress"], site, IO::Memory.new, IO::Memory.new).should eq(0)

      build_io, build_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Build.call(["--strict", "--minify"], site, build_io, build_err).should eq(0)
      build_err.to_s.should be_empty

      check_io, check_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Check.call(["--strict"], site, check_io, check_err).should eq(0)
      check_io.to_s.should contain("No problems found.")

      with_static_server(File.join(site, "dist")) do |port|
        res = HTTP::Client.get("http://127.0.0.1:#{port}/")
        res.status.should eq(HTTP::Status::OK)
        res.body.should contain("<span>My Custom Docs</span>")
        res.body.should contain("--vp-brand: #42b883")
        res.body.should contain(%(<meta name="x-site" content="override">))
      end
    end
  end
end
