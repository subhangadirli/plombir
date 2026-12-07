require "../spec_helper"

describe Plombir::Theme::Resolver do
  it "returns nil when no theme or remote_theme is configured" do
    with_tempdir do |dir|
      Plombir::Theme::Resolver.resolve(dir, Plombir::Config::Config.new).should be_nil
    end
  end

  it "resolves local themes under themes/<name>/ and explicit relative paths" do
    with_tempdir do |dir|
      site = File.join(dir, "site")
      theme_dir = File.join(site, "themes", "vitepress")
      sibling = File.join(dir, "shared-theme")
      Dir.mkdir_p(theme_dir)
      Dir.mkdir_p(sibling)

      named_cfg = Plombir::Config.parse("theme: vitepress\n")
      Plombir::Theme::Resolver.resolve(site, named_cfg).should eq(theme_dir)

      path_cfg = Plombir::Config.parse("theme: ../shared-theme\n")
      Plombir::Theme::Resolver.resolve(site, path_cfg).should eq(sibling)
    end
  end

  it "raises a helpful error listing installed themes when a local theme is missing" do
    with_tempdir do |dir|
      Dir.mkdir_p(File.join(dir, "themes", "minimal"))
      cfg = Plombir::Config.parse("theme: missing\n")

      ex = expect_raises(Plombir::Theme::Error) do
        Plombir::Theme::Resolver.resolve(dir, cfg)
      end
      ex.message.to_s.should contain("✖ Theme not found")
      ex.message.to_s.should contain("minimal")
      ex.message.to_s.should contain("plombir theme add")
    end
  end

  it "fetches remote_theme into .plombir/themes/ and reuses the cache offline" do
    with_tempdir do |dir|
      repo = File.join(dir, "remote-vp")
      create_spec_git_repo(repo, {
        "theme.yml"            => "name: remote-vp\n",
        "layouts/default.html" => "<main>{{ content }}</main>\n",
      }, tag: "v1.0.0")

      site = File.join(dir, "site")
      Dir.mkdir_p(site)
      cfg = Plombir::Config.parse("remote_theme: file://#{repo}@v1.0.0\n")

      # Offline resolve before fetch returns nil.
      Plombir::Theme::Resolver.resolve(site, cfg, fetch_remote: false).should be_nil

      # Fetch populates .plombir/themes/<slug>/.
      resolved = Plombir::Theme::Resolver.resolve(site, cfg, fetch_remote: true)
      resolved.should_not be_nil
      File.exists?(File.join(resolved.not_nil!, "layouts", "default.html")).should be_true

      # Removing the upstream repo proves the second resolve uses cache offline.
      FileUtils.rm_rf(repo)
      cached = Plombir::Theme::Resolver.resolve(site, cfg, fetch_remote: true)
      cached.should eq(resolved)
    end
  end
end
