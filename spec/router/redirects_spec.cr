require "../spec_helper"

describe Plombir::Router::Redirects do
  it "emits zero-JS HTML redirect pages from frontmatter and config without indexing them" do
    with_tempdir do |dir|
      Dir.mkdir_p(File.join(dir, "content", "docs"))
      Dir.mkdir_p(File.join(dir, "layouts"))
      File.write(File.join(dir, "layouts", "default.html"), "<head>{{ seo_head }}</head><main>{{ content }}</main>\n")
      File.write(File.join(dir, "content", "docs", "install.md"), "---\ntitle: Install\ndescription: Setup guide.\nredirect_from:\n  - /old-install\n  - /v1/setup/\n---\n\n# Install\n\nBody.\n")
      File.write(File.join(dir, "plombir.yml"), "site:\n  title: Docs\n  url: https://docs.example\nredirects:\n  /legacy/: /docs/install/\n  /repo/: https://example.org/repo\n")

      config = Plombir::Config.load(dir)
      context = Plombir::Build::Context.new(dir, site: config.site, redirects: config.redirects)
      result = Plombir::Build::Pipeline.run(context)

      result.pages.should eq(1)

      stub = File.read(File.join(dir, "dist", "old-install", "index.html"))
      stub.should contain(%(<meta name="robots" content="noindex">))
      stub.should contain(%(<link rel="canonical" href="https://docs.example/docs/install/">))
      stub.should contain(%(<meta http-equiv="refresh" content="0; url=/docs/install/">))
      stub.should contain(%(<a href="/docs/install/">/docs/install/</a>))

      File.exists?(File.join(dir, "dist", "v1", "setup", "index.html")).should be_true
      File.exists?(File.join(dir, "dist", "legacy", "index.html")).should be_true
      ext = File.read(File.join(dir, "dist", "repo", "index.html"))
      ext.should contain(%(content="0; url=https://example.org/repo"))

      # Excluded from sitemap and search index.
      sitemap = File.read(File.join(dir, "dist", "sitemap.xml"))
      sitemap.should_not contain("/old-install/")
      sitemap.should_not contain("/legacy/")
      search = File.read(File.join(dir, "dist", "search.json"))
      search.should_not contain("/old-install/")

      # Passes strict check cleanly (no missing-description SEO warnings on redirect stubs).
      issues = Plombir::Check::Runner.check(dir, config)
      issues.should be_empty
    end
  end

  it "fails on route collisions and self-redirects" do
    with_tempdir do |dir|
      Dir.mkdir_p(File.join(dir, "content"))
      Dir.mkdir_p(File.join(dir, "layouts"))
      File.write(File.join(dir, "layouts", "default.html"), "<main>{{ content }}</main>\n")
      File.write(File.join(dir, "content", "a.md"), "---\ntitle: A\nredirect_from: /b/\n---\n\n# A\n")
      File.write(File.join(dir, "content", "b.md"), "---\ntitle: B\n---\n\n# B\n")

      expect_raises(Plombir::Router::Conflict, "Duplicate route") do
        Plombir::Build::Pipeline.run(Plombir::Build::Context.new(dir))
      end
    end

    with_tempdir do |dir|
      Dir.mkdir_p(File.join(dir, "content"))
      Dir.mkdir_p(File.join(dir, "layouts"))
      File.write(File.join(dir, "layouts", "default.html"), "<main>{{ content }}</main>\n")
      File.write(File.join(dir, "content", "loop.md"), "---\ntitle: Loop\nredirect_from: /loop/\n---\n\n# Loop\n")

      expect_raises(Plombir::Router::InvalidRedirect, "redirects to itself") do
        Plombir::Build::Pipeline.run(Plombir::Build::Context.new(dir))
      end
    end
  end

  it "flags broken internal redirect targets via plombir check" do
    with_tempdir do |dir|
      Dir.mkdir_p(File.join(dir, "content"))
      Dir.mkdir_p(File.join(dir, "layouts"))
      File.write(File.join(dir, "layouts", "default.html"), "<head>{{ seo_head }}</head><main>{{ content }}</main>\n")
      File.write(File.join(dir, "content", "index.md"), "---\ntitle: Home\ndescription: Home.\n---\n\n# Home\n")
      File.write(File.join(dir, "plombir.yml"), "site:\n  url: https://docs.example\nredirects:\n  /old/: /missing-page/\n")

      issues = Plombir::Check::Runner.check(dir, Plombir::Config.load(dir))
      issues.any? { |issue| issue.section == "Links" && issue.error? && issue.message.includes?("/missing-page/") }.should be_true
    end
  end
end
