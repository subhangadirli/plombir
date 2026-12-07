require "../spec_helper"

describe Plombir::Assets::Pipeline do
  it "fingerprints assets and writes the manifest" do
    with_tempdir do |dir|
      root = write_assets(dir, {"assets/style.css" => "body { color: red; }\n"})
      output = File.join(root, "dist")

      result = Plombir::Assets::Pipeline.run(root, output)

      hash = Plombir::Assets::Fingerprint.hash8("body { color: red; }\n")
      result.files.should eq({"style.css" => "assets/style.#{hash}.css"})
      result.warnings.should be_empty
      File.read(File.join(output, "assets", "style.#{hash}.css")).should eq("body { color: red; }\n")
      Plombir::Assets::Manifest.read(output).should eq(result.files)
    end
  end

  it "changes the filename when one byte changes" do
    with_tempdir do |dir|
      root = write_assets(dir, {"assets/style.css" => "body {}\n"})
      output = File.join(root, "dist")
      before = Plombir::Assets::Pipeline.run(root, output).files["style.css"]

      File.write(File.join(root, "assets", "style.css"), "body {}\n ")
      after = Plombir::Assets::Pipeline.run(root, output).files["style.css"]

      after.should_not eq(before)
    end
  end

  it "preserves subdirectories" do
    with_tempdir do |dir|
      root = write_assets(dir, {"assets/fonts/brand.woff2" => "fake-font-bytes"})
      output = File.join(root, "dist")

      result = Plombir::Assets::Pipeline.run(root, output)

      hash = Plombir::Assets::Fingerprint.hash8("fake-font-bytes")
      result.files.should eq({"fonts/brand.woff2" => "assets/fonts/brand.#{hash}.woff2"})
      File.exists?(File.join(output, "assets", "fonts", "brand.#{hash}.woff2")).should be_true
    end
  end

  it "does nothing without an assets directory" do
    with_tempdir do |dir|
      output = File.join(dir, "dist")

      result = Plombir::Assets::Pipeline.run(dir, output)

      result.files.should be_empty
      result.warnings.should be_empty
      Dir.exists?(output).should be_false
    end
  end

  it "skips dotfiles such as .gitkeep" do
    with_tempdir do |dir|
      root = write_assets(dir, {"assets/images/.gitkeep" => ""})
      output = File.join(root, "dist")

      result = Plombir::Assets::Pipeline.run(root, output)

      result.files.should be_empty
      Dir.exists?(output).should be_false
    end
  end

  it "warns when public/ shadows a fingerprinted asset" do
    with_tempdir do |dir|
      css = "body {}\n"
      hash = Plombir::Assets::Fingerprint.hash8(css)
      root = write_assets(dir, {
        "assets/style.css"                => css,
        "public/assets/style.#{hash}.css" => "other\n",
      })

      result = Plombir::Assets::Pipeline.run(root, File.join(root, "dist"))

      result.warnings.size.should eq(1)
      result.warnings.first.should contain("public/assets/style.#{hash}.css")
      result.warnings.first.should contain("public/ wins")
    end
  end

  it "rewrites url(/assets/...) inside fingerprinted CSS and busts CSS hash when referenced asset changes" do
    with_tempdir do |dir|
      root = write_assets(dir, {
        "assets/fonts/brand.woff2" => "font-v1",
        "assets/style.css"         => %(@font-face { src: url("/assets/fonts/brand.woff2"); }\n),
      })
      output = File.join(root, "dist")

      first = Plombir::Assets::Pipeline.run(root, output)
      font_hash_1 = Plombir::Assets::Fingerprint.hash8("font-v1")
      css_body_1 = File.read(File.join(output, first.files["style.css"]))
      css_body_1.should contain(%(url("/assets/fonts/brand.#{font_hash_1}.woff2")))

      File.write(File.join(root, "assets/fonts/brand.woff2"), "font-v2")
      second = Plombir::Assets::Pipeline.run(root, output)
      second.files["style.css"].should_not eq(first.files["style.css"])
      font_hash_2 = Plombir::Assets::Fingerprint.hash8("font-v2")
      File.read(File.join(output, second.files["style.css"])).should contain(%(url("/assets/fonts/brand.#{font_hash_2}.woff2")))
    end
  end

  it "layers theme assets under site assets with site overrides and cross-layer CSS url() rewriting" do
    with_tempdir do |dir|
      theme = write_assets(File.join(dir, "theme"), {
        "assets/fonts/inter.woff2" => "theme-font",
        "assets/theme.css"         => %(@font-face { src: url("/assets/fonts/inter.woff2"); }\n),
        "assets/override.css"      => "body { color: gray; }\n",
      })
      site = write_assets(File.join(dir, "site"), {
        "assets/override.css" => %(@font-face { src: url("/assets/fonts/inter.woff2"); } body { color: blue; }\n),
      })
      output = File.join(site, "dist")

      result = Plombir::Assets::Pipeline.run(site, output, theme)
      font_hash = Plombir::Assets::Fingerprint.hash8("theme-font")

      result.files.has_key?("fonts/inter.woff2").should be_true
      result.files.has_key?("theme.css").should be_true
      result.files.has_key?("override.css").should be_true

      override_css = File.read(File.join(output, result.files["override.css"]))
      override_css.should contain("color: blue")
      override_css.should_not contain("color: gray")
      override_css.should contain(%(url("/assets/fonts/inter.#{font_hash}.woff2")))
    end
  end
end

private def write_assets(root : String, files : Hash(String, String)) : String
  files.each do |relative, body|
    path = File.join(root, relative)
    Dir.mkdir_p(File.dirname(path))
    File.write(path, body)
  end
  root
end
