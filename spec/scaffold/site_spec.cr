require "../spec_helper"

describe Plombir::Scaffold::Site do
  it "creates the minimal site structure" do
    with_tempdir do |dir|
      root = Plombir::Scaffold::Site.new("my-site", dir).create

      expected = %w[
        content/index.md
        content/posts/hello-world.md
        content/pages/about.md
        content/search.md
        layouts/default.html
        layouts/post.html
        layouts/search.html
        components/.gitkeep
        assets/images/.gitkeep
        public/assets/style.css
        public/.gitkeep
        plombir.yml
        .gitignore
      ]

      expected.each do |relative|
        File.exists?(File.join(root, relative)).should be_true
      end
    end
  end

  it "renders the site name into content and config" do
    with_tempdir do |dir|
      root = Plombir::Scaffold::Site.new("my-site", dir).create

      File.read(File.join(root, "content/index.md")).should contain("my-site")
      File.read(File.join(root, "plombir.yml")).should contain("title: my-site")
    end
  end

  it "refuses to overwrite an existing directory" do
    with_tempdir do |dir|
      Dir.mkdir(File.join(dir, "my-site"))

      expect_raises(Plombir::Scaffold::Site::Error, /already exists/) do
        Plombir::Scaffold::Site.new("my-site", dir).create
      end
    end
  end

  it "rejects blank names and parent traversal" do
    with_tempdir do |dir|
      expect_raises(Plombir::Scaffold::Site::Error, /blank/) do
        Plombir::Scaffold::Site.new("  ", dir).create
      end

      expect_raises(Plombir::Scaffold::Site::Error, /\.\./) do
        Plombir::Scaffold::Site.new("a/../b", dir).create
      end
    end
  end

  it "accepts nested and absolute paths, rendering the base name" do
    with_tempdir do |dir|
      root = Plombir::Scaffold::Site.new("nested/site", dir).create
      File.read(File.join(root, "content/index.md")).should contain("site")
      File.read(File.join(root, "plombir.yml")).should contain("title: site")

      absolute = File.join(dir, "elsewhere", "demo")
      root = Plombir::Scaffold::Site.new(absolute, dir).create
      root.should eq(absolute)
      File.read(File.join(root, "plombir.yml")).should contain("title: demo")
    end
  end

  it "generates index links that match the router's pretty URLs" do
    with_tempdir do |dir|
      root = Plombir::Scaffold::Site.new("my-site", dir).create
      index = File.read(File.join(root, "content/index.md"))

      index.should contain("/pages/about/")
      index.should contain("/posts/hello-world/")
      index.should contain("/search/")
    end
  end

  it "scaffolds post.html as a child of the default layout, not a copy" do
    with_tempdir do |dir|
      root = Plombir::Scaffold::Site.new("my-site", dir).create
      post = File.read(File.join(root, "layouts/post.html"))

      post.should contain("layout: default")
      post.should contain("<article>")
      post.should_not contain("<!DOCTYPE html>")
    end
  end

  it "creates a complete docs site with template: docs" do
    with_tempdir do |dir|
      root = Plombir::Scaffold::Site.new("my-docs", dir, "docs").create

      expected = %w[
        plombir.yml
        _data/sidebar.yml
        content/index.md
        content/docs/quick-start.md
        content/docs/installation.md
        content/docs/configuration.md
        content/docs/architecture.md
        content/search.md
        content/404.md
        layouts/default.html
        layouts/home.html
        layouts/doc.html
        layouts/search.html
        assets/docs.css
        assets/docs.js
      ]
      expected.each do |relative|
        File.exists?(File.join(root, relative)).should be_true
      end
      File.read(File.join(root, "plombir.yml")).should contain("title: my-docs")
      File.read(File.join(root, "plombir.yml")).should contain("sort: order")
    end
  end

  it "rejects unknown template names" do
    with_tempdir do |dir|
      expect_raises(Plombir::Scaffold::Site::Error, /Unknown template/) do
        Plombir::Scaffold::Site.new("my-site", dir, "bogus").create
      end
    end
  end

  it "scaffolds from a local template directory skipping .git and dist" do
    with_tempdir do |dir|
      starter = File.join(dir, "custom-starter")
      Dir.mkdir_p(File.join(starter, "content"))
      Dir.mkdir_p(File.join(starter, "layouts"))
      Dir.mkdir_p(File.join(starter, "dist"))
      File.write(File.join(starter, "content", "index.md"), "# From Local Starter\n")
      File.write(File.join(starter, "layouts", "default.html"), "<main>{{ content }}</main>")
      File.write(File.join(starter, "dist", "stale.html"), "nope")

      root = Plombir::Scaffold::Site.new("my-site", dir, "./custom-starter").create
      File.read(File.join(root, "content", "index.md")).should contain("From Local Starter")
      Dir.exists?(File.join(root, "dist")).should be_false
    end
  end

  it "scaffolds from a remote Git template repository with @ref and strips .git" do
    with_tempdir do |dir|
      repo = File.join(dir, "starter-repo")
      create_spec_git_repo(repo, {
        "plombir.yml"          => "site:\n  title: Starter\n",
        "content/index.md"     => "# Hello from Git Template\n",
        "layouts/default.html" => "<main>{{ content }}</main>",
      }, tag: "v1.0.0")

      root = Plombir::Scaffold::Site.new("from-git", dir, "file://#{repo}@v1.0.0").create
      File.read(File.join(root, "content", "index.md")).should contain("Hello from Git Template")
      Dir.exists?(File.join(root, ".git")).should be_false
    end
  end
end
