require "spec"
require "file_utils"
require "../src/plombir"

# Runs the block with an isolated temporary directory, removed afterwards.
def with_tempdir(& : String ->) : Nil
  dir = File.join(Dir.tempdir, "plombir-spec-#{Random::Secure.hex(8)}")
  Dir.mkdir_p(dir)
  begin
    yield dir
  ensure
    FileUtils.rm_rf(dir)
  end
end

# An OS-assigned free TCP port on loopback, for specs that bind servers.
def spec_free_port : Int32
  server = TCPServer.new("127.0.0.1", 0)
  port = server.local_address.as(Socket::IPAddress).port
  server.close
  port
end

# Boots a static file server for *root* on a free port, yielding the
# port. The server is closed afterwards; pass a reloader for dev-mode
# injection tests.
def with_static_server(root : String, reloader : Plombir::LiveReload::Reloader? = nil, & : Int32 ->) : Nil
  port = spec_free_port
  server = Plombir::Server::StaticServer.new(Plombir::Server::Config.new(root, "127.0.0.1", port), reloader)
  server.listen
  spawn { server.start }
  begin
    yield port
  ensure
    server.close
  end
end

# A tiny servable tree: index, nested index, stylesheet, 404 page.
def write_server_root(dir : String, with_404 : Bool = true) : String
  root = File.join(dir, "dist")
  Dir.mkdir_p(File.join(root, "posts"))
  File.write(File.join(root, "index.html"), "<h1>Home</h1>\n")
  File.write(File.join(root, "posts", "index.html"), "<h1>Posts</h1>\n")
  File.write(File.join(root, "style.css"), "body { color: red; }\n")
  File.write(File.join(root, "404.html"), "<h1>Missing</h1>\n") if with_404
  root
end

# Initializes a local Git repository at *repo_dir* with *files* committed
# on `main` (and optional *tag*), returning the commit SHA. Used by offline
# theme and external-template specs (`file://` clone URLs).
def create_spec_git_repo(repo_dir : String, files : Hash(String, String), tag : String? = nil) : String
  Dir.mkdir_p(repo_dir)
  files.each do |relative, content|
    path = File.join(repo_dir, relative)
    Dir.mkdir_p(File.dirname(path))
    File.write(path, content)
  end
  env = {
    "GIT_AUTHOR_NAME"     => "Spec",
    "GIT_AUTHOR_EMAIL"    => "spec@example.com",
    "GIT_COMMITTER_NAME"  => "Spec",
    "GIT_COMMITTER_EMAIL" => "spec@example.com",
  }
  Process.run("git", ["init", "-q", "-b", "main", repo_dir], env: env).success?.should be_true
  Process.run("git", ["-C", repo_dir, "add", "."], env: env).success?.should be_true
  Process.run("git", ["-C", repo_dir, "commit", "-q", "-m", "initial"], env: env).success?.should be_true
  if tag
    Process.run("git", ["-C", repo_dir, "tag", tag], env: env).success?.should be_true
  end
  stdout = IO::Memory.new
  Process.run("git", ["-C", repo_dir, "rev-parse", "HEAD"], env: env, output: stdout).success?.should be_true
  stdout.to_s.strip
end
