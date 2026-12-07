module Plombir
  module Check
    # Content section: every page must parse, reference an existing
    # layout, and have a non-empty body.
    module ContentCheck
      SECTION = "Content"

      # Parses all pages (drafts included — they ship with `--drafts`),
      # returning one issue per problem. Never raises for project
      # problems; only for I/O failures outside the site's control.
      def self.check(root : String, theme_dir : String? = nil) : Array(Issue)
        issues = [] of Issue
        layouts_dir = File.join(root, "layouts")
        theme_layouts = theme_dir.try { |dir| File.join(dir, "layouts") }
        available = Renderer::Page.available_layouts(layouts_dir, theme_layouts)

        Content.discover(root, drafts: true).each do |page|
          begin
            source = File.read(page.source_path)
          rescue ex : IO::Error
            issues << Issue.new(Severity::Error, SECTION, page.relative_path, "Unreadable file: #{ex.message}", "Check ownership and permissions.")
            next
          end

          begin
            document = Frontmatter.parse(source, page.relative_path)
            document.date(File.info(page.source_path).modification_time)
            document.tags
            document.draft?
          rescue ex : Frontmatter::Error
            issues << Issue.new(Severity::Error, SECTION, ex.file, ex.message.to_s, "Fix the frontmatter and rerun `plombir check`.", ex.line)
            next
          end

          layout_path = Renderer::Page.find_layout_path(document.layout, layouts_dir, theme_layouts)
          unless layout_path
            hint = available.empty? ? "Create layouts/ with a default.html layout." : "Available layouts: #{available.join(", ")}. Create the missing file or fix the `layout:` key."
            issues << Issue.new(Severity::Error, SECTION, page.relative_path, "Unknown layout #{document.layout.inspect}.", hint, document.line_of("layout"))
            next
          end

          if document.body.strip.empty? && layout_uses_content?(layout_path)
            issues << Issue.new(Severity::Warning, SECTION, page.relative_path, "Empty body — the page renders chrome with no content.", "Add Markdown below the frontmatter, or delete the page.")
          end
        end
        issues
      end

      # True when the page's layout references `{{ content }}` (or
      # `{{ page.content }}`). Data-driven layouts that render solely from
      # `_data/` and includes intentionally take empty Markdown bodies.
      private def self.layout_uses_content?(layout_path : String) : Bool
        body = Frontmatter.parse(File.read(layout_path), layout_path).body
        body.matches?(/\{\{\s*(?:page\.)?content\b/)
      rescue Frontmatter::Error | IO::Error
        true
      end
    end
  end
end
