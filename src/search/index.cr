# Plombir::Search::Index builds the build-time full-text search index
# (roadmap Phase 7, slice 10.1 — see ADR-011 and ADR-015).
#
# Every HTML route the pipeline renders becomes one row
# (`url/title/excerpt/date/tags/headings/body`), serialized as a
# root-level `search.json` so a hand-written `public/search.json`
# cleanly overrides it — the same seam as `sitemap.xml`. Rows sort by
# URL so output is stable across runs.
require "json"

module Plombir
  module Search
    module Index
      # Output filename under the output directory.
      FILENAME = "search.json"

      # Maximum plain-text body characters indexed per page so oversized
      # pages never bloat client search payloads.
      MAX_BODY_LENGTH = 8000

      # Inline HTML tags stripped without inserting word-break spaces so
      # syntax-highlighted tokens (`<span class="hl-p">key</span>:`) stay
      # contiguous.
      private INLINE_TAGS = /<\/?(?:span|code|strong|em|b|i|del|a|small|sub|sup|mark|abbr)\b[^>]*>/i

      # One searchable route: pretty *url*, metadata, extracted `h2`–`h4`
      # *headings*, and stripped plain-text *body* for full-text docs search.
      struct Row
        include JSON::Serializable

        getter url : String
        getter title : String
        getter excerpt : String = ""
        getter date : String = ""
        getter tags : Array(String) = [] of String
        getter headings : Array(String) = [] of String
        getter body : String = ""

        def initialize(
          @url : String,
          @title : String,
          @excerpt : String = "",
          @date : String = "",
          @tags : Array(String) = [] of String,
          @headings : Array(String) = [] of String,
          @body : String = "",
        )
        end
      end

      # Collects index rows for content *entries* plus pagination
      # *extras* and taxonomy archives (*taxo*) — the full HTML route
      # set, matching the sitemap. Content derivations mirror
      # `Pipeline.collection_vars` (slug title fallback, `YYYY-MM-DD`
      # dates); generated routes carry empty excerpt/tags/headings/body.
      def self.rows(
        entries : Array(Build::Pipeline::Entry),
        routes : Hash(String, Router::Route),
        extras : Array(Build::Pipeline::Extra) = [] of Build::Pipeline::Extra,
        taxo : Array(Build::Pipeline::TaxoPage) = [] of Build::Pipeline::TaxoPage,
      ) : Array(Row)
        rows = entries.compact_map do |entry|
          relative = entry.page.relative_path
          route = routes[relative]
          next nil if route.not_found?
          slug = Router.slugify(File.basename(relative, ".md"))
          date = entry.document.date(entry.page.mtime)
          rendered = Markdown.render_with_toc(entry.document.body)
          headings = rendered.headings.select { |h| h.level >= 2 && h.level <= 4 }.map(&.text)
          Row.new(
            route.url,
            entry.document.title(slug),
            Content::Document.excerpt(entry.document),
            date ? date.to_s("%Y-%m-%d") : "",
            entry.document.tags,
            headings,
            plain_body(rendered.html)
          )
        end
        extras.each do |extra|
          relative = extra.entry.page.relative_path
          slug = Router.slugify(File.basename(relative, ".md"))
          date = extra.entry.document.date(extra.entry.page.mtime)
          rows << Row.new(
            extra.route.url,
            "#{extra.entry.document.title(slug)} (page #{extra.page_number})",
            "",
            date ? date.to_s("%Y-%m-%d") : ""
          )
        end
        taxo.each do |page|
          rows << Row.new(page.route.url, page.title)
        end
        rows.sort_by(&.url)
      end

      # Converts rendered page HTML into clean, whitespace-collapsed plain
      # text suitable for full-text client search, capped at `MAX_BODY_LENGTH`.
      def self.plain_body(html : String) : String
        text = html.gsub(INLINE_TAGS, "")
        text = text.gsub(/<[^>]+>/, " ")
        text = text
          .gsub("&quot;", "\"")
          .gsub("&#39;", "'")
          .gsub("&lt;", "<")
          .gsub("&gt;", ">")
          .gsub("&amp;", "&")
        text = text.gsub(/\s+/, " ").strip
        return text if text.size <= MAX_BODY_LENGTH
        cut = text[0, MAX_BODY_LENGTH]
        boundary = cut.rindex(/\s/)
        (boundary ? cut[0...boundary] : cut).strip
      end

      # Writes the rows into *output_dir*, returning its path.
      def self.write(output_dir : String, rows : Array(Row)) : String
        destination = File.join(output_dir, FILENAME)
        File.write(destination, rows.to_pretty_json + "\n")
        destination
      end
    end
  end
end
