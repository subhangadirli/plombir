require "file_utils"
require "random/secure"

module Plombir
  module Theme
    # Resolves the active `theme:` or `remote_theme:` from `plombir.yml` to
    # an absolute directory path on disk (ADR-022).
    #
    # Local themes resolve under `<root>/themes/<name>/` (or relative to
    # *root* when the value contains `/`). Remote themes cache under
    # `<root>/.plombir/themes/<slug>/` so subsequent builds stay offline.
    module Resolver
      THEMES_DIR = "themes"
      CACHE_DIR  = File.join(".plombir", "themes")

      # Resolves the active theme directory for *config* in *root*, or
      # returns `nil` when neither `theme` nor `remote_theme` is configured.
      #
      # When *fetch_remote* is `false` (used by `plombir doctor`), an
      # uncached `remote_theme` returns `nil` without touching the network.
      def self.resolve(root : String, config : Config::Config, fetch_remote : Bool = true) : String?
        if local = config.theme
          return resolve_local(root, local)
        end

        if remote = config.remote_theme
          return resolve_remote(root, remote, fetch_remote)
        end

        nil
      end

      # Lists installed local theme names under `<root>/themes/`, sorted.
      def self.installed_names(root : String) : Array(String)
        dir = File.join(root, THEMES_DIR)
        return [] of String unless Dir.exists?(dir)
        Dir.children(dir).select do |child|
          !child.starts_with?(".") && Dir.exists?(File.join(dir, child))
        end.sort
      end

      # Returns the deterministic cache path for *remote_spec* under *root*.
      def self.remote_cache_path(root : String, remote_spec : String) : String
        parsed = Source.parse_remote(remote_spec)
        File.join(root, CACHE_DIR, parsed.cache_slug)
      end

      # Fetches *remote_spec* into its cache path atomically, replacing any
      # previous cached checkout when *force* is true.
      def self.fetch_remote(root : String, remote_spec : String, force : Bool = false) : String
        parsed = Source.parse_remote(remote_spec)
        cache_root = File.join(root, CACHE_DIR)
        destination = File.join(cache_root, parsed.cache_slug)
        return destination if !force && Dir.exists?(destination)

        Dir.mkdir_p(cache_root)
        staging = File.join(cache_root, ".tmp-#{Random::Secure.hex(6)}")
        begin
          Source.git_clone(parsed.url, staging, parsed.ref)
          FileUtils.rm_rf(destination) if Dir.exists?(destination)
          File.rename(staging, destination)
          destination
        ensure
          FileUtils.rm_rf(staging) if Dir.exists?(staging)
        end
      end

      private def self.resolve_local(root : String, name : String) : String
        path = if name.includes?("/") || name.includes?("\\")
                 File.expand_path(name, root)
               else
                 safe = Source.validate_theme_name!(name)
                 File.join(root, THEMES_DIR, safe)
               end

        return path if Dir.exists?(path)

        installed = installed_names(root)
        raise Error.new(String.build do |io|
          io << "✖ Theme not found\n\n"
          io << "plombir.yml: theme: " << name.inspect << "\n\n"
          io << "Expected directory: " << path << "\n\n"
          if installed.empty?
            io << "No themes are installed under themes/.\n"
            io << "Install one with `plombir theme add <owner/repo>` or create themes/" << name << "/."
          else
            io << "Installed themes:\n"
            installed.each { |item| io << "  " << item << "\n" }
            io << "\nPick an installed theme or run `plombir theme add <source>`."
          end
        end)
      end

      private def self.resolve_remote(root : String, spec : String, fetch : Bool) : String?
        destination = remote_cache_path(root, spec)
        return destination if Dir.exists?(destination)
        return nil unless fetch
        fetch_remote(root, spec, force: false)
      end
    end
  end
end
