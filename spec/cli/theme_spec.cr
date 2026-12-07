require "../spec_helper"

describe Plombir::CLI::Theme do
  it "prints help with --help" do
    io = IO::Memory.new
    code = Plombir::CLI::Theme.call(["--help"], Dir.current, io, IO::Memory.new)
    code.should eq(0)
    io.to_s.should contain("plombir theme add")
  end

  it "adds, lists, updates, and removes themes via CLI" do
    with_tempdir do |dir|
      upstream = File.join(dir, "vp")
      create_spec_git_repo(upstream, {
        "theme.yml"            => "name: vp\nversion: 0.2.0\ndescription: Fast docs theme\n",
        "layouts/default.html" => "<main>{{ content }}</main>",
      })
      site = File.join(dir, "site")
      Dir.mkdir_p(site)
      File.write(File.join(site, "plombir.yml"), "theme: vp\n")

      add_io, add_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Theme.call(["add", "file://#{upstream}"], site, add_io, add_err).should eq(0)
      add_err.to_s.should be_empty
      add_io.to_s.should contain("✓ Added theme \"vp\"")
      add_io.to_s.should contain("theme: vp")

      list_io, list_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Theme.call(["list"], site, list_io, list_err).should eq(0)
      list_io.to_s.should contain("Active theme: vp")
      list_io.to_s.should contain("* vp (v0.2.0, git) — Fast docs theme")

      upd_io, upd_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Theme.call(["update"], site, upd_io, upd_err).should eq(0)
      upd_io.to_s.should contain("✓ themes/vp: already up to date")

      rm_io, rm_err = IO::Memory.new, IO::Memory.new
      Plombir::CLI::Theme.call(["remove", "vp"], site, rm_io, rm_err).should eq(0)
      rm_io.to_s.should contain("✓ Removed themes/vp/")
      rm_err.to_s.should contain("still sets theme: \"vp\"")
    end
  end

  it "returns exit code 2 for unknown subcommands and missing args" do
    with_tempdir do |dir|
      err = IO::Memory.new
      Plombir::CLI::Theme.call(["bogus"], dir, IO::Memory.new, err).should eq(2)
      err.to_s.should contain("Unknown theme subcommand")

      err2 = IO::Memory.new
      Plombir::CLI::Theme.call(["add"], dir, IO::Memory.new, err2).should eq(2)
      err2.to_s.should contain("Missing theme source")

      err3 = IO::Memory.new
      Plombir::CLI::Theme.call(["remove"], dir, IO::Memory.new, err3).should eq(2)
      err3.to_s.should contain("Missing theme name")
    end
  end
end
