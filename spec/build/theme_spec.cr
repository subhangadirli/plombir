require "../spec_helper"

private def write_tree(root : String, files : Hash(String, String)) : String
  files.each do |relative, body|
    path = File.join(root, relative)
    Dir.mkdir_p(File.dirname(path))
    File.write(path, body)
  end
  root
end

describe "Themed builds, overrides, check, doctor, and remote_theme" do
  it "builds, checks strictly, and doctors a site using a local theme with site overrides and theme_config" do
    with_tempdir do |dir|
      write_tree(dir, {
        "plombir.yml" => <<-YAML,
          site:
            title: Demo Docs
            description: Docs powered by a layered theme.
            url: https://docs.example.com
          theme: vitepress
          theme_config:
            branding:
              site_title: Custom Brand
            appearance:
              default_mode: dark
          YAML
        "content/index.md" => "---\ntitle: Welcome\ndescription: Home page.\ntags: [guide]\n---\n\n# Welcome\n\nHello from themed site.\n",
        # Site overrides only the head hook partial, one component, one asset, and one public file.
        "layouts/head_custom.html" => %(<meta name="custom-hook" content="ok">),
        "components/Callout.html"  => %(<aside class="site-callout">{{ text }}</aside>),
        "assets/custom.css"        => ".brand { color: #3b82f6; }\n",
        "public/robots-extra.txt"  => "site-wins\n",
        # Theme under themes/vitepress/ supplies all primary layouts, assets, public files, and defaults.
        "themes/vitepress/theme.yml" => <<-YAML,
          name: vitepress
          version: 1.0.0
          description: VitePress-inspired docs theme
          config:
            branding:
              site_title: Default Brand
              logo: /assets/logo.svg
            appearance:
              default_mode: auto
            nav:
              - label: Home
                url: /
          YAML
        "themes/vitepress/layouts/default.html" => <<-HTML,
          <!DOCTYPE html>
          <html data-mode="{{ theme.appearance.default_mode }}">
          <head>
            {{ seo_head }}
            <link rel="stylesheet" href="/assets/theme.css">
            <link rel="stylesheet" href="/assets/custom.css">
            {% include "head_custom" %}
          </head>
          <body>
            <header>
              <img src="{{ theme.branding.logo | asset_url }}" alt="{{ theme.branding.site_title }}">
              <span>{{ theme.branding.site_title }}</span>
              <nav>{% for item in theme.nav %}<a href="{{ item.url }}">{{ item.label }}</a>{% end %}</nav>
            </header>
            <main>{{ content }}{% component "Callout" text="Layered!" %}</main>
          </body>
          </html>
          HTML
        "themes/vitepress/layouts/head_custom.html" => "",
        "themes/vitepress/layouts/tag.html"         => "---\nlayout: default\n---\n<h1>Tag: {{ taxonomy.name }} ({{ theme.branding.site_title }})</h1>",
        "themes/vitepress/components/Callout.html"  => %(<aside class="theme-callout">{{ text }}</aside>),
        "themes/vitepress/assets/theme.css"         => "body { margin: 0; }\n",
        "themes/vitepress/assets/logo.svg"          => "<svg></svg>",
        "themes/vitepress/public/robots-extra.txt"  => "theme-fallback\n",
        "themes/vitepress/public/theme-only.txt"    => "from-theme\n",
      })

      build_io, build_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Build.call(["--strict"], dir, build_io, build_err).should eq(0)
      build_err.to_s.should be_empty

      html = File.read(File.join(dir, "dist", "index.html"))
      html.should contain(%(data-mode="dark"))
      html.should contain("<span>Custom Brand</span>")
      html.should contain(%(<meta name="custom-hook" content="ok">))
      html.should contain(%(<aside class="site-callout">Layered!</aside>))
      html.should contain(%(<a href="/">Home</a>))
      logo_hash = Plombir::Assets::Fingerprint.hash8("<svg></svg>")
      html.should contain(%(src="/assets/logo.#{logo_hash}.svg"))

      # Theme-gated taxonomy page renders with merged theme.* vars.
      tag_html = File.read(File.join(dir, "dist", "tags", "guide", "index.html"))
      tag_html.should contain("Tag: guide (Custom Brand)")

      # Public layering: site wins on collision, theme-only files still ship.
      File.read(File.join(dir, "dist", "robots-extra.txt")).should eq("site-wins\n")
      File.read(File.join(dir, "dist", "theme-only.txt")).should eq("from-theme\n")

      # `plombir check --strict` passes cleanly with zero issues.
      check_io, check_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Check.call(["--strict"], dir, check_io, check_err).should eq(0)
      check_io.to_s.should contain("No problems found.")

      # `plombir doctor` passes even when local layouts/ has no default.html.
      report = Plombir::Doctor.check(dir, ports: [spec_free_port])
      report.ok?.should be_true
      report.results.find! { |r| r.name == "theme" }.detail.should eq("vitepress")
    end
  end

  it "passes doctor and check when a site has no local layouts/ directory at all" do
    with_tempdir do |dir|
      write_tree(dir, {
        "plombir.yml"                      => "site:\n  title: Minimal\n  url: https://example.com\ntheme: bare\n",
        "content/index.md"                 => "---\ntitle: Home\ndescription: Hi.\n---\n\n# Home\n\nBody.\n",
        "themes/bare/layouts/default.html" => "<!DOCTYPE html><html><head>{{ seo_head }}</head><body>{{ content }}</body></html>",
      })

      Plombir::CLI::Build.call(["--strict"], dir, IO::Memory.new, IO::Memory.new).should eq(0)
      Plombir::CLI::Check.call(["--strict"], dir, IO::Memory.new, IO::Memory.new).should eq(0)
      Plombir::Doctor.check(dir, ports: [spec_free_port]).ok?.should be_true
    end
  end

  it "auto-fetches remote_theme during build, caches it offline, and reports cache state in doctor" do
    with_tempdir do |dir|
      repo = File.join(dir, "vp-repo")
      create_spec_git_repo(repo, {
        "theme.yml"            => "name: vp-remote\nconfig:\n  badge: RemoteBadge\n",
        "layouts/default.html" => "<!DOCTYPE html><html><head>{{ seo_head }}</head><body><p>{{ theme.badge }}</p>{{ content }}</body></html>",
      }, tag: "v1.0.0")

      site = write_tree(File.join(dir, "site"), {
        "plombir.yml"      => "site:\n  title: Remote Site\n  url: https://example.com\nremote_theme: file://#{repo}@v1.0.0\n",
        "content/index.md" => "---\ntitle: Remote\ndescription: Remote desc.\n---\n\n# Remote\n\nHello.\n",
      })

      # Doctor before build stays offline and tells user how to fetch.
      pre_doctor = Plombir::Doctor.check(site, ports: [spec_free_port])
      pre_doctor.ok?.should be_false
      pre_doctor.results.find! { |r| r.name == "theme" }.finding.not_nil!.message.should contain("not cached yet")

      # First build fetches and caches under .plombir/themes/.
      Plombir::CLI::Build.call([] of String, site, IO::Memory.new, IO::Memory.new).should eq(0)
      File.read(File.join(site, "dist", "index.html")).should contain("<p>RemoteBadge</p>")

      # Delete upstream repo: cached build, check, and doctor all succeed offline!
      FileUtils.rm_rf(repo)
      Plombir::CLI::Build.call([] of String, site, IO::Memory.new, IO::Memory.new).should eq(0)
      Plombir::CLI::Check.call(["--strict"], site, IO::Memory.new, IO::Memory.new).should eq(0)
      Plombir::Doctor.check(site, ports: [spec_free_port]).ok?.should be_true
    end
  end

  it "performs a full incremental rebuild when theme files change" do
    with_tempdir do |dir|
      write_tree(dir, {
        "plombir.yml"                        => "theme: custom\n",
        "content/index.md"                   => "---\ntitle: Home\n---\n\n# Home\n",
        "themes/custom/theme.yml"            => "name: custom\nconfig:\n  banner: v1\n",
        "themes/custom/layouts/default.html" => "<main>{{ theme.banner }}:{{ content }}</main>",
      })
      config = Plombir::Config.load(dir)
      theme_dir = Plombir::Theme::Resolver.resolve(dir, config)
      context = Plombir::Build::Context.new(dir, theme_dir: theme_dir, theme_config: config.theme_config)
      rebuilder = Plombir::Build::Incremental::Rebuilder.new(context)
      rebuilder.full
      File.read(File.join(dir, "dist", "index.html")).should contain("v1:")

      # Edit theme.yml and trigger a Watcher::Kind::Theme event.
      File.write(File.join(dir, "themes", "custom", "theme.yml"), "name: custom\nconfig:\n  banner: v2\n")
      event = Plombir::Watcher::Event.new(Plombir::Watcher::Kind::Theme, "themes/custom/theme.yml", Plombir::Watcher::Change::Modified)
      report = rebuilder.rebuild([event])

      report.tier.should eq(Plombir::Build::Incremental::Tier::Full)
      report.reason.should eq("theme changed")
      File.read(File.join(dir, "dist", "index.html")).should contain("v2:")
    end
  end
end
