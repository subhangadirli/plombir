module Plombir
  module CLI
    # Implements `plombir theme [list|add|update|remove]`.
    module Theme
      def self.text : String
        String.build do |io|
          io << "Usage:\n"
          io << "  plombir theme list\n"
          io << "  plombir theme add <source> [<name>]\n"
          io << "  plombir theme update [<name>]\n"
          io << "  plombir theme remove <name>\n"
          io << "\n"
          io << "Install, list, update, or remove local themes under themes/,\n"
          io << "and refresh cached remote_theme checkouts.\n"
          io << "\n"
          io << "Examples:\n"
          io << "  plombir theme list\n"
          io << "  plombir theme add owner/vitepress-theme\n"
          io << "  plombir theme add owner/vitepress-theme@v1.0.0 vitepress\n"
          io << "  plombir theme add ../local-theme\n"
          io << "  plombir theme update\n"
          io << "  plombir theme remove vitepress\n"
        end
      end

      # Runs the command against *args* in *directory*.
      #
      # Returns the process exit code instead of calling `exit` directly
      # so specs can assert on every branch.
      def self.call(args : Array(String), directory : String = Dir.current, io : IO = STDOUT, error : IO = STDERR) : Int32
        if args.includes?("--help") || args.includes?("-h")
          io.puts text
          return 0
        end

        subcommand = args.first? || "list"
        rest = args.empty? ? [] of String : args[1..]

        case subcommand
        when "list", "ls"
          run_list(rest, directory, io, error)
        when "add"
          run_add(rest, directory, io, error)
        when "update"
          run_update(rest, directory, io, error)
        when "remove", "rm"
          run_remove(rest, directory, io, error)
        else
          error.puts "✖ Unknown theme subcommand: #{subcommand}"
          error.puts ""
          error.puts text
          2
        end
      rescue ex : Plombir::Theme::Error
        error.puts ex.message
        1
      rescue ex : Plombir::Config::Error
        error.puts "✖ Invalid configuration\n\n#{ex.message}\n\nFix plombir.yml and retry."
        1
      rescue ex : Exception
        error.puts "✖ Theme command failed\n\n#{ex.message}"
        1
      end

      def self.run(args : Array(String)) : Nil
        exit call(args)
      end

      private def self.run_list(rest : Array(String), directory : String, io : IO, error : IO) : Int32
        unless rest.empty?
          error.puts "✖ Unexpected argument: #{rest.first}"
          error.puts ""
          error.puts text
          return 2
        end

        config = Plombir::Config.load_with_warnings(directory, error)
        result = Plombir::Theme::Manager.list(directory, config)

        if active = result.active_local
          io.puts "Active theme: #{active}"
        elsif remote = result.active_remote
          state = result.remote_cached ? "cached" : "not cached"
          io.puts "Active remote_theme: #{remote} (#{state})"
        else
          io.puts "Active theme: none"
        end

        if result.themes.empty?
          io.puts ""
          io.puts "No local themes installed under themes/."
          return 0
        end

        io.puts ""
        io.puts "Installed themes:"
        result.themes.each do |theme|
          marker = theme.active ? "*" : " "
          details = [] of String
          details << "v#{theme.manifest.version}" unless theme.manifest.version.empty?
          details << "git" if theme.git
          suffix = details.empty? ? "" : " (#{details.join(", ")})"
          desc = theme.manifest.description.empty? ? "" : " — #{theme.manifest.description}"
          io.puts "  #{marker} #{theme.name}#{suffix}#{desc}"
        end
        0
      end

      private def self.run_add(rest : Array(String), directory : String, io : IO, error : IO) : Int32
        if rest.empty? || rest.size > 2
          error.puts rest.empty? ? "✖ Missing theme source" : "✖ Unexpected argument: #{rest[2]}"
          error.puts ""
          error.puts text
          return 2
        end

        source = rest[0]
        name = rest[1]?
        result = Plombir::Theme::Manager.add(directory, source, name)

        io.puts "✓ Added theme #{result.name.inspect} → themes/#{result.name}/"
        unless result.manifest.description.empty?
          io.puts "  #{result.manifest.description}"
        end
        io.puts ""
        io.puts "Enable it in plombir.yml:"
        io.puts "  theme: #{result.name}"
        0
      end

      private def self.run_update(rest : Array(String), directory : String, io : IO, error : IO) : Int32
        if rest.size > 1
          error.puts "✖ Unexpected argument: #{rest[1]}"
          error.puts ""
          error.puts text
          return 2
        end

        config = Plombir::Config.load_with_warnings(directory, error)
        entries = Plombir::Theme::Manager.update(directory, config, rest.first?)

        if entries.empty?
          io.puts "No themes installed."
          return 0
        end

        entries.each do |entry|
          io.puts "✓ #{entry.target}: #{entry.status}"
        end
        0
      end

      private def self.run_remove(rest : Array(String), directory : String, io : IO, error : IO) : Int32
        if rest.size != 1
          error.puts rest.empty? ? "✖ Missing theme name" : "✖ Unexpected argument: #{rest[1]}"
          error.puts ""
          error.puts text
          return 2
        end

        name = rest[0]
        config = begin
          Plombir::Config.load(directory)
        rescue Plombir::Config::Error
          Plombir::Config::Config.new
        end

        Plombir::Theme::Manager.remove(directory, name)
        io.puts "✓ Removed themes/#{name}/"
        if config.theme == name
          error.puts "! plombir.yml still sets theme: #{name.inspect} — update or remove it."
        end
        0
      end
    end
  end
end
