# Plombir::Markdown renders a zero-dependency documentation-ready
# CommonMark/GFM subset to HTML and extracts section headings for TOCs
# (see `docs/adr/001-markdown-renderer.md` and `docs/adr/012-docs-markdown.md`).
#
# Supported blocks: headings (`h1`–`h6`, with automatic unique `id` slugs on
# `h2`–`h6`), paragraphs, fenced code blocks (`` ``` `` / `~~~`, preserving
# blank lines and optional `title="..."`), GFM tables with column alignment,
# GitHub-style callouts (`> [!NOTE|TIP|IMPORTANT|WARNING|CAUTION]`),
# blockquotes, nested ordered/unordered lists, task lists, and horizontal
# rules. Supported inline spans: code, images, links, bold, italic, and
# strikethrough. Raw HTML is always escaped, never injected.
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
      renderer = Renderer.new(source)
      html = renderer.render
      Result.new(html, renderer.headings)
    end

    # Escapes `&`, `<`, `>`, and `"` for safe HTML output.
    def self.escape(text : String) : String
      text.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub("\"", "&quot;")
    end

    private class Renderer
      CALLOUT_KINDS = {"note", "tip", "important", "warning", "caution"}

      getter headings : Array(Heading)

      def initialize(
        @source : String,
        @used_ids : Set(String) = Set(String).new,
        @collect_headings : Bool = true,
      )
        @headings = [] of Heading
      end

      def render : String
        lines = @source.gsub("\r\n", "\n").gsub('\r', '\n').split('\n')
        String.build do |io|
          i = 0
          while i < lines.size
            if lines[i].strip.empty?
              i += 1
              next
            end

            if fence = fence_open(lines[i])
              i = render_fenced(lines, i, fence, io)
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
        end
      end

      private def parse_heading(line : String) : Tuple(Int32, String)?
        match = line.match(/^\s{0,3}(\#{1,6})\s+(.+?)(?:\s+\#+\s*)?$/)
        return nil unless match
        {match[1].size, match[2].strip}
      end

      private def render_heading(level : Int32, raw_text : String, io : IO) : Nil
        if level == 1
          io << "<h1>" << Inline.render(raw_text) << "</h1>\n"
          return
        end

        plain = Inline.plain_text(raw_text)
        id = unique_id(Utils.slugify(plain))
        @headings << Heading.new(level, plain, id) if @collect_headings
        io << "<h" << level << " id=\"" << Markdown.escape(id) << "\">" << Inline.render(raw_text) << "</h" << level << ">\n"
      end

      private def unique_id(base : String) : String
        candidate = base
        suffix = 2
        while @used_ids.includes?(candidate)
          candidate = "#{base}-#{suffix}"
          suffix += 1
        end
        @used_ids << candidate
        candidate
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
          inner_html = body_source.strip.empty? ? "" : Renderer.new(body_source, @used_ids, collect_headings: false).render
          io << "<aside class=\"callout callout-" << kind << "\">\n"
          io << "<p class=\"callout-title\">" << Inline.render(title) << "</p>\n"
          io << inner_html
          io << "</aside>\n"
        else
          inner_html = Renderer.new(inner_lines.join("\n"), @used_ids, collect_headings: false).render
          io << "<blockquote>\n" << inner_html << "</blockquote>\n"
        end
        i
      end

      private def table_at?(lines : Array(String), index : Int32) : Bool
        return false unless index + 1 < lines.size
        header = lines[index]
        delimiter = lines[index + 1]
        return false unless header.includes?('|') && delimiter.includes?('-')
        return false if fence_open(header) || parse_heading(header) || horizontal_rule?(header) || quote_line?(header)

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
          io << "<th" << align_attr(alignments[idx]) << ">" << Inline.render(cell) << "</th>\n"
        end
        io << "</tr>\n</thead>\n"

        rows = [] of Array(String)
        i = start + 2
        while i < lines.size
          line = lines[i]
          break if line.strip.empty? || !line.includes?('|')
          break if fence_open(line) || parse_heading(line) || horizontal_rule?(line) || quote_line?(line)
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
              io << "<td" << align_attr(alignments[idx]) << ">" << Inline.render(cell) << "</td>\n"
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

      private def list_item(line : String) : Tuple(Int32, Bool, String)?
        return nil if horizontal_rule?(line)
        match = line.match(/^([ \t]*)([-*+]|\d+[.)])\s+(.*)$/)
        return nil unless match
        indent = indent_width(match[1])
        ordered = match[2].matches?(/^\d+[.)]$/)
        {indent, ordered, match[3].rstrip}
      end

      private def indent_width(ws : String) : Int32
        width = 0
        ws.each_char { |ch| width += ch == '\t' ? 2 : 1 }
        width
      end

      private def render_list(lines : Array(String), start : Int32, io : IO) : Int32
        first = list_item(lines[start]).not_nil!
        base_indent, ordered, _ = first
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

          text_parts = [item[2]]
          i += 1
          nested_html = IO::Memory.new

          while i < lines.size
            if lines[i].strip.empty?
              next_idx = skip_blanks(lines, i)
              break if next_idx >= lines.size
              if nested = list_item(lines[next_idx])
                if nested[0] > base_indent
                  i = render_list(lines, next_idx, nested_html)
                  next
                end
              end
              break
            end

            if child = list_item(lines[i])
              if child[0] > base_indent
                i = render_list(lines, i, nested_html)
                next
              else
                break
              end
            end

            line_indent = indent_width(lines[i][/^([ \t]*)/])
            break if line_indent <= base_indent || fence_open(lines[i]) || parse_heading(lines[i]) || horizontal_rule?(lines[i]) || quote_line?(lines[i])
            text_parts << lines[i].strip
            i += 1
          end

          item_text = text_parts.join(" ")
          nested = nested_html.to_s
          if !ordered && (task = item_text.match(/^\[([ xX])\]\s+(.*)$/))
            checked = task[1].downcase == "x" ? " checked" : ""
            io << "<li class=\"task-list-item\"><input type=\"checkbox\"" << checked << " disabled> " << Inline.render(task[2])
          else
            io << "<li>" << Inline.render(item_text)
          end
          unless nested.empty?
            io << "\n" << nested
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
          if i > start && (fence_open(line) || parse_heading(line) || horizontal_rule?(line) || quote_line?(line) || list_item(line) || table_at?(lines, i))
            break
          end
          parts << line.strip
          i += 1
        end
        io << "<p>" << Inline.render(parts.join(" ")) << "</p>\n"
        i
      end
    end

    # Inline spans: code, images, links, bold, strikethrough, italic.
    # Code spans and generated tags are placeholder-protected so URLs and
    # code are never altered by emphasis rules.
    private module Inline
      CODE_MARK = "\u0000C"
      TAG_MARK  = "\u0000T"
      END_MARK  = "\u0000"

      def self.render(text : String) : String
        codes = [] of String
        tags = [] of String
        safe = extract_code(text, codes)
        safe = Markdown.escape(safe)
        safe = extract_images(safe, tags)
        safe = extract_links(safe, tags)
        safe = format_emphasis(safe)
        safe = restore_tags(safe, tags)
        restore_code(safe, codes)
      end

      # Strips inline Markdown markers for plain heading/TOC text and slugs.
      def self.plain_text(text : String) : String
        stripped = text.gsub(/!\[([^\]]*)\]\([^)]+\)/, "\\1")
        stripped = stripped.gsub(/\[([^\]]+)\]\([^)]+\)/, "\\1")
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
