# Plombir::Markdown::Highlighter provides zero-dependency, build-time
# syntax highlighting for common documentation languages
# (see `docs/adr/013-syntax-highlighting.md`).
#
# Output uses a small fixed set of `.hl-*` token classes (`hl-k` keyword,
# `hl-s` string, `hl-c` comment, `hl-n` number/literal, `hl-t` type/tag,
# `hl-p` property/key, `hl-v` variable/flag, `hl-a` diff add, `hl-d`
# diff delete). Every character is HTML-escaped, and stripping the span
# tags always reproduces the input byte-for-byte.
module Plombir
  module Markdown
    module Highlighter
      SHELL_KEYWORDS = Set{
        "if", "then", "else", "elif", "fi", "for", "in", "do", "done",
        "while", "until", "case", "esac", "function", "return", "local",
        "export", "readonly", "unset", "set", "shift", "exit", "source",
        "sudo", "exec", "eval", "trap",
      }

      DOCKER_KEYWORDS = Set{
        "FROM", "RUN", "CMD", "LABEL", "EXPOSE", "ENV", "ADD", "COPY",
        "ENTRYPOINT", "VOLUME", "USER", "WORKDIR", "ARG", "ONBUILD",
        "STOPSIGNAL", "HEALTHCHECK", "SHELL", "AS",
      }

      CRYSTAL_KEYWORDS = Set{
        "abstract", "alias", "as", "begin", "break", "case", "class", "def",
        "do", "else", "elsif", "end", "ensure", "enum", "extend", "false",
        "for", "fun", "getter", "if", "in", "include", "lib", "macro",
        "module", "next", "nil", "of", "out", "private", "property",
        "protected", "raise", "require", "rescue", "return", "self",
        "setter", "struct", "super", "then", "true", "type", "typeof",
        "union", "unless", "until", "when", "while", "with", "yield",
      }

      JS_KEYWORDS = Set{
        "async", "await", "break", "case", "catch", "class", "const",
        "continue", "default", "delete", "do", "else", "enum", "export",
        "extends", "false", "finally", "for", "from", "function", "if",
        "implements", "import", "in", "instanceof", "interface", "let",
        "new", "null", "of", "private", "protected", "public", "readonly",
        "return", "static", "super", "switch", "this", "throw", "true",
        "try", "type", "typeof", "undefined", "var", "void", "while", "yield",
      }

      SQL_KEYWORDS = Set{
        "SELECT", "FROM", "WHERE", "INSERT", "INTO", "VALUES", "UPDATE",
        "SET", "DELETE", "CREATE", "ALTER", "DROP", "TABLE", "INDEX",
        "VIEW", "JOIN", "INNER", "LEFT", "RIGHT", "OUTER", "ON", "AS",
        "AND", "OR", "NOT", "NULL", "IS", "IN", "LIKE", "ORDER", "BY",
        "GROUP", "HAVING", "LIMIT", "OFFSET", "DISTINCT", "PRIMARY", "KEY",
        "FOREIGN", "REFERENCES", "DEFAULT", "UNIQUE", "CHECK", "CONSTRAINT",
        "BEGIN", "COMMIT", "ROLLBACK", "TRANSACTION", "RETURNING", "WITH",
        "CASE", "WHEN", "THEN", "ELSE", "END", "TRUE", "FALSE", "ASC", "DESC",
      }

      NGINX_KEYWORDS = Set{
        "server", "location", "http", "events", "upstream", "stream",
        "listen", "server_name", "root", "index", "try_files", "proxy_pass",
        "proxy_set_header", "proxy_http_version", "proxy_read_timeout",
        "ssl_certificate", "ssl_certificate_key", "ssl_protocols",
        "add_header", "return", "rewrite", "include", "error_page",
        "access_log", "error_log", "gzip", "gzip_types", "client_max_body_size",
        "worker_processes", "worker_connections", "if", "set", "expires",
      }

      CADDY_KEYWORDS = Set{
        "reverse_proxy", "file_server", "encode", "tls", "header", "handle",
        "handle_path", "route", "root", "redir", "respond", "rewrite",
        "try_files", "log", "import", "basic_auth", "request_body", "uri",
      }

      HTTP_METHODS = Set{"GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"}

      SUPPORTED = Set{
        "sh", "bash", "shell", "zsh", "console", "curl",
        "yaml", "yml",
        "json", "jsonc",
        "toml", "ini", "env", "dotenv", "systemd", "service",
        "dockerfile", "docker",
        "nginx", "conf",
        "caddy", "caddyfile",
        "http",
        "crystal", "cr", "ruby", "rb",
        "js", "javascript", "ts", "typescript",
        "html", "xml", "svg",
        "css",
        "sql",
        "diff", "patch",
      }

      # Returns true when *language* has a built-in tokenizer.
      def self.supported?(language : String) : Bool
        SUPPORTED.includes?(language.downcase)
      end

      # Highlights *code* for *language* as safe HTML with `.hl-*` spans.
      # Unknown languages return `Markdown.escape(code)` unchanged.
      #
      # ```
      # Plombir::Markdown::Highlighter.highlight("true", "json")
      # # => "<span class=\"hl-n\">true</span>"
      # ```
      def self.highlight(code : String, language : String) : String
        case language.downcase
        when "sh", "bash", "shell", "zsh", "console", "curl"
          highlight_shell(code)
        when "yaml", "yml"
          highlight_yaml(code)
        when "json", "jsonc"
          highlight_json(code)
        when "toml", "ini", "env", "dotenv", "systemd", "service"
          highlight_toml_env(code)
        when "dockerfile", "docker"
          highlight_dockerfile(code)
        when "nginx", "conf"
          highlight_nginx(code)
        when "caddy", "caddyfile"
          highlight_caddy(code)
        when "http"
          highlight_http(code)
        when "crystal", "cr", "ruby", "rb"
          highlight_crystal(code)
        when "js", "javascript", "ts", "typescript"
          highlight_js(code)
        when "html", "xml", "svg"
          highlight_html(code)
        when "css"
          highlight_css(code)
        when "sql"
          highlight_sql(code)
        when "diff", "patch"
          highlight_diff(code)
        else
          Markdown.escape(code)
        end
      end

      private def self.span(cls : String, text : String, io : IO) : Nil
        io << "<span class=\"hl-" << cls << "\">" << Markdown.escape(text) << "</span>"
      end

      private def self.each_line_preserving_newlines(code : String, io : IO, &) : Nil
        lines = code.split('\n')
        lines.each_with_index do |line, idx|
          yield line
          io << '\n' if idx < lines.size - 1
        end
      end

      private def self.highlight_diff(code : String) : String
        String.build do |io|
          each_line_preserving_newlines(code, io) do |line|
            if line.starts_with?("@@")
              span("t", line, io)
            elsif line.starts_with?("+++") || line.starts_with?("---")
              span("c", line, io)
            elsif line.starts_with?("+")
              span("a", line, io)
            elsif line.starts_with?("-")
              span("d", line, io)
            else
              io << Markdown.escape(line)
            end
          end
        end
      end

      private def self.highlight_shell(code : String) : String
        String.build do |io|
          each_line_preserving_newlines(code, io) do |line|
            highlight_shell_line(line, io)
          end
        end
      end

      private def self.highlight_shell_line(line : String, io : IO) : Nil
        i = 0
        at_command = true
        while i < line.size
          ch = line[i]
          if ch == '#' && (i == 0 || line[i - 1].whitespace?)
            span("c", line[i..], io)
            return
          elsif ch == '"' || ch == '\''
            end_idx = scan_quoted(line, i, ch, escape: ch == '"')
            span("s", line[i...end_idx], io)
            i = end_idx
            at_command = false
          elsif ch == '$'
            end_idx = scan_shell_var(line, i)
            span("v", line[i...end_idx], io)
            i = end_idx
            at_command = false
          elsif ch == '-' && (i == 0 || line[i - 1].whitespace?) && i + 1 < line.size && (line[i + 1].alphanumeric? || line[i + 1] == '-')
            end_idx = i + 1
            while end_idx < line.size && !line[end_idx].whitespace? && line[end_idx] != '='
              end_idx += 1
            end
            span("v", line[i...end_idx], io)
            i = end_idx
            at_command = false
          elsif word_char?(ch)
            end_idx = i
            while end_idx < line.size && (word_char?(line[end_idx]) || line[end_idx] == '-')
              end_idx += 1
            end
            word = line[i...end_idx]
            if end_idx < line.size && line[end_idx] == '=' && at_command
              span("p", word, io)
            elsif SHELL_KEYWORDS.includes?(word)
              span("k", word, io)
              at_command = word != "export" && word != "local" ? true : false
            elsif at_command && word == "true" || at_command && word == "false"
              span("n", word, io)
              at_command = false
            else
              io << Markdown.escape(word)
              at_command = false
            end
            i = end_idx
          else
            if ch == '|' || ch == ';' || ch == '&'
              at_command = true
            elsif !ch.whitespace?
              at_command = false
            end
            io << Markdown.escape(ch.to_s)
            i += 1
          end
        end
      end

      private def self.highlight_yaml(code : String) : String
        String.build do |io|
          each_line_preserving_newlines(code, io) do |line|
            highlight_yaml_line(line, io)
          end
        end
      end

      private def self.highlight_yaml_line(line : String, io : IO) : Nil
        trimmed = line.lstrip
        if trimmed.starts_with?('#')
          io << line[0...(line.size - trimmed.size)]
          span("c", trimmed, io)
          return
        end
        if trimmed == "---" || trimmed == "..."
          span("t", line, io)
          return
        end

        if match = line.match(/^(\s*(?:-\s+)?)([A-Za-z0-9_.\-\/]+)(\s*:)(\s*(.*))$/)
          io << Markdown.escape(match[1])
          span("p", match[2], io)
          io << Markdown.escape(match[3])
          rest = match[4]
          highlight_yaml_value(rest, io) unless rest.empty?
        elsif match = line.match(/^(\s*-\s+)(.*)$/)
          io << Markdown.escape(match[1])
          highlight_yaml_value(match[2], io)
        else
          highlight_yaml_value(line, io)
        end
      end

      private def self.highlight_yaml_value(text : String, io : IO) : Nil
        i = 0
        while i < text.size
          ch = text[i]
          if ch == '#' && (i == 0 || text[i - 1].whitespace?)
            span("c", text[i..], io)
            return
          elsif ch == '"' || ch == '\''
            end_idx = scan_quoted(text, i, ch, escape: ch == '"')
            span("s", text[i...end_idx], io)
            i = end_idx
          elsif (ch == '&' || ch == '*') && i + 1 < text.size && word_char?(text[i + 1])
            end_idx = i + 1
            while end_idx < text.size && (word_char?(text[end_idx]) || text[end_idx] == '-')
              end_idx += 1
            end
            span("v", text[i...end_idx], io)
            i = end_idx
          elsif !ch.whitespace? && ch != '[' && ch != ']' && ch != '{' && ch != '}' && ch != ','
            end_idx = i
            while end_idx < text.size && !text[end_idx].whitespace? && text[end_idx] != ',' && text[end_idx] != ']' && text[end_idx] != '}'
              end_idx += 1
            end
            tok = text[i...end_idx]
            if tok == "true" || tok == "false" || tok == "null" || tok == "~" || numeric_literal?(tok)
              span("n", tok, io)
            else
              io << Markdown.escape(tok)
            end
            i = end_idx
          else
            io << Markdown.escape(ch.to_s)
            i += 1
          end
        end
      end

      private def self.highlight_json(code : String) : String
        String.build do |io|
          i = 0
          while i < code.size
            ch = code[i]
            if ch == '/' && i + 1 < code.size && code[i + 1] == '/'
              end_idx = code.index('\n', i) || code.size
              span("c", code[i...end_idx], io)
              i = end_idx
            elsif ch == '"'
              end_idx = scan_quoted(code, i, '"', escape: true)
              look = end_idx
              while look < code.size && (code[look] == ' ' || code[look] == '\t')
                look += 1
              end
              cls = (look < code.size && code[look] == ':') ? "p" : "s"
              span(cls, code[i...end_idx], io)
              i = end_idx
            elsif ch.ascii_number? || (ch == '-' && i + 1 < code.size && code[i + 1].ascii_number?)
              end_idx = scan_number(code, i)
              span("n", code[i...end_idx], io)
              i = end_idx
            elsif ch.ascii_letter?
              end_idx = i
              while end_idx < code.size && code[end_idx].ascii_letter?
                end_idx += 1
              end
              word = code[i...end_idx]
              if word == "true" || word == "false" || word == "null"
                span("n", word, io)
              else
                io << Markdown.escape(word)
              end
              i = end_idx
            else
              io << Markdown.escape(ch.to_s)
              i += 1
            end
          end
        end
      end

      private def self.highlight_toml_env(code : String) : String
        String.build do |io|
          each_line_preserving_newlines(code, io) do |line|
            trimmed = line.lstrip
            if trimmed.starts_with?('#') || trimmed.starts_with?(';')
              io << line[0...(line.size - trimmed.size)]
              span("c", trimmed, io)
            elsif trimmed.starts_with?('[') && trimmed.rstrip.ends_with?(']')
              span("t", line, io)
            elsif match = line.match(/^(\s*(?:export\s+)?)([A-Za-z0-9_.\-]+)(\s*=\s*)(.*)$/)
              prefix = match[1]
              if prefix.includes?("export")
                lead = prefix.sub(/export\s+$/, "")
                io << Markdown.escape(lead)
                span("k", "export", io)
                io << " "
              else
                io << Markdown.escape(prefix)
              end
              span("p", match[2], io)
              io << Markdown.escape(match[3])
              highlight_yaml_value(match[4], io)
            else
              io << Markdown.escape(line)
            end
          end
        end
      end

      private def self.highlight_dockerfile(code : String) : String
        String.build do |io|
          each_line_preserving_newlines(code, io) do |line|
            trimmed = line.lstrip
            if trimmed.starts_with?('#')
              io << line[0...(line.size - trimmed.size)]
              span("c", trimmed, io)
            elsif match = line.match(/^(\s*)([A-Za-z]+)(\s+.*)?$/)
              if DOCKER_KEYWORDS.includes?(match[2].upcase)
                io << Markdown.escape(match[1])
                span("k", match[2], io)
                rest = match[3]? || ""
                highlight_shell_line(rest, io) unless rest.empty?
              else
                highlight_shell_line(line, io)
              end
            else
              highlight_shell_line(line, io)
            end
          end
        end
      end

      private def self.highlight_nginx(code : String) : String
        String.build do |io|
          each_line_preserving_newlines(code, io) do |line|
            i = 0
            while i < line.size
              ch = line[i]
              if ch == '#'
                span("c", line[i..], io)
                break
              elsif ch == '"' || ch == '\''
                end_idx = scan_quoted(line, i, ch, escape: true)
                span("s", line[i...end_idx], io)
                i = end_idx
              elsif ch == '$'
                end_idx = scan_shell_var(line, i)
                span("v", line[i...end_idx], io)
                i = end_idx
              elsif word_char?(ch)
                end_idx = i
                while end_idx < line.size && word_char?(line[end_idx])
                  end_idx += 1
                end
                word = line[i...end_idx]
                if NGINX_KEYWORDS.includes?(word)
                  span("k", word, io)
                elsif numeric_unit?(word) || word == "on" || word == "off"
                  span("n", word, io)
                else
                  io << Markdown.escape(word)
                end
                i = end_idx
              else
                io << Markdown.escape(ch.to_s)
                i += 1
              end
            end
          end
        end
      end

      private def self.highlight_caddy(code : String) : String
        String.build do |io|
          each_line_preserving_newlines(code, io) do |line|
            i = 0
            while i < line.size
              ch = line[i]
              if ch == '#'
                span("c", line[i..], io)
                break
              elsif ch == '"' || ch == '\''
                end_idx = scan_quoted(line, i, ch, escape: true)
                span("s", line[i...end_idx], io)
                i = end_idx
              elsif ch == '{' && i + 1 < line.size && (line[i + 1].ascii_letter? || line[i + 1] == '$')
                close = line.index('}', i + 1)
                if close
                  span("v", line[i..close], io)
                  i = close + 1
                else
                  io << "{"
                  i += 1
                end
              elsif word_char?(ch)
                end_idx = i
                while end_idx < line.size && (word_char?(line[end_idx]) || line[end_idx] == '-')
                  end_idx += 1
                end
                word = line[i...end_idx]
                if CADDY_KEYWORDS.includes?(word)
                  span("k", word, io)
                else
                  io << Markdown.escape(word)
                end
                i = end_idx
              else
                io << Markdown.escape(ch.to_s)
                i += 1
              end
            end
          end
        end
      end

      private def self.highlight_http(code : String) : String
        String.build do |io|
          lines = code.split('\n')
          in_body = false
          lines.each_with_index do |line, idx|
            if in_body
              body_rest = lines[idx..].join("\n")
              trimmed = body_rest.lstrip
              if trimmed.starts_with?('{') || trimmed.starts_with?('[')
                io << highlight_json(body_rest)
              else
                io << Markdown.escape(body_rest)
              end
              break
            elsif line.empty?
              in_body = true
            elsif idx == 0 && (req = line.match(/^([A-Z]+)(\s+)(\S+)(\s+)(HTTP\/\S+)$/)) && HTTP_METHODS.includes?(req[1])
              span("k", req[1], io)
              io << req[2]
              span("s", req[3], io)
              io << req[4]
              span("t", req[5], io)
            elsif idx == 0 && (res = line.match(/^(HTTP\/\S+)(\s+)(\d{3})(.*)$/))
              span("t", res[1], io)
              io << res[2]
              span("n", res[3], io)
              io << Markdown.escape(res[4])
            elsif hdr = line.match(/^([A-Za-z0-9-]+)(:\s*)(.*)$/)
              span("p", hdr[1], io)
              io << Markdown.escape(hdr[2])
              span("s", hdr[3], io)
            else
              io << Markdown.escape(line)
            end
            io << '\n' if idx < lines.size - 1
          end
        end
      end

      private def self.highlight_crystal(code : String) : String
        String.build do |io|
          i = 0
          while i < code.size
            ch = code[i]
            if ch == '#'
              end_idx = code.index('\n', i) || code.size
              span("c", code[i...end_idx], io)
              i = end_idx
            elsif ch == '"' || ch == '\''
              end_idx = scan_quoted(code, i, ch, escape: true)
              span("s", code[i...end_idx], io)
              i = end_idx
            elsif ch == ':' && i + 1 < code.size && (code[i + 1].ascii_letter? || code[i + 1] == '_') && (i == 0 || !word_char?(code[i - 1]))
              end_idx = i + 1
              while end_idx < code.size && word_char?(code[end_idx])
                end_idx += 1
              end
              span("v", code[i...end_idx], io)
              i = end_idx
            elsif ch == '@' && i + 1 < code.size && (code[i + 1].ascii_letter? || code[i + 1] == '_' || code[i + 1] == '@')
              end_idx = i + 1
              end_idx += 1 if end_idx < code.size && code[end_idx] == '@'
              while end_idx < code.size && word_char?(code[end_idx])
                end_idx += 1
              end
              span("v", code[i...end_idx], io)
              i = end_idx
            elsif ch.ascii_number? && (i == 0 || !word_char?(code[i - 1]))
              end_idx = scan_number(code, i)
              span("n", code[i...end_idx], io)
              i = end_idx
            elsif ch.ascii_letter? || ch == '_'
              end_idx = i
              while end_idx < code.size && word_char?(code[end_idx])
                end_idx += 1
              end
              word = code[i...end_idx]
              if word == "true" || word == "false" || word == "nil"
                span("n", word, io)
              elsif CRYSTAL_KEYWORDS.includes?(word)
                span("k", word, io)
              elsif word[0].ascii_uppercase?
                span("t", word, io)
              else
                io << Markdown.escape(word)
              end
              i = end_idx
            else
              io << Markdown.escape(ch.to_s)
              i += 1
            end
          end
        end
      end

      private def self.highlight_js(code : String) : String
        String.build do |io|
          i = 0
          while i < code.size
            ch = code[i]
            if ch == '/' && i + 1 < code.size && code[i + 1] == '/'
              end_idx = code.index('\n', i) || code.size
              span("c", code[i...end_idx], io)
              i = end_idx
            elsif ch == '/' && i + 1 < code.size && code[i + 1] == '*'
              close = code.index("*/", i + 2)
              end_idx = close ? close + 2 : code.size
              span("c", code[i...end_idx], io)
              i = end_idx
            elsif ch == '"' || ch == '\'' || ch == '`'
              end_idx = scan_quoted(code, i, ch, escape: true)
              span("s", code[i...end_idx], io)
              i = end_idx
            elsif ch.ascii_number? && (i == 0 || !word_char?(code[i - 1]))
              end_idx = scan_number(code, i)
              span("n", code[i...end_idx], io)
              i = end_idx
            elsif ch.ascii_letter? || ch == '_' || ch == '$'
              end_idx = i
              while end_idx < code.size && (word_char?(code[end_idx]) || code[end_idx] == '$')
                end_idx += 1
              end
              word = code[i...end_idx]
              if word == "true" || word == "false" || word == "null" || word == "undefined"
                span("n", word, io)
              elsif JS_KEYWORDS.includes?(word)
                span("k", word, io)
              elsif word[0].ascii_uppercase?
                span("t", word, io)
              else
                io << Markdown.escape(word)
              end
              i = end_idx
            else
              io << Markdown.escape(ch.to_s)
              i += 1
            end
          end
        end
      end

      private def self.highlight_html(code : String) : String
        String.build do |io|
          i = 0
          while i < code.size
            if code[i..].starts_with?("<!--")
              close = code.index("-->", i + 4)
              end_idx = close ? close + 3 : code.size
              span("c", code[i...end_idx], io)
              i = end_idx
            elsif code[i] == '<'
              close = find_tag_close(code, i)
              if close
                highlight_html_tag(code[i..close], io)
                i = close + 1
              else
                io << Markdown.escape("<")
                i += 1
              end
            else
              io << Markdown.escape(code[i].to_s)
              i += 1
            end
          end
        end
      end

      private def self.highlight_html_tag(tag : String, io : IO) : Nil
        if tag.starts_with?("<!")
          span("c", tag, io)
          return
        end
        i = 0
        io << Markdown.escape("<")
        i += 1
        if i < tag.size && tag[i] == '/'
          io << "/"
          i += 1
        end
        name_start = i
        while i < tag.size && (tag[i].alphanumeric? || tag[i] == '-' || tag[i] == ':')
          i += 1
        end
        span("t", tag[name_start...i], io) if i > name_start

        while i < tag.size
          ch = tag[i]
          if ch == '>' || (ch == '/' && i + 1 == tag.size - 1 && tag[i + 1] == '>')
            io << Markdown.escape(tag[i..])
            return
          elsif ch == '"' || ch == '\''
            end_idx = scan_quoted(tag, i, ch, escape: false)
            span("s", tag[i...end_idx], io)
            i = end_idx
          elsif ch.ascii_letter? || ch == '_' || ch == ':'
            attr_start = i
            while i < tag.size && (tag[i].alphanumeric? || tag[i] == '-' || tag[i] == '_' || tag[i] == ':')
              i += 1
            end
            span("p", tag[attr_start...i], io)
          else
            io << Markdown.escape(ch.to_s)
            i += 1
          end
        end
      end

      private def self.highlight_css(code : String) : String
        String.build do |io|
          i = 0
          in_block = false
          while i < code.size
            ch = code[i]
            if ch == '/' && i + 1 < code.size && code[i + 1] == '*'
              close = code.index("*/", i + 2)
              end_idx = close ? close + 2 : code.size
              span("c", code[i...end_idx], io)
              i = end_idx
            elsif ch == '"' || ch == '\''
              end_idx = scan_quoted(code, i, ch, escape: true)
              span("s", code[i...end_idx], io)
              i = end_idx
            elsif ch == '{'
              in_block = true
              io << "{"
              i += 1
            elsif ch == '}'
              in_block = false
              io << "}"
              i += 1
            elsif ch == '@'
              end_idx = i + 1
              while end_idx < code.size && (code[end_idx].alphanumeric? || code[end_idx] == '-')
                end_idx += 1
              end
              span("k", code[i...end_idx], io)
              i = end_idx
            elsif in_block && (ch.ascii_letter? || ch == '-')
              end_idx = i
              while end_idx < code.size && (code[end_idx].alphanumeric? || code[end_idx] == '-')
                end_idx += 1
              end
              word = code[i...end_idx]
              look = end_idx
              while look < code.size && code[look] == ' '
                look += 1
              end
              if look < code.size && code[look] == ':'
                span("p", word, io)
              else
                io << Markdown.escape(word)
              end
              i = end_idx
            elsif in_block && ch == '#' && i + 1 < code.size && code[i + 1].hex?
              end_idx = i + 1
              while end_idx < code.size && code[end_idx].hex?
                end_idx += 1
              end
              span("n", code[i...end_idx], io)
              i = end_idx
            elsif in_block && ch.ascii_number?
              end_idx = i
              while end_idx < code.size && (code[end_idx].alphanumeric? || code[end_idx] == '.' || code[end_idx] == '%')
                end_idx += 1
              end
              span("n", code[i...end_idx], io)
              i = end_idx
            else
              io << Markdown.escape(ch.to_s)
              i += 1
            end
          end
        end
      end

      private def self.highlight_sql(code : String) : String
        String.build do |io|
          i = 0
          while i < code.size
            ch = code[i]
            if ch == '-' && i + 1 < code.size && code[i + 1] == '-'
              end_idx = code.index('\n', i) || code.size
              span("c", code[i...end_idx], io)
              i = end_idx
            elsif ch == '\'' || ch == '"'
              end_idx = scan_quoted(code, i, ch, escape: true)
              span("s", code[i...end_idx], io)
              i = end_idx
            elsif ch.ascii_number? && (i == 0 || !word_char?(code[i - 1]))
              end_idx = scan_number(code, i)
              span("n", code[i...end_idx], io)
              i = end_idx
            elsif ch.ascii_letter? || ch == '_'
              end_idx = i
              while end_idx < code.size && word_char?(code[end_idx])
                end_idx += 1
              end
              word = code[i...end_idx]
              if SQL_KEYWORDS.includes?(word.upcase)
                span("k", word, io)
              else
                io << Markdown.escape(word)
              end
              i = end_idx
            else
              io << Markdown.escape(ch.to_s)
              i += 1
            end
          end
        end
      end

      private def self.scan_quoted(text : String, start : Int32, quote : Char, escape : Bool) : Int32
        i = start + 1
        while i < text.size
          ch = text[i]
          if escape && ch == '\\' && i + 1 < text.size
            i += 2
            next
          end
          if ch == quote
            return i + 1
          end
          i += 1
        end
        text.size
      end

      private def self.scan_shell_var(text : String, start : Int32) : Int32
        i = start + 1
        return i if i >= text.size
        if text[i] == '{'
          close = text.index('}', i + 1)
          return close ? close + 1 : text.size
        end
        while i < text.size && word_char?(text[i])
          i += 1
        end
        i
      end

      private def self.scan_number(text : String, start : Int32) : Int32
        i = start
        i += 1 if i < text.size && text[i] == '-'
        while i < text.size && (text[i].alphanumeric? || text[i] == '.' || text[i] == '_')
          i += 1
        end
        i
      end

      private def self.find_tag_close(text : String, start : Int32) : Int32?
        i = start + 1
        quote : Char? = nil
        while i < text.size
          ch = text[i]
          if quote
            quote = nil if ch == quote
          elsif ch == '"' || ch == '\''
            quote = ch
          elsif ch == '>'
            return i
          end
          i += 1
        end
        nil
      end

      private def self.word_char?(ch : Char) : Bool
        ch.alphanumeric? || ch == '_'
      end

      private def self.numeric_literal?(tok : String) : Bool
        tok.matches?(/\A-?\d+(?:\.\d+)?\z/)
      end

      private def self.numeric_unit?(tok : String) : Bool
        tok.matches?(/\A\d+[a-zA-Z]*\z/)
      end
    end
  end
end
