require "../spec_helper"

describe Plombir::Theme::Manifest do
  it "loads metadata and default config from theme.yml" do
    with_tempdir do |dir|
      File.write(File.join(dir, "theme.yml"), <<-YAML)
      name: vitepress
      version: 1.0.0
      description: Modern docs theme
      author: Plombir
      license: MPL-2.0
      config:
        branding:
          site_title: Default Docs
          logo: /assets/logo.svg
        appearance:
          toggle: true
        nav:
          - label: Guide
            url: /docs/
      YAML

      manifest = Plombir::Theme::Manifest.load(dir)
      manifest.name.should eq("vitepress")
      manifest.version.should eq("1.0.0")
      manifest.description.should eq("Modern docs theme")
      manifest.author.should eq("Plombir")
      manifest.license.should eq("MPL-2.0")
      manifest.config.empty?.should be_false
    end
  end

  it "returns an empty manifest when theme.yml is absent" do
    with_tempdir do |dir|
      manifest = Plombir::Theme::Manifest.load(dir)
      manifest.name.should eq(File.basename(dir))
      manifest.config.should be_empty
    end
  end

  it "deep-merges plombir.yml theme_config over theme.yml defaults into theme.* vars" do
    with_tempdir do |dir|
      File.write(File.join(dir, "theme.yml"), <<-YAML)
      name: vitepress
      config:
        branding:
          site_title: Default Docs
          logo: /assets/default.svg
        appearance:
          toggle: true
        tags:
          - a
          - b
        nav:
          - label: Guide
            url: /docs/
      YAML

      user_cfg = YAML.parse(<<-YAML).as_h
      branding:
        site_title: My Project
      appearance:
        toggle: false
      extra:
        accent: "#3b82f6"
      YAML

      vars = Plombir::Theme::Manifest.load_vars(dir, user_cfg)
      vars["theme.branding.site_title"].should eq("My Project")
      vars["theme.branding.logo"].should eq("/assets/default.svg")
      vars["theme.appearance.toggle"].should eq(false)
      vars["theme.extra.accent"].should eq("#3b82f6")
      vars["theme.tags"].should eq(["a", "b"])
      vars["theme.nav"].should eq([{"label" => "Guide", "url" => "/docs/"}])
    end
  end

  it "exposes theme_config vars even when no theme directory is active" do
    user_cfg = YAML.parse("branding:\n  title: Solo\n").as_h
    vars = Plombir::Theme::Manifest.load_vars(nil, user_cfg)
    vars["theme.branding.title"].should eq("Solo")
  end

  it "raises a formatted Theme::Error on invalid theme.yml" do
    with_tempdir do |dir|
      File.write(File.join(dir, "theme.yml"), "just-a-string\n")
      expect_raises(Plombir::Theme::Error, /must be a YAML mapping/) do
        Plombir::Theme::Manifest.load(dir)
      end

      File.write(File.join(dir, "theme.yml"), "config: nope\n")
      expect_raises(Plombir::Theme::Error, /`config` must be a YAML mapping/) do
        Plombir::Theme::Manifest.load(dir)
      end
    end
  end
end
