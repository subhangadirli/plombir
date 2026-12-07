# Plombir::Markdown renders a zero-dependency documentation-ready
# CommonMark/GFM subset to HTML and extracts section headings for TOCs
# (see `docs/adr/001-markdown-renderer.md`, `012-docs-markdown.md`,
# `013-syntax-highlighting.md`, and `018-docs-markdown-polish.md`).
#
# Supported blocks: headings (`h1`–`h6`, with unique `id` slugs and
# clickable `.heading-anchor` links on `h2`–`h6`), paragraphs, fenced
# code blocks (`` ``` `` / `~~~`, preserving blank lines, `title="..."`,
# and build-time syntax highlighting), GFM tables with column alignment,
# GitHub-style callouts (`> [!NOTE|TIP|IMPORTANT|WARNING|CAUTION]`),
# Markdown tabs (`:::tabs` / `:::tab Label` ... `:::`), blockquotes,
# nested ordered/unordered lists (including indented code blocks and
# multi-paragraph list items), task lists, footnotes, and horizontal rules.
# Supported inline spans: code, bare autolinks, images, inline and
# reference-style links, footnote refs, bold, italic, and strikethrough.
# Raw HTML is always escaped, never injected.
module Plombir
  module Markdown
    # One extracted section heading (`h2`–`h6`) with its plain display text
    # and unique HTML `id` slug for deep linking and table-of-contents lists.
    struct Heading
      getter level : Int32
      getter text : String
      getter id : String

      def initialize(@level : Int32, @text : String, @id : String)
      end
    end

    # Outcome of rendering a Markdown document: the HTML fragment plus every
    # extracted section heading (`h2`–`h6`) in document order.
    struct Result
      getter html : String
      getter headings : Array(Heading)

      def initialize(@html : String, @headings : Array(Heading))
      end

      # Returns `h2`–`h4` headings formatted as flat template rows
      # (`{"id" => ..., "text" => ..., "level" => ...}`) for `toc` / `page.toc`.
      def toc_rows : Array(Hash(String, String))
        @headings.select { |heading| heading.level >= 2 && heading.level <= 4 }.map do |heading|
          {
            "id"    => heading.id,
            "text"  => heading.text,
            "level" => heading.level.to_s,
          }
        end
      end
    end

    # Shared document-wide reference definitions and footnote state
    # threaded across nested renderers (callouts, list items, tabs).
    private class DocumentState
      getter used_ids : Set(String)
      getter references : Hash(String, Tuple(String, String?))
      getter footnote_defs : Hash(String, String)
      getter used_footnotes : Array(Tuple(String, Int32))

      def initialize
        @used_ids = Set(String).new
        @references = {} of String => Tuple(String, String?)
        @footnote_defs = {} of String => String
        @used_footnotes = [] of Tuple(String, Int32)
        @footnote_numbers = {} of String => Int32
      end

      def unique_id(base : String) : String
        candidate = base
        suffix = 2
        while @used_ids.includes?(candidate)
          candidate = "#{base}-#{suffix}"
          suffix += 1
        end
        @used_ids << candidate
        candidate
      end

      def use_footnote(id : String) : Int32?
        return nil unless @footnote_defs.has_key?(id)
        if existing = @footnote_numbers[id]?
          return existing
        end
        num = @used_footnotes.size + 1
        @footnote_numbers[id] = num
        @used_footnotes << {id, num}
        num
      end
    end

    # Renders a Markdown document to an HTML fragment (no `<html>` shell).
    #
    # ```
    # Plombir::Markdown.render("# Hi\n") # => "<h1>Hi</h1>\n"
    # ```
    def self.render(source : String) : String
      render_with_toc(source).html
    end

    # Renders a Markdown document to HTML and returns extracted headings.
    #
    # ```
    # result = Plombir::Markdown.render_with_toc("## Quick Start\n")
    # result.headings.first.id # => "quick-start"
    # ```
    def self.render_with_toc(source : String) : Result
      state = DocumentState.new
      renderer = Renderer.new(source, state, collect_headings: true, top_level: true)
      html = renderer.render
      Result.new(html, renderer.headings)
    end

    # Escapes `&`, `<`, `>`, and `"` for safe HTML output.
    def self.escape(text : String) : String
      text.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub("\"", "&quot;")
    end

    private class Renderer
      getter headings : Array(Heading)

      def initialize(
        @source : String,
        @state : DocumentState = DocumentState.new,
        @collect_headings : Bool = true,
        @top_level : Bool = false,
      )
        @headings = [] of Heading
      end

      def render : String
        raw_lines = @source.gsub("\r\n", "\n").gsub('\r', '\n').split('\n')
        lines = @top_level ? extract_definitions(raw_lines) : raw_lines

        String.build do |io|
          i = 0
          while i < lines.size
            if lines[i].strip.empty?
              i += 1
              next
            end

            if fence = fence_open(lines[i])
              i = render_fenced(lines, i, fence, io)
            elsif tabs = tabs_open(lines[i])
              i = render_tabs(lines, i, tabs, io)
            elsif heading = parse_heading(lines[i])
              render_heading(heading[0], heading[1], io)
              i += 1
            elsif horizontal_rule?(lines[i])
              io << "<hr>\n"
              i += 1
            elsif quote_line?(lines[i])
              i = render_quote(lines, i, io)
            elsif table_at?(lines, i)
              i = render_table(lines, i, io)
            elsif list_item(lines[i])
              i = render_list(lines, i, io)
            else
              i = render_paragraph(lines, i, io)
            end
          end

          render_footnotes(io) if @top_level && !@state.used_footnotes.empty?
        end
      end

      # Pre-scans top-level link reference definitions (`[id]: url "title"`)
      # and footnote definitions (`[^id]: text`), skipping fenced code blocks,
      # and returns the remaining content lines.
      private def extract_definitions(lines : Array(String)) : Array(String)
        kept = [] of String
        in_fence : Tuple(Char, Int32)? = nil
        i = 0
        while i < lines.size
          line = lines[i]
          if fence = in_fence
            kept << line
            in_fence = nil if fence_close?(line, fence[0], fence[1])
            i += 1
            next
          end

          if opener = fence_open(line)
            in_fence = {opener[0], opener[1]}
            kept << line
            i += 1
            next
          end

          if fn = line.match(/^\s{0,3}\[\^([A-Za-z0-9_-]+)\]:\s*(.*)$/)
            id = fn[1]
            parts = [fn[2].strip]
            i += 1
            while i < lines.size
              if lines[i].starts_with?("  ") || lines[i].starts_with?("\t")
                parts << lines[i].strip
                i += 1
              else
                break
              end
            end
            @state.footnote_defs[id] = parts.reject(&.empty?).join(" ")
            next
          end

          if ref = line.match(/^\s{0,3}\[([^\^\]]+)\]:\s*<?([^\s>]+)>?(?:\s+(?:"([^"]*)"|'([^']*)'|\(([^)]*)\)))?\s*$/)
            key = ref[1].strip.downcase.gsub(/\s+/, " ")
            url = ref[2].strip
            title = ref[3]? || ref[4]? || ref[5]?
            @state.references[key] = {url, title}
            i += 1
            next
          end

          kept << line
          i += 1
        end
        kept
      end

      private def render_footnotes(io : IO) : Nil
        io << "<section class=\"footnotes\" aria-label=\"Footnotes\">\n<ol>\n"
        @state.used_footnotes.each do |(id, num)|
          text = @state.footnote_defs[id]? || ""
          io << "<li id=\"fn-" << num << "\"><p>" << render_inline(text)
          io << " <a href=\"#fnref-" << num << "\" class=\"footnote-backref\" aria-label=\"Back to content\">↩</a></p></li>\n"
        end
        io << "</ol>\n</section>\n"
      end

      private def render_inline(text : String) : String
        Inline.render(text, @state)
      end

      private def parse_heading(line : String) : Tuple(Int32, String)?
        match = line.match(/^\s{0,3}(\#{1,6})\s+(.+?)(?:\s+\#+\s*)?$/)
        return nil unless match
        {match[1].size, match[2].strip}
      end

      private def render_heading(level : Int32, raw_text : String, io : IO) : Nil
        if level == 1
          io << "<h1>" << render_inline(raw_text) << "</h1>\n"
          return
        end

        plain = Inline.plain_text(raw_text)
        id = @state.unique_id(Utils.slugify(plain))
        @headings << Heading.new(level, plain, id) if @collect_headings
        escaped_id = Markdown.escape(id)
        escaped_label = Markdown.escape("Link to #{plain}")
        io << "<h" << level << " id=\"" << escaped_id << "\">" << render_inline(raw_text)
        io << "<a class=\"heading-anchor\" href=\"#" << escaped_id << "\" aria-label=\"" << escaped_label << "\"></a>"
        io << "</h" << level << ">\n"
      end

      private def fence_open(line : String) : Tuple(Char, Int32, String)?
        match = line.match(/^\s{0,3}(`{3,}|~{3,})(.*)$/)
        return nil unless match
        marker = match[1]
        info = match[2].strip
        # Per CommonMark, backtick fence info strings cannot contain backticks.
        return nil if marker[0] == '`' && info.includes?('`')
        {marker[0], marker.size, info}
      end

      private def fence_close?(line : String, char : Char, min_len : Int32) : Bool
        stripped = line.lstrip
        indent = line.size - stripped.size
        return false if indent > 3
        trimmed = stripped.rstrip
        trimmed.size >= min_len && trimmed.each_char.all? { |c| c == char }
      end

      private def parse_fence_info(info : String) : Tuple(String, String?)
        return {"", nil} if info.empty?
        title : String? = nil
        rest = info
        if match = info.match(/\btitle=(?:"([^"]*)"|'([^']*)')/)
          title = (match[1]? || match[2]? || "").strip
          title = nil if title.empty?
          rest = info.sub(match[0], "").strip
        end
        language = rest.split(/\s+/, 2).first? || ""
        {language, title}
      end

      private def render_fenced(lines : Array(String), start : Int32, fence : Tuple(Char, Int32, String), io : IO) : Int32
        char, min_len, info = fence
        language, title = parse_fence_info(info)
        body_lines = [] of String
        i = start + 1
        while i < lines.size
          if fence_close?(lines[i], char, min_len)
            i += 1
            break
          end
          body_lines << lines[i].rstrip('\r')
          i += 1
        end
        body = body_lines.join("\n")
        highlighted = Highlighter.highlight(body, language)

        if title || !language.empty?
          lang_attr = language.empty? ? "" : " data-lang=\"#{Markdown.escape(language)}\""
          io << "<div class=\"code-block\"" << lang_attr << ">\n"
          if title
            io << "<div class=\"code-header\"><span class=\"code-title\">" << Markdown.escape(title) << "</span>"
            unless language.empty?
              io << "<span class=\"code-lang\">" << Markdown.escape(language) << "</span>"
            end
            io << "</div>\n"
          end
          emit_pre_code(language, highlighted, io)
          io << "</div>\n"
        else
          emit_pre_code(language, highlighted, io)
        end
        i
      end

      private def emit_pre_code(language : String, highlighted_body : String, io : IO) : Nil
        if language.empty?
          io << "<pre><code>" << highlighted_body << "</code></pre>\n"
        else
          io << "<pre><code class=\"language-" << Markdown.escape(language) << "\">"
          io << highlighted_body << "</code></pre>\n"
        end
      end

      # Opens a `:::tabs` container (with optional `group="name"` for synced tabs).
      private def tabs_open(line : String) : String?
        match = line.match(/^\s{0,3}:::tabs(?:\s+group=(?:"([^"]+)"|'([^']+)'|(\S+)))?\s*$/)
        return nil unless match
        (match[1]? || match[2]? || match[3]? || "").strip
      end

      private def render_tabs(lines : Array(String), start : Int32, group : String, io : IO) : Int32
        panels = [] of Tuple(String, Array(String))
        current_label : String? = nil
        current_lines = [] of String
        in_fence : Tuple(Char, Int32)? = nil
        i = start + 1

        while i < lines.size
          line = lines[i]
          if fence = in_fence
            current_lines << line if current_label
            in_fence = nil if fence_close?(line, fence[0], fence[1])
            i += 1
            next
          end

          if opener = fence_open(line)
            in_fence = {opener[0], opener[1]}
            current_lines << line if current_label
            i += 1
            next
          end

          if tab = line.match(/^\s{0,3}:::tab\s+(.+?)\s*$/)
            if lbl = current_label
              panels << {lbl, current_lines}
            end
            current_label = tab[1].strip
            current_lines = [] of String
            i += 1
            next
          end

          if line.matches?(/^\s{0,3}:::\s*$/)
            i += 1
            break
          end

          current_lines << line if current_label
          i += 1
        end

        if lbl = current_label
          panels << {lbl, current_lines}
        end

        return i if panels.empty?

        group_attr = group.empty? ? "" : " data-tab-group=\"#{Markdown.escape(group)}\""
        io << "<div class=\"tabs\" data-tabs" << group_attr << ">\n"
        io << "<div class=\"tab-list\" role=\"tablist\">\n"
        panels.each_with_index do |(label, _), idx|
          selected = idx == 0 ? "true" : "false"
          io << "<button type=\"button\" class=\"tab-btn\" role=\"tab\" aria-selected=\"" << selected << "\" data-tab-index=\"" << idx << "\">"
          io << Markdown.escape(label) << "</button>\n"
        end
        io << "</div>\n"
        panels.each_with_index do |(label, body_lines), idx|
          hidden = idx == 0 ? "" : " hidden"
          body_html = Renderer.new(body_lines.join("\n"), @state, collect_headings: false).render
          io << "<div class=\"tab-panel\" role=\"tabpanel\" data-tab-panel=\"" << idx << "\" data-tab-label=\"" << Markdown.escape(label) << "\"" << hidden << ">\n"
          io << body_html
          io << "</div>\n"
        end
        io << "</div>\n"
        i
      end

      private def horizontal_rule?(line : String) : Bool
        line.matches?(/^\s{0,3}([-*_])(\s*\1){2,}\s*$/)
      end

      private def quote_line?(line : String) : Bool
        line.matches?(/^\s{0,3}>/)
      end

      private def render_quote(lines : Array(String), start : Int32, io : IO) : Int32
        inner_lines = [] of String
        i = start
        while i < lines.size && quote_line?(lines[i])
          inner_lines << lines[i].sub(/^\s{0,3}> ?/, "")
          i += 1
        end

        if !inner_lines.empty? && (match = inner_lines.first.strip.match(/^\[\!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\](?:\s+(.+))?$/i))
          kind = match[1].downcase
          title = match[2]?.try(&.strip)
          title = kind.capitalize if title.nil? || title.empty?
          body_source = inner_lines[1..].join("\n")
          inner_html = body_source.strip.empty? ? "" : Renderer.new(body_source, @state, collect_headings: false).render
          io << "<aside class=\"callout callout-" << kind << "\">\n"
          io << "<p class=\"callout-title\">" << render_inline(title) << "</p>\n"
          io << inner_html
          io << "</aside>\n"
        else
          inner_html = Renderer.new(inner_lines.join("\n"), @state, collect_headings: false).render
          io << "<blockquote>\n" << inner_html << "</blockquote>\n"
        end
        i
      end

      private def table_at?(lines : Array(String), index : Int32) : Bool
        return false unless index + 1 < lines.size
        header = lines[index]
        delimiter = lines[index + 1]
        return false unless header.includes?('|') && delimiter.includes?('-')
        return false if fence_open(header) || tabs_open(header) || parse_heading(header) || horizontal_rule?(header) || quote_line?(header)

        header_cells = split_table_row(header)
        delim_cells = split_table_row(delimiter)
        return false if header_cells.empty? || delim_cells.size != header_cells.size
        delim_cells.all? { |cell| cell.matches?(/^:?-+:?$/) }
      end

      private def render_table(lines : Array(String), start : Int32, io : IO) : Int32
        headers = split_table_row(lines[start])
        delims = split_table_row(lines[start + 1])
        alignments = delims.map { |cell| table_alignment(cell) }
        cols = headers.size

        io << "<table>\n<thead>\n<tr>\n"
        headers.each_with_index do |cell, idx|
          io << "<th" << align_attr(alignments[idx]) << ">" << render_inline(cell) << "</th>\n"
        end
        io << "</tr>\n</thead>\n"

        rows = [] of Array(String)
        i = start + 2
        while i < lines.size
          line = lines[i]
          break if line.strip.empty? || !line.includes?('|')
          break if fence_open(line) || tabs_open(line) || parse_heading(line) || horizontal_rule?(line) || quote_line?(line)
          cells = split_table_row(line)
          row = Array(String).new(cols) { |col| cells[col]? || "" }
          rows << row
          i += 1
        end

        unless rows.empty?
          io << "<tbody>\n"
          rows.each do |row|
            io << "<tr>\n"
            row.each_with_index do |cell, idx|
              io << "<td" << align_attr(alignments[idx]) << ">" << render_inline(cell) << "</td>\n"
            end
            io << "</tr>\n"
          end
          io << "</tbody>\n"
        end

        io << "</table>\n"
        i
      end

      private def split_table_row(line : String) : Array(String)
        trimmed = line.strip
        trimmed = trimmed[1..] if trimmed.starts_with?('|')
        if trimmed.ends_with?('|') && !trimmed.ends_with?("\\|")
          trimmed = trimmed[0...-1]
        end

        cells = [] of String
        current = IO::Memory.new
        in_code = false
        i = 0
        while i < trimmed.size
          ch = trimmed[i]
          if ch == '\\' && i + 1 < trimmed.size && trimmed[i + 1] == '|' && !in_code
            current << '|'
            i += 2
            next
          elsif ch == '`'
            in_code = !in_code
            current << ch
          elsif ch == '|' && !in_code
            cells << current.to_s.strip
            current = IO::Memory.new
          else
            current << ch
          end
          i += 1
        end
        cells << current.to_s.strip
        cells
      end

      private def table_alignment(cell : String) : String?
        left = cell.starts_with?(':')
        right = cell.ends_with?(':')
        if left && right
          "center"
        elsif right
          "right"
        elsif left
          "left"
        else
          nil
        end
      end

      private def align_attr(alignment : String?) : String
        alignment ? " style=\"text-align:#{alignment}\"" : ""
      end

      private def list_item(line : String) : Tuple(Int32, Bool, String, Int32)?
        return nil if horizontal_rule?(line)
        match = line.match(/^([ \t]*)([-*+]|\d+[.)])(\s+)(.*)$/)
        return nil unless match
        indent = indent_width(match[1])
        ordered = match[2].matches?(/^\d+[.)]$/)
        content_col = indent + match[2].size + indent_width(match[3])
        {indent, ordered, match[4].rstrip, content_col}
      end

      private def indent_width(ws : String) : Int32
        width = 0
        ws.each_char { |ch| width += ch == '\t' ? 2 : 1 }
        width
      end

      private def leading_indent(line : String) : Int32
        indent_width(line[/^([ \t]*)/])
      end

      private def dedent_line(line : String, strip_cols : Int32) : String
        return "" if line.strip.empty?
        cols = 0
        idx = 0
        while idx < line.size && cols < strip_cols
          if line[idx] == ' '
            cols += 1
            idx += 1
          elsif line[idx] == '\t'
            cols += 2
            idx += 1
          else
            break
          end
        end
        line[idx..]
      end

      private def render_list(lines : Array(String), start : Int32, io : IO) : Int32
        first = list_item(lines[start]).not_nil!
        base_indent, ordered, _, _ = first
        tag = ordered ? "ol" : "ul"
        io << "<" << tag << ">\n"

        i = start
        while i < lines.size
          if lines[i].strip.empty?
            next_idx = skip_blanks(lines, i)
            break if next_idx >= lines.size
            next_item = list_item(lines[next_idx])
            break unless next_item && next_item[0] == base_indent && next_item[1] == ordered
            i = next_idx
          end

          item = list_item(lines[i])
          break unless item && item[0] == base_indent && item[1] == ordered

          first_text = item[2]
          content_col = item[3]
          i += 1

          text_parts = [first_text]
          child_lines = [] of String
          in_child_blocks = false
          in_fence : Tuple(Char, Int32)? = nil

          while i < lines.size
            line = lines[i]

            if fence = in_fence
              child_lines << dedent_line(line, content_col)
              in_fence = nil if fence_close?(dedent_line(line, content_col), fence[0], fence[1])
              i += 1
              next
            end

            if line.strip.empty?
              next_idx = skip_blanks(lines, i)
              break if next_idx >= lines.size
              if leading_indent(lines[next_idx]) > base_indent
                in_child_blocks = true
                child_lines << ""
                i += 1
                next
              end
              break
            end

            line_indent = leading_indent(line)
            if line_indent <= base_indent
              break
            end

            dedented = dedent_line(line, Math.min(line_indent, content_col))
            if opener = fence_open(dedented)
              in_child_blocks = true
              in_fence = {opener[0], opener[1]}
              child_lines << dedented
              i += 1
              next
            end

            if in_child_blocks || list_item(line) || quote_line?(dedented) || tabs_open(dedented) || table_at?([dedented, lines[i + 1]?.try { |nxt| dedent_line(nxt, Math.min(leading_indent(nxt), content_col)) } || ""], 0)
              in_child_blocks = true
              child_lines << dedent_line(line, Math.min(line_indent, content_col))
              i += 1
            else
              text_parts << line.strip
              i += 1
            end
          end

          item_text = text_parts.join(" ")
          child_source = child_lines.join("\n").strip
          child_html = child_source.empty? ? "" : Renderer.new(child_source, @state, collect_headings: false).render

          if !ordered && (task = item_text.match(/^\[([ xX])\]\s+(.*)$/))
            checked = task[1].downcase == "x" ? " checked" : ""
            io << "<li class=\"task-list-item\"><input type=\"checkbox\"" << checked << " disabled> " << render_inline(task[2])
          else
            io << "<li>" << render_inline(item_text)
          end
          unless child_html.empty?
            io << "\n" << child_html
          end
          io << "</li>\n"
        end

        io << "</" << tag << ">\n"
        i
      end

      private def skip_blanks(lines : Array(String), index : Int32) : Int32
        i = index
        while i < lines.size && lines[i].strip.empty?
          i += 1
        end
        i
      end

      private def render_paragraph(lines : Array(String), start : Int32, io : IO) : Int32
        parts = [] of String
        i = start
        while i < lines.size
          line = lines[i]
          break if line.strip.empty?
          if i > start && (fence_open(line) || tabs_open(line) || parse_heading(line) || horizontal_rule?(line) || quote_line?(line) || list_item(line) || table_at?(lines, i))
            break
          end
          parts << line.strip
          i += 1
        end
        io << "<p>" << render_inline(parts.join(" ")) << "</p>\n"
        i
      end
    end

    # Inline spans: code, autolinks, images, links (inline + reference),
    # footnotes, bold, strikethrough, italic. Code spans and generated tags
    # are placeholder-protected so URLs and code stay untouched.
    private module Inline
      CODE_MARK = "\u0000C"
      TAG_MARK  = "\u0000T"
      END_MARK  = "\u0000"

      def self.render(text : String, state : DocumentState = DocumentState.new) : String
        codes = [] of String
        tags = [] of String
        safe = extract_code(text, codes)
        safe = extract_autolinks(safe, tags)
        safe = Markdown.escape(safe)
        safe = extract_images(safe, tags)
        safe = extract_ref_images(safe, tags, state)
        safe = extract_links(safe, tags)
        safe = extract_footnotes(safe, tags, state)
        safe = extract_ref_links(safe, tags, state)
        safe = format_emphasis(safe)
        safe = restore_tags(safe, tags)
        restore_code(safe, codes)
      end

      # Strips inline Markdown markers for plain heading/TOC text and slugs.
      def self.plain_text(text : String) : String
        stripped = text.gsub(/!\[([^\]]*)\]\([^)]+\)/, "\\1")
        stripped = stripped.gsub(/\[([^\]]+)\]\([^)]+\)/, "\\1")
        stripped = stripped.gsub(/\[([^\]]+)\]\[[^\]]*\]/, "\\1")
        stripped = stripped.gsub(/\[\^[A-Za-z0-9_-]+\]/, "")
        stripped = stripped.gsub(/`+([^`]+)`+/, "\\1")
        stripped = stripped.gsub(/\*\*([^*]+)\*\*/, "\\1")
        stripped = stripped.gsub(/__([^_]+)__/, "\\1")
        stripped = stripped.gsub(/~~([^~]+)~~/, "\\1")
        stripped = stripped.gsub(/\*([^*]+)\*/, "\\1")
        stripped = stripped.gsub(/(?<![A-Za-z0-9_])_([^_]+)_(?![A-Za-z0-9_])/, "\\1")
        stripped.strip
      end

      private def self.extract_code(text : String, codes : Array(String)) : String
        out = IO::Memory.new
        i = 0
        while i < text.size
          if text[i] == '`'
            run_start = i
            while i < text.size && text[i] == '`'
              i += 1
            end
            ticks = i - run_start
            delim = "`" * ticks
            close = find_closing_ticks(text, i, ticks)
            if close
              inner = text[i...close]
              if inner.size >= 2 && inner.starts_with?(' ') && inner.ends_with?(' ') && !inner.strip.empty?
                inner = inner[1...-1]
              end
              codes << inner
              out << CODE_MARK << (codes.size - 1) << END_MARK
              i = close + ticks
            else
              out << delim
            end
          else
            out << text[i]
            i += 1
          end
        end
        out.to_s
      end

      private def self.extract_autolinks(text : String, tags : Array(String)) : String
        result = text.gsub(/<(https?:\/\/[^\s<>]+)>/) do |_, match|
          url = Markdown.escape(match[1])
          tags << "<a href=\"#{url}\">#{url}</a>"
          "#{TAG_MARK}#{tags.size - 1}#{END_MARK}"
        end
        result.gsub(/<([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})>/) do |_, match|
          email = Markdown.escape(match[1])
          tags << "<a href=\"mailto:#{email}\">#{email}</a>"
          "#{TAG_MARK}#{tags.size - 1}#{END_MARK}"
        end
      end

      private def self.find_closing_ticks(text : String, start : Int32, ticks : Int32) : Int32?
        i = start
        while i < text.size
          if text[i] == '`'
            run_start = i
            while i < text.size && text[i] == '`'
              i += 1
            end
            return run_start if (i - run_start) == ticks
          else
            i += 1
          end
        end
        nil
      end

      private def self.extract_images(text : String, tags : Array(String)) : String
        text.gsub(/!\[([^\]]*)\]\(([^)\s]+)(?:\s+&quot;([^&]*)&quot;)?\)/) do |_, match|
          alt, src, title = match[1], match[2], match[3]?
          tag = "<img src=\"#{src}\" alt=\"#{alt}\""
          tag += " title=\"#{title}\"" if title
          tag += ">"
          tags << tag
          "#{TAG_MARK}#{tags.size - 1}#{END_MARK}"
        end
      end

      private def self.extract_ref_images(text : String, tags : Array(String), state : DocumentState) : String
        return text if state.references.empty?
        text.gsub(/!\[([^\]]*)\]\[([^\]]*)\]/) do |full, match|
          alt = match[1]
          ref_key = (match[2].empty? ? alt : match[2]).strip.downcase.gsub(/\s+/, " ")
          if target = state.references[ref_key]?
            src = Markdown.escape(target[0])
            tag = "<img src=\"#{src}\" alt=\"#{alt}\""
            if title = target[1]
              tag += " title=\"#{Markdown.escape(title)}\""
            end
            tag += ">"
            tags << tag
            "#{TAG_MARK}#{tags.size - 1}#{END_MARK}"
          else
            full
          end
        end
      end

      private def self.extract_links(text : String, tags : Array(String)) : String
        text.gsub(/\[([^\]]+)\]\(([^)\s]+)(?:\s+&quot;([^&]*)&quot;)?\)/) do |_, match|
          label, href, title = format_emphasis(match[1]), match[2], match[3]?
          tag = "<a href=\"#{href}\""
          tag += " title=\"#{title}\"" if title
          tag += ">#{label}</a>"
          tags << tag
          "#{TAG_MARK}#{tags.size - 1}#{END_MARK}"
        end
      end

      private def self.extract_footnotes(text : String, tags : Array(String), state : DocumentState) : String
        return text if state.footnote_defs.empty?
        text.gsub(/\[\^([A-Za-z0-9_-]+)\]/) do |full, match|
          if num = state.use_footnote(match[1])
            tags << "<sup class=\"footnote-ref\"><a href=\"#fn-#{num}\" id=\"fnref-#{num}\">#{num}</a></sup>"
            "#{TAG_MARK}#{tags.size - 1}#{END_MARK}"
          else
            full
          end
        end
      end

      private def self.extract_ref_links(text : String, tags : Array(String), state : DocumentState) : String
        return text if state.references.empty?
        step1 = text.gsub(/\[([^\]]+)\]\[([^\]]*)\]/) do |full, match|
          raw_label = match[1]
          ref_key = (match[2].empty? ? raw_label : match[2]).strip.downcase.gsub(/\s+/, " ")
          if target = state.references[ref_key]?
            href = Markdown.escape(target[0])
            label = format_emphasis(raw_label)
            tag = "<a href=\"#{href}\""
            if title = target[1]
              tag += " title=\"#{Markdown.escape(title)}\""
            end
            tag += ">#{label}</a>"
            tags << tag
            "#{TAG_MARK}#{tags.size - 1}#{END_MARK}"
          else
            full
          end
        end
        step1.gsub(/\[([^\]]+)\]/) do |full, match|
          raw_label = match[1]
          ref_key = raw_label.strip.downcase.gsub(/\s+/, " ")
          if target = state.references[ref_key]?
            href = Markdown.escape(target[0])
            label = format_emphasis(raw_label)
            tag = "<a href=\"#{href}\""
            if title = target[1]
              tag += " title=\"#{Markdown.escape(title)}\""
            end
            tag += ">#{label}</a>"
            tags << tag
            "#{TAG_MARK}#{tags.size - 1}#{END_MARK}"
          else
            full
          end
        end
      end

      private def self.format_emphasis(text : String) : String
        result = text.gsub(/\*\*([^*]+)\*\*/) { |_, m| "<strong>#{m[1]}</strong>" }
        result = result.gsub(/__([^_]+)__/) { |_, m| "<strong>#{m[1]}</strong>" }
        result = result.gsub(/~~([^~]+)~~/) { |_, m| "<del>#{m[1]}</del>" }
        result = result.gsub(/\*([^*]+)\*/) { |_, m| "<em>#{m[1]}</em>" }
        result.gsub(/(?<![A-Za-z0-9_])_([^_]+)_(?![A-Za-z0-9_])/) { |_, m| "<em>#{m[1]}</em>" }
      end

      private def self.restore_tags(text : String, tags : Array(String)) : String
        result = text
        tags.each_with_index do |tag, index|
          result = result.gsub("#{TAG_MARK}#{index}#{END_MARK}", tag)
        end
        result
      end

      private def self.restore_code(text : String, codes : Array(String)) : String
        result = text
        codes.each_with_index do |code, index|
          result = result.gsub("#{CODE_MARK}#{index}#{END_MARK}", "<code>#{Markdown.escape(code)}</code>")
        end
        result
      end
    end
  end
end
