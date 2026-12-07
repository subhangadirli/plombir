require "digest/sha256"
require "file_utils"

module Plombir
  module Theme
    # Parses remote theme/template specifications (`owner/repo`,
    # `owner/repo@ref`, or Git URLs with optional `@ref`), distinguishes
    # local paths from remote specs, and wraps `git` safely without shell
    # interpolation.
    module Source
      # Parsed remote Git source with normalized clone URL, optional ref
      # (branch, tag, or commit), default theme directory name, and a
      # deterministic cache slug.
      struct RemoteSpec
        getter raw : String
        getter url : String
        getter ref : String?
        getter name : String
        getter cache_slug : String

        def initialize(@raw : String, @url : String, @ref : String?, @name : String, @cache_slug : String)
        end
      end

      # GitHub shorthand: `owner/repo` (two safe path segments).
      GITHUB_SHORTHAND = /\A([A-Za-z0-9_.-]+)\/([A-Za-z0-9_.-]+)\z/

      # Explicit Git URL schemes accepted for remote themes and templates.
      URL_PREFIXES = {"https://", "http://", "git@", "ssh://", "file://"}

      # Environment passed to every `git` subprocess so missing credentials
      # or unreachable hosts fail immediately instead of hanging on a prompt.
      GIT_ENV = {"GIT_TERMINAL_PROMPT" => "0"}

      # Parses a remote theme/template *spec* into a `RemoteSpec`.
      #
      # ```
      # spec = Plombir::Theme::Source.parse_remote("owner/vitepress-theme@v1.0.0")
      # spec.url  # => "https://github.com/owner/vitepress-theme.git"
      # spec.ref  # => "v1.0.0"
      # spec.name # => "vitepress-theme"
      # ```
      def self.parse_remote(spec : String) : RemoteSpec
        trimmed = spec.strip
        if trimmed.empty?
          raise Error.new("✖ Invalid theme source\n\nTheme source must not be blank.\n\nExample:\n  remote_theme: owner/repo@v1.0.0")
        end
        if trimmed.starts_with?("-") || trimmed.matches?(/[\s\x00-\x1f]/)
          raise Error.new("✖ Invalid theme source\n\n#{trimmed.inspect}\n\nTheme sources cannot start with `-` or contain whitespace.\n\nExample:\n  owner/repo\n  https://github.com/owner/repo.git")
        end

        base, ref = split_ref(trimmed)
        if ref
          if ref.empty? || ref.starts_with?("-") || ref.matches?(/[\s\x00-\x1f]/)
            raise Error.new("✖ Invalid theme ref\n\n#{trimmed.inspect}\n\nExpected a valid branch, tag, or commit after `@`.\n\nExample:\n  owner/repo@v1.0.0")
          end
        end

        url, name = normalize_url(base, trimmed)
        slug_base = Router.slugify(name)
        slug_base = "theme" if slug_base.empty?
        digest = Digest::SHA256.hexdigest("#{url}@#{ref || ""}")[0, 8]
        RemoteSpec.new(trimmed, url, ref, name, "#{slug_base}-#{digest}")
      end

      # Returns true when *spec* looks like a remote Git URL or GitHub
      # `owner/repo[@ref]` shorthand.
      def self.remote_spec?(spec : String) : Bool
        trimmed = spec.strip
        return false if trimmed.empty? || trimmed.starts_with?("-") || trimmed.matches?(/[\s\x00-\x1f]/)
        base, _ = split_ref(trimmed)
        return true if URL_PREFIXES.any? { |prefix| base.starts_with?(prefix) }
        return true if base.ends_with?(".git") && base.includes?("/")
        !!(base =~ GITHUB_SHORTHAND)
      end

      # Returns true when *spec* is an explicit local path (`./`, `../`,
      # `/`, `~/`) or points to an existing directory under *base_dir*.
      def self.local_path?(spec : String, base_dir : String = Dir.current) : Bool
        trimmed = spec.strip
        return false if trimmed.empty?
        return false if URL_PREFIXES.any? { |prefix| trimmed.starts_with?(prefix) }
        return true if trimmed.starts_with?("./") || trimmed.starts_with?("../") || trimmed.starts_with?("/") || trimmed.starts_with?("~/")
        Dir.exists?(File.expand_path(trimmed, base_dir))
      end

      # Returns true when *spec* should be treated as an external template
      # source (local path, Git URL, or `owner/repo[@ref]`) rather than a
      # built-in template name.
      def self.external_template?(spec : String, base_dir : String = Dir.current) : Bool
        local_path?(spec, base_dir) || remote_spec?(spec)
      end

      # Validates that *name* is a plain directory name safe to place under
      # `themes/<name>/` (no path separators, dots, or leading dashes).
      def self.validate_theme_name!(name : String) : String
        trimmed = name.strip
        if trimmed.empty? || trimmed == "." || trimmed == ".." || trimmed.includes?("/") || trimmed.includes?("\\") || trimmed.starts_with?("-")
          raise Error.new("✖ Invalid theme name\n\n#{name.inspect}\n\nUse a plain directory name like `vitepress` (no `/`, `..`, or leading `-`).")
        end
        trimmed
      end

      # Clones *url* into *destination*, optionally checking out *ref*
      # (branch, tag, or commit SHA). Cleans up *destination* on failure.
      def self.git_clone(url : String, destination : String, ref : String? = nil) : Nil
        if url.starts_with?("-") || (ref && ref.starts_with?("-"))
          raise Error.new("✖ Invalid Git arguments\n\nRefusing leading `-` in repository URL or ref.")
        end

        Dir.mkdir_p(File.dirname(destination))
        if ref
          ok, err = run_git(["clone", "--depth", "1", "--branch", ref, "--", url, destination])
          return if ok

          # `--branch` only accepts branches and tags; fall back to full
          # clone + checkout so pinned commit SHAs work cleanly too.
          FileUtils.rm_rf(destination)
          ok, clone_err = run_git(["clone", "--", url, destination])
          unless ok
            FileUtils.rm_rf(destination)
            raise Error.new(git_error("Could not fetch theme", url, clone_err.empty? ? err : clone_err))
          end
          ok, checkout_err = run_git(["-C", destination, "checkout", "--quiet", ref])
          unless ok
            FileUtils.rm_rf(destination)
            raise Error.new(git_error("Could not checkout ref #{ref.inspect}", url, checkout_err))
          end
        else
          ok, err = run_git(["clone", "--depth", "1", "--", url, destination])
          unless ok
            FileUtils.rm_rf(destination)
            raise Error.new(git_error("Could not fetch theme", url, err))
          end
        end
      end

      # Updates a Git-backed theme directory with `git pull --ff-only`.
      def self.git_pull(directory : String) : String
        ok, err, stdout = run_git_capture(["-C", directory, "pull", "--ff-only"])
        unless ok
          raise Error.new(git_error("Could not update theme", directory, err))
        end
        stdout.strip
      end

      # Copies *source* recursively into *destination*, skipping top-level
      # or nested directory names listed in *skip* (such as `.git`, `dist`,
      # `.plombir`).
      def self.copy_directory(source : String, destination : String, skip : Set(String) = Set(String).new) : Nil
        Dir.mkdir_p(destination)
        Dir.each_child(source) do |entry|
          next if skip.includes?(entry)
          from = File.join(source, entry)
          to = File.join(destination, entry)
          if File.directory?(from) && !File.symlink?(from)
            copy_directory(from, to, skip)
          elsif File.file?(from)
            FileUtils.cp(from, to)
          end
        end
      end

      # Splits an optional `@ref` suffix without confusing userinfo `@` in
      # `git@host:owner/repo.git` or `https://user@host/owner/repo.git`.
      private def self.split_ref(spec : String) : Tuple(String, String?)
        search_from = if spec.starts_with?("file://")
                        last_slash = spec.rindex('/')
                        last_slash ? last_slash + 1 : 0
                      elsif scheme = spec.index("://")
                        first_slash = spec.index('/', scheme + 3)
                        first_slash ? first_slash + 1 : spec.size
                      elsif spec.starts_with?("git@")
                        colon = spec.index(':')
                        colon ? colon + 1 : spec.size
                      else
                        0
                      end

        if at = spec.index('@', search_from)
          {spec[0...at], spec[(at + 1)..]}
        else
          {spec, nil}
        end
      end

      private def self.normalize_url(base : String, raw : String) : Tuple(String, String)
        if URL_PREFIXES.any? { |prefix| base.starts_with?(prefix) }
          name = derive_name_from_url(base, raw)
          return {base, name}
        end

        if match = base.match(GITHUB_SHORTHAND)
          owner = match[1]
          repo = match[2]
          if owner == "." || owner == ".." || repo == "." || repo == ".."
            raise Error.new("✖ Invalid theme source\n\n#{raw.inspect}\n\nOwner and repository names cannot be `.` or `..`.")
          end
          clean_repo = repo.rchop(".git")
          url = repo.ends_with?(".git") ? "https://github.com/#{owner}/#{repo}" : "https://github.com/#{owner}/#{repo}.git"
          return {url, validate_theme_name!(clean_repo)}
        end

        raise Error.new("✖ Invalid theme source\n\n#{raw.inspect}\n\nExpected `owner/repo`, `owner/repo@ref`, or a Git URL (`https://...`, `git@...`, `file://...`).")
      end

      private def self.derive_name_from_url(url : String, raw : String) : String
        cleaned = url.rstrip("/")
        leaf = cleaned.split(/[\/:]/).last?.try(&.rchop(".git")) || ""
        validate_theme_name!(leaf)
      rescue Error
        raise Error.new("✖ Invalid theme source\n\n#{raw.inspect}\n\nCould not derive a theme name from the repository URL.")
      end

      private def self.run_git(args : Array(String)) : Tuple(Bool, String)
        ok, err, _ = run_git_capture(args)
        {ok, err}
      end

      private def self.run_git_capture(args : Array(String)) : Tuple(Bool, String, String)
        stdout = IO::Memory.new
        stderr = IO::Memory.new
        status = Process.run("git", args, env: GIT_ENV, output: stdout, error: stderr)
        {status.success?, stderr.to_s.strip, stdout.to_s}
      rescue ex : File::NotFoundError | IO::Error
        {false, "git executable not found (#{ex.message}). Install Git to fetch remote themes.", ""}
      end

      private def self.git_error(title : String, target : String, detail : String) : String
        String.build do |io|
          io << "✖ " << title << "\n\n"
          io << target << "\n\n"
          io << detail << "\n\n" unless detail.empty?
          io << "Check the repository URL, ref, network connectivity, and that `git` is installed."
        end
      end
    end
  end
end
