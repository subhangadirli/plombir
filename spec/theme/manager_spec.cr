require "../spec_helper"

describe Plombir::Theme::Manager do
  it "adds, lists, updates, and removes a git-backed theme offline" do
    with_tempdir do |dir|
      upstream = File.join(dir, "vitepress-theme")
      create_spec_git_repo(upstream, {
        "theme.yml"            => "name: vitepress\nversion: 1.0.0\ndescription: VitePress theme\n",
        "layouts/default.html" => "<main>v1:{{ content }}</main>",
      })

      site = File.join(dir, "site")
      Dir.mkdir_p(site)
      File.write(File.join(site, "plombir.yml"), "theme: vitepress\n")

      added = Plombir::Theme::Manager.add(site, "file://#{upstream}", "vitepress")
      added.name.should eq("vitepress")
      added.git.should be_true
      added.manifest.version.should eq("1.0.0")
      File.exists?(File.join(site, "themes", "vitepress", "layouts", "default.html")).should be_true

      # Duplicate add fails with a clear message.
      expect_raises(Plombir::Theme::Error, /already exists/) do
        Plombir::Theme::Manager.add(site, "file://#{upstream}", "vitepress")
      end

      listed = Plombir::Theme::Manager.list(site, Plombir::Config.load(site))
      listed.active_local.should eq("vitepress")
      listed.themes.size.should eq(1)
      listed.themes.first.active.should be_true
      listed.themes.first.git.should be_true

      # Upstream gets a new commit; update pulls it cleanly.
      File.write(File.join(upstream, "layouts", "default.html"), "<main>v2:{{ content }}</main>")
      env = {"GIT_AUTHOR_NAME" => "Spec", "GIT_AUTHOR_EMAIL" => "s@e.com", "GIT_COMMITTER_NAME" => "Spec", "GIT_COMMITTER_EMAIL" => "s@e.com"}
      Process.run("git", ["-C", upstream, "commit", "-q", "-am", "v2"], env: env).success?.should be_true

      updated = Plombir::Theme::Manager.update(site, Plombir::Config.load(site), "vitepress")
      updated.size.should eq(1)
      updated.first.status.should eq("updated")
      File.read(File.join(site, "themes", "vitepress", "layouts", "default.html")).should contain("v2:")

      # Second update reports already up to date.
      again = Plombir::Theme::Manager.update(site, Plombir::Config.load(site), "vitepress")
      again.first.status.should eq("already up to date")

      Plombir::Theme::Manager.remove(site, "vitepress")
      Dir.exists?(File.join(site, "themes", "vitepress")).should be_false
    end
  end

  it "adds local directory themes without .git or dist, and refreshes remote_theme caches" do
    with_tempdir do |dir|
      local_src = File.join(dir, "local-starter")
      Dir.mkdir_p(File.join(local_src, "layouts"))
      Dir.mkdir_p(File.join(local_src, "dist"))
      File.write(File.join(local_src, "layouts", "default.html"), "<p>{{ content }}</p>")
      File.write(File.join(local_src, "dist", "stale.html"), "ignore")

      remote_repo = File.join(dir, "remote-theme")
      create_spec_git_repo(remote_repo, {"layouts/default.html" => "<p>r1</p>"})

      site = File.join(dir, "site")
      Dir.mkdir_p(site)
      File.write(File.join(site, "plombir.yml"), "remote_theme: file://#{remote_repo}\n")

      added = Plombir::Theme::Manager.add(site, local_src)
      added.name.should eq("local-starter")
      added.git.should be_false
      File.exists?(File.join(site, "themes", "local-starter", "layouts", "default.html")).should be_true
      Dir.exists?(File.join(site, "themes", "local-starter", "dist")).should be_false

      # Updating all skips non-git local theme and refreshes remote_theme.
      entries = Plombir::Theme::Manager.update(site, Plombir::Config.load(site))
      entries.find! { |e| e.target == "themes/local-starter" }.status.should contain("skipped")
      entries.find! { |e| e.target.starts_with?("remote_theme") }.status.should eq("refreshed")

      # Explicit update of a non-git local theme fails with a clear hint.
      expect_raises(Plombir::Theme::Error, /not a Git repository/) do
        Plombir::Theme::Manager.update(site, Plombir::Config.load(site), "local-starter")
      end
    end
  end
end
