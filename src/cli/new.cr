module Plombir
  module CLI
    # Implements `plombir new <name> [--template default|docs|<path|repo>]`.
    module New
      def self.text : String
        String.build do |io|
          io << "Usage:\n"
          io << "  plombir new <name> [--template default|docs|<path|repo>]\n"
          io << "\n"
          io << "Create a minimal site that builds with zero configuration.\n"
          io << "Use `--template docs` for a technical documentation starter\n"
          io << "(sidebar, TOC, prev/next, full-text search, dark/light theme),\n"
          io << "or pass a local directory, `owner/repo[@ref]`, or Git URL.\n"
          io << "The name may be a plain directory name or a (relative or absolute) path.\n"
          io << "\n"
          io << "Example:\n"
          io << "  plombir new my-site\n"
          io << "  plombir new my-docs --template docs\n"
          io << "  plombir new my-site --template owner/plombir-starter\n"
          io << "  plombir new /tmp/my-site\n"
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

        name : String? = nil
        template = "default"
        i = 0
        while i < args.size
          arg = args[i]
          if arg == "--template" || arg == "-t"
            value = args[i + 1]?
            if value.nil? || value.starts_with?("-")
              error.puts "✖ Missing value for #{arg}"
              error.puts ""
              error.puts text
              return 2
            end
            template = value
            i += 2
          elsif arg.starts_with?("--template=")
            template = arg.lchop("--template=")
            i += 1
          elsif arg.starts_with?("-")
            error.puts "✖ Unknown option: #{arg}"
            error.puts ""
            error.puts text
            return 2
          elsif name.nil?
            name = arg
            i += 1
          else
            error.puts "✖ Unexpected argument: #{arg}"
            error.puts ""
            error.puts text
            return 2
          end
        end

        if name.nil? || name.strip.empty?
          error.puts "✖ Missing site name"
          error.puts ""
          error.puts text
          return 2
        end

        unless Scaffold::Site::TEMPLATES.includes?(template) || Plombir::Theme::Source.external_template?(template, directory)
          error.puts "✖ Unknown template: #{template.inspect}"
          error.puts ""
          error.puts "Available templates:"
          error.puts "  default"
          error.puts "  docs"
          error.puts ""
          error.puts "Or pass a local directory, GitHub repo (`owner/repo`), or Git URL."
          return 2
        end

        site = Scaffold::Site.new(name, directory, template)
        root = site.create
        io.puts "✓ Created #{root}"
        io.puts ""
        io.puts "Next steps:"
        io.puts "  cd #{name}"
        io.puts "  plombir dev"
        0
      rescue ex : Scaffold::Site::Error
        error.puts "✖ Could not create site"
        error.puts ""
        error.puts ex.message
        1
      rescue ex : Plombir::Theme::Error
        error.puts ex.message
        1
      end

      def self.run(args : Array(String)) : Nil
        exit call(args)
      end
    end
  end
end
