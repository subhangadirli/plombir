# Plombir::Router::Redirects generates zero-JS static HTML redirect stubs
# from per-page `redirect_from:` frontmatter and `plombir.yml` `redirects:`
# (see `docs/adr/016-redirects.md`).
#
# Redirect stubs emit `<meta http-equiv="refresh">`, `<link rel="canonical">`,
# `<meta name="robots" content="noindex">`, and an anchor link fallback —
# working identically on every static host (Nginx, Cloudflare Pages, GitHub
# Pages, S3, containers). Redirects are excluded from `sitemap.xml`,
# `search.json`, and `rss.xml`.
module Plombir
  module Router
    # Raised when a redirect rule is malformed (e.g. redirects to itself).
    class InvalidRedirect < Exception
      getter source : String

      def initialize(@source : String, message : String)
        super(message)
      end
    end

    module Redirects
      # One validated redirect: pretty source path *from* → target *to*,
      # recording which file (*source*) declared it.
      struct Rule
        getter from : String
        getter to : String
        getter source : String

        def initialize(@from : String, @to : String, @source : String)
        end

        def output_path : String
          trimmed = @from.strip("/")
          trimmed.empty? ? "index.html" : File.join(trimmed, "index.html")
        end
      end

      # Normalizes a redirect path to `/path/` (preserving external URLs).
      def self.normalize_target(target : String) : String
        clean = target.strip
        return clean if clean.matches?(/\Ahttps?:\/\//i)
        normalize_source(clean)
      end

      # Normalizes a redirect source path to `/path/`.
      def self.normalize_source(path : String) : String
        clean = path.strip
        return "/" if clean.empty? || clean == "/"
        "/" + clean.strip("/") + "/"
      end

      # Resolves *declared* `(from, to, source)` tuples against existing
      # *occupied* URLs (`url => owner`), raising `Router::Conflict` on
      # collisions or duplicate sources and `InvalidRedirect` on loops.
      def self.resolve(
        declared : Array(Tuple(String, String, String)),
        occupied : Hash(String, String),
      ) : Array(Rule)
        owners = occupied.dup
        rules = [] of Rule

        declared.each do |(raw_from, raw_to, source)|
          from = normalize_source(raw_from)
          to = normalize_target(raw_to)
          if from == to
            raise InvalidRedirect.new(source, self_redirect_message(source, from))
          end
          if existing = owners[from]?
            raise Conflict.new(from, [existing, "redirect:#{source}"].sort)
          end
          owners[from] = "redirect:#{source}"
          rules << Rule.new(from, to, source)
        end

        rules.sort_by(&.from)
      end

      # Renders one zero-JS static HTML redirect page for *rule*.
      def self.render_html(rule : Rule, site_url : String = "") : String
        target = escape(rule.to)
        canonical = if rule.to.starts_with?("/") && !site_url.empty?
                      escape(site_url.rstrip("/") + rule.to)
                    else
                      target
                    end
        <<-HTML
        <!DOCTYPE html>
        <html lang="en">
          <head>
            <meta charset="utf-8">
            <meta name="robots" content="noindex">
            <title>Redirecting…</title>
            <link rel="canonical" href="#{canonical}">
            <meta http-equiv="refresh" content="0; url=#{target}">
          </head>
          <body>
            <p>Redirecting to <a href="#{target}">#{target}</a>.</p>
          </body>
        </html>
        HTML
      end

      # Writes every redirect stub under *output_dir*.
      def self.write(output_dir : String, rules : Array(Rule), site_url : String = "") : Nil
        rules.each do |rule|
          destination = File.join(output_dir, rule.output_path)
          Dir.mkdir_p(File.dirname(destination))
          File.write(destination, render_html(rule, site_url))
        end
      end

      private def self.escape(text : String) : String
        text.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub("\"", "&quot;").gsub("'", "&#39;")
      end

      private def self.self_redirect_message(source : String, url : String) : String
        String.build do |io|
          io << "✖ Invalid redirect\n\n"
          io << source << "\n\n"
          io << url << " redirects to itself.\n\n"
          io << "Remove the self-referencing redirect or point it at a different destination URL."
        end
      end
    end
  end
end
