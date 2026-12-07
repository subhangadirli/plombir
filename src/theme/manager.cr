require "file_utils"

module Plombir
  module Theme
    # Manages local themes under `themes/` and refreshes cached
    # `remote_theme:` checkouts for the `plombir theme` CLI (ADR-022).
    module Manager
      # One local theme directory found under `themes/`.
      struct InstalledTheme
        getter name : String
        getter path : String
        getter manifest : Manifest
        getter git : Bool
        getter active : Bool

        def initialize(@name : String, @path : String, @manifest : Manifest, @git : Bool, @active : Bool)
        end
      end

      # Outcome of `Manager.list`.
      struct ListResult
        getter active_local : String?
        getter active_remote : String?
        getter remote_cached : Bool
        getter themes : Array(InstalledTheme)

        def initialize(@active_local : String?, @active_remote : String?, @remote_cached : Bool, @themes : Array(InstalledTheme))
        end
      end

      # Outcome of `Manager.add`.
      struct AddResult
        getter name : String
        getter path : String
        getter manifest : Manifest
        getter git : Bool

        def initialize(@name : String, @path : String, @manifest : Manifest, @git : Bool)
        end
      end

      # Outcome for one theme target during `Manager.update`.
      struct UpdateEntry
        getter target : String
        getter status : String

        def initialize(@target : String, @status : String)
        end
      end

      # Lists installed themes under `themes/` plus the active `theme` /
      # `remote_theme` from *config*.
      def self.list(root : String, config : Config::Config) : ListResult
        installed = Resolver.installed_names(root).map do |name|
          path = File.join(root, Resolver::THEMES_DIR, name)
          manifest = Manifest.load(path)
          git = File.exists?(File.join(path, ".git"))
          active = config.theme == name
          InstalledTheme.new(name, path, manifest, git, active)
        end
        remote_cached = if spec = config.remote_theme
                          Dir.exists?(Resolver.remote_cache_path(root, spec))
                        else
                          false
                        end
        ListResult.new(config.theme, config.remote_theme, remote_cached, installed)
      end

      # Installs a theme from *source* (local path, Git URL, or
      # `owner/repo[@ref]`) into `<root>/themes/<name>/`.
      def self.add(root : String, source : String, name : String? = nil) : AddResult
        trimmed = source.strip
        if trimmed.empty?
          raise Error.new("✖ Missing theme source\n\nProvide a GitHub repo (`owner/repo`), Git URL, or local directory.\n\nExample:\n  plombir theme add owner/vitepress-theme")
        end

        if Source.local_path?(trimmed, root)
          add_local(root, trimmed, name)
        else
          add_remote(root, trimmed, name)
        end
      end

      # Updates one named theme in `themes/<name>/`, or when *name* is nil
      # updates all Git-backed local themes plus any configured `remote_theme`.
      def self.update(root : String, config : Config::Config, name : String? = nil) : Array(UpdateEntry)
        if name
          safe = Source.validate_theme_name!(name)
          path = File.join(root, Resolver::THEMES_DIR, safe)
          unless Dir.exists?(path)
            raise Error.new(missing_installed_message(root, safe))
          end
          unless File.exists?(File.join(path, ".git"))
            raise Error.new("✖ Cannot update theme #{safe.inspect}\n\nthemes/#{safe}/\n\nThis theme is not a Git repository (it was copied or created locally).\nReplace it manually or reinstall from a Git URL with `plombir theme add`.")
          end
          return [UpdateEntry.new("themes/#{safe}", pull_status(path))]
        end

        entries = [] of UpdateEntry
        Resolver.installed_names(root).each do |installed|
          path = File.join(root, Resolver::THEMES_DIR, installed)
          if File.exists?(File.join(path, ".git"))
            entries << UpdateEntry.new("themes/#{installed}", pull_status(path))
          else
            entries << UpdateEntry.new("themes/#{installed}", "skipped (not a git repository)")
          end
        end

        if remote = config.remote_theme
          Resolver.fetch_remote(root, remote, force: true)
          entries << UpdateEntry.new("remote_theme (#{remote})", "refreshed")
        end

        entries
      end

      # Removes `<root>/themes/<name>/`.
      def self.remove(root : String, name : String) : String
        safe = Source.validate_theme_name!(name)
        path = File.join(root, Resolver::THEMES_DIR, safe)
        unless Dir.exists?(path)
          raise Error.new(missing_installed_message(root, safe))
        end
        FileUtils.rm_rf(path)
        path
      end

      private def self.add_local(root : String, source : String, name : String?) : AddResult
        abs = File.expand_path(source, root)
        unless Dir.exists?(abs)
          raise Error.new("✖ Theme source not found\n\n#{source}\n\nDirectory does not exist: #{abs}\nCheck the path and try again.")
        end

        theme_name = Source.validate_theme_name!(name || File.basename(abs))
        destination = File.join(root, Resolver::THEMES_DIR, theme_name)
        guard_new_destination!(destination, theme_name)

        expanded_dest = File.expand_path(destination)
        if expanded_dest == abs || expanded_dest.starts_with?(abs + File::SEPARATOR)
          raise Error.new("✖ Invalid theme source\n\n#{source}\n\nCannot copy a directory into itself (#{destination}).")
        end

        Source.copy_directory(abs, destination, skip: Set{".git", "dist", ".plombir"})
        AddResult.new(theme_name, destination, Manifest.load(destination), false)
      end

      private def self.add_remote(root : String, source : String, name : String?) : AddResult
        parsed = Source.parse_remote(source)
        theme_name = Source.validate_theme_name!(name || parsed.name)
        destination = File.join(root, Resolver::THEMES_DIR, theme_name)
        guard_new_destination!(destination, theme_name)

        Source.git_clone(parsed.url, destination, parsed.ref)
        AddResult.new(theme_name, destination, Manifest.load(destination), File.exists?(File.join(destination, ".git")))
      end

      private def self.guard_new_destination!(destination : String, theme_name : String) : Nil
        if Dir.exists?(destination) || File.exists?(destination)
          raise Error.new("✖ Theme already exists\n\nthemes/#{theme_name}/\n\nA theme named #{theme_name.inspect} is already installed.\nRemove it first with `plombir theme remove #{theme_name}` or pass a different name.")
        end
      end

      private def self.pull_status(path : String) : String
        output = Source.git_pull(path).downcase
        if output.includes?("already up to date") || output.includes?("already up-to-date")
          "already up to date"
        else
          "updated"
        end
      end

      private def self.missing_installed_message(root : String, name : String) : String
        installed = Resolver.installed_names(root)
        String.build do |io|
          io << "✖ Theme not found\n\n"
          io << "themes/" << name << "/\n\n"
          if installed.empty?
            io << "No themes are installed under themes/."
          else
            io << "Installed themes:\n"
            installed.each { |item| io << "  " << item << "\n" }
          end
        end
      end
    end
  end
end
