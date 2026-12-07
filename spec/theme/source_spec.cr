require "../spec_helper"

describe Plombir::Theme::Source do
  describe ".parse_remote" do
    it "parses GitHub shorthand with and without @ref" do
      plain = Plombir::Theme::Source.parse_remote("crmne/vitepress-theme")
      plain.url.should eq("https://github.com/crmne/vitepress-theme.git")
      plain.ref.should be_nil
      plain.name.should eq("vitepress-theme")
      plain.cache_slug.should start_with("vitepress-theme-")

      tagged = Plombir::Theme::Source.parse_remote("crmne/vitepress-theme@v1.2.0")
      tagged.url.should eq("https://github.com/crmne/vitepress-theme.git")
      tagged.ref.should eq("v1.2.0")
      tagged.name.should eq("vitepress-theme")
      tagged.cache_slug.should_not eq(plain.cache_slug)

      branch = Plombir::Theme::Source.parse_remote("owner/repo@feature/docs")
      branch.ref.should eq("feature/docs")
    end

    it "parses explicit HTTPS, SSH, and file:// URLs with optional @ref" do
      https = Plombir::Theme::Source.parse_remote("https://example.com/org/my-theme.git@main")
      https.url.should eq("https://example.com/org/my-theme.git")
      https.ref.should eq("main")
      https.name.should eq("my-theme")

      ssh = Plombir::Theme::Source.parse_remote("git@github.com:org/my-theme.git")
      ssh.url.should eq("git@github.com:org/my-theme.git")
      ssh.ref.should be_nil
      ssh.name.should eq("my-theme")

      ssh_ref = Plombir::Theme::Source.parse_remote("git@github.com:org/my-theme.git@v2")
      ssh_ref.url.should eq("git@github.com:org/my-theme.git")
      ssh_ref.ref.should eq("v2")

      file_url = Plombir::Theme::Source.parse_remote("file:///tmp/demo-theme@v1")
      file_url.url.should eq("file:///tmp/demo-theme")
      file_url.ref.should eq("v1")
      file_url.name.should eq("demo-theme")
    end

    it "rejects blank, flag-like, whitespace, or malformed sources" do
      expect_raises(Plombir::Theme::Error, /must not be blank/) do
        Plombir::Theme::Source.parse_remote("  ")
      end
      expect_raises(Plombir::Theme::Error, /cannot start with `-`/) do
        Plombir::Theme::Source.parse_remote("--upload-pack=evil")
      end
      expect_raises(Plombir::Theme::Error, /Invalid theme ref/) do
        Plombir::Theme::Source.parse_remote("owner/repo@--bad")
      end
      expect_raises(Plombir::Theme::Error, /Invalid theme ref/) do
        Plombir::Theme::Source.parse_remote("owner/repo@")
      end
      expect_raises(Plombir::Theme::Error, /Invalid theme source/) do
        Plombir::Theme::Source.parse_remote("just-a-word")
      end
    end
  end

  describe ".external_template?" do
    it "recognizes local paths, Git URLs, and owner/repo while leaving bare names false" do
      with_tempdir do |dir|
        Dir.mkdir(File.join(dir, "existing-starter"))
        Plombir::Theme::Source.external_template?("./starter", dir).should be_true
        Plombir::Theme::Source.external_template?("../starter", dir).should be_true
        Plombir::Theme::Source.external_template?("/tmp/starter", dir).should be_true
        Plombir::Theme::Source.external_template?("existing-starter", dir).should be_true
        Plombir::Theme::Source.external_template?("owner/repo", dir).should be_true
        Plombir::Theme::Source.external_template?("https://github.com/owner/repo.git", dir).should be_true
        Plombir::Theme::Source.external_template?("nope", dir).should be_false
      end
    end
  end

  describe ".git_clone" do
    it "clones local file:// repos by default branch, tag, and commit SHA" do
      with_tempdir do |dir|
        repo = File.join(dir, "upstream-theme")
        sha1 = create_spec_git_repo(repo, {"theme.yml" => "name: v1\n"}, tag: "v1.0.0")

        # Add a second commit on main so v1.0.0 and sha1 differ from HEAD.
        File.write(File.join(repo, "theme.yml"), "name: v2\n")
        env = {"GIT_AUTHOR_NAME" => "Spec", "GIT_AUTHOR_EMAIL" => "s@e.com", "GIT_COMMITTER_NAME" => "Spec", "GIT_COMMITTER_EMAIL" => "s@e.com"}
        Process.run("git", ["-C", repo, "commit", "-q", "-am", "v2"], env: env).success?.should be_true

        latest = File.join(dir, "clone-latest")
        Plombir::Theme::Source.git_clone("file://#{repo}", latest)
        File.read(File.join(latest, "theme.yml")).should contain("v2")

        by_tag = File.join(dir, "clone-tag")
        Plombir::Theme::Source.git_clone("file://#{repo}", by_tag, "v1.0.0")
        File.read(File.join(by_tag, "theme.yml")).should contain("v1")

        by_sha = File.join(dir, "clone-sha")
        Plombir::Theme::Source.git_clone("file://#{repo}", by_sha, sha1)
        File.read(File.join(by_sha, "theme.yml")).should contain("v1")
      end
    end
  end
end
