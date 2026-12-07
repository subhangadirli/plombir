# Plombir::Scaffold::Site knows how to create a new Plombir project on disk.
#
# It is intentionally dependency-free: only `File`, `Dir` and `FileUtils`
# from the Crystal standard library. A scaffolded site must build with
# zero configuration once the Phase 1 `build` command lands.
module Plombir
  module Scaffold
    # Creates new Plombir sites under a parent directory.
    class Site
      # Raised when the target directory cannot be used for a new site.
      class Error < Exception
      end

      # Files written by `plombir new`, relative to the site root.
      # `.gitkeep` entries keep otherwise-empty directories in git.
      FILES = {
        "content/index.md"             => :index,
        "content/posts/hello-world.md" => :hello_world,
        "content/pages/about.md"       => :about,
        "content/search.md"            => :search,
        "layouts/default.html"         => :layout_default,
        "layouts/post.html"            => :layout_post,
        "layouts/search.html"          => :layout_search,
        "components/.gitkeep"          => :gitkeep,
        "assets/images/.gitkeep"       => :gitkeep,
        "public/assets/style.css"      => :stylesheet,
        "public/.gitkeep"              => :gitkeep,
        "plombir.yml"                  => :config,
        ".gitignore"                   => :gitignore,
      }

      # Supported scaffold templates (`default` / `minimal` and `docs`).
      TEMPLATES = {"default", "minimal", "docs"}

      getter root : String
      getter name : String
      getter template : String
      @parent : String

      def initialize(@name : String, @parent : String = Dir.current, @template : String = "default")
        @root = if Path[@name].absolute?
                  File.expand_path(@name)
                else
                  File.expand_path(File.join(@parent, @name))
                end
      end

      # Creates the site directory tree and writes every template file.
      #
      # Raises `Site::Error` when the target already exists, the name
      # is blank, or the template name is unknown. External templates
      # (local directories, `owner/repo[@ref]`, or Git URLs) are copied
      # or cloned with `.git/` stripped so the new project starts fresh.
      def create : String
        validate_name!
        validate_template!
        guard_destination!

        if @template == "docs"
          DocsTemplates::FILES.each do |relative, key|
            write_docs_template(relative, key)
          end
        elsif TEMPLATES.includes?(@template)
          FILES.each do |relative, key|
            write_template(relative, key)
          end
        else
          create_from_external!
        end

        @root
      end

      private def validate_name! : Nil
        if @name.strip.empty?
          raise Error.new("Site name must not be blank.\n\nExample:\n  plombir new my-site")
        end

        if @name.split(File::SEPARATOR).includes?("..")
          raise Error.new("Site name must not contain `..`, got #{@name.inspect}.\n\nUse a plain directory name like `my-site`.")
        end
      end

      private def validate_template! : Nil
        return if TEMPLATES.includes?(@template) || Theme::Source.external_template?(@template, @parent)
        raise Error.new("Unknown template #{@template.inspect}.\n\nAvailable templates:\n  default\n  docs\n\nOr pass a local directory, GitHub repo (`owner/repo`), or Git URL.")
      end

      private def create_from_external! : Nil
        if Theme::Source.local_path?(@template, @parent)
          abs = File.expand_path(@template, @parent)
          unless Dir.exists?(abs)
            raise Error.new("Template directory not found: #{abs}.\n\nCheck the path and try again.")
          end
          if @root == abs || @root.starts_with?(abs + File::SEPARATOR)
            raise Error.new("Cannot scaffold site #{@root.inspect} inside its own template directory #{abs.inspect}.")
          end
          Theme::Source.copy_directory(abs, @root, skip: Set{".git", "dist", ".plombir"})
        else
          parsed = Theme::Source.parse_remote(@template)
          Theme::Source.git_clone(parsed.url, @root, parsed.ref)
          FileUtils.rm_rf(File.join(@root, ".git"))
        end
      end

      private def guard_destination! : Nil
        if File.exists?(@root) || Dir.exists?(@root)
          raise Error.new("Directory #{@root.inspect} already exists.\n\nPick a different name or remove the existing directory.")
        end
      end

      private def write_template(relative : String, template : Symbol) : Nil
        path = File.join(@root, relative)
        Dir.mkdir_p(File.dirname(path))
        File.write(path, Templates.render(template, File.basename(@root)))
      end

      private def write_docs_template(relative : String, template : Symbol) : Nil
        path = File.join(@root, relative)
        Dir.mkdir_p(File.dirname(path))
        File.write(path, DocsTemplates.render(template, File.basename(@root)))
      end
    end
  end
end
