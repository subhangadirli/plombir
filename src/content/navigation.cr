# Plombir::Content::Navigation computes sequential Previous / Next page
# links for documentation walkthroughs and ordered collections
# (see `docs/adr/014-docs-navigation.md`).
#
# Precedence:
# 1. `_data/sidebar.{yml,yaml,json}` order (grouped or flat) when the
#    page's URL appears in the sidebar — walking smoothly across sections.
# 2. Collection neighbors in the collection's configured sort order for
#    non-root collections not listed in the sidebar.
# 3. Per-page frontmatter `prev:` / `next:` overrides (a URL string or
#    `false` to suppress the link).
module Plombir
  module Content
    module Navigation
      # One neighbor link (`title` + pretty `url`).
      struct Link
        getter title : String
        getter url : String

        def initialize(@title : String, @url : String)
        end
      end

      # Previous and next neighbors for one page.
      struct Neighbors
        getter prev : Link?
        getter next : Link?

        def initialize(@prev : Link? = nil, @next : Link? = nil)
        end
      end

      # Page metadata needed to compute sequential links without
      # coupling `content/` to `build/`.
      struct PageRef
        getter collection : String
        getter title : String
        getter url : String
        getter prev_override : String | Bool | Nil
        getter next_override : String | Bool | Nil

        def initialize(
          @collection : String,
          @title : String,
          @url : String,
          @prev_override : String | Bool | Nil = nil,
          @next_override : String | Bool | Nil = nil,
        )
        end
      end

      # Builds a map of `page_url => Neighbors` from *pages*, pre-sorted
      # *collections*, and optional `_data/` *content_data*.
      #
      # ```
      # nav = Plombir::Content::Navigation.build(pages, collections, data)
      # nav["/docs/install/"].next.try(&.url)
      # ```
      def self.build(
        pages : Array(PageRef),
        collections : Hash(String, Array(Hash(String, String))),
        content_data : Hash(String, Data::Value) = {} of String => Data::Value,
      ) : Hash(String, Neighbors)
        title_by_url = {} of String => String
        pages.each { |page| title_by_url[normalize_url(page.url)] = page.title }

        result = {} of String => Neighbors

        sidebar = extract_sidebar(content_data["data.sidebar"]?, title_by_url)
        sidebar.each_with_index do |link, idx|
          prev_link = idx > 0 ? sidebar[idx - 1] : nil
          next_link = idx + 1 < sidebar.size ? sidebar[idx + 1] : nil
          result[link.url] = Neighbors.new(prev_link, next_link)
        end

        pages.each do |page|
          url = normalize_url(page.url)
          neighbors = result[url]?
          if neighbors.nil? && page.collection != "root"
            neighbors = collection_neighbors(url, collections["collections.#{page.collection}"]?)
          end
          neighbors ||= Neighbors.new
          result[url] = apply_overrides(neighbors, page, title_by_url)
        end

        result
      end

      private def self.extract_sidebar(raw : Data::Value?, title_by_url : Hash(String, String)) : Array(Link)
        links = [] of Link
        return links if raw.nil?

        if groups = raw.as?(Array(Data::GroupRow))
          groups.each do |group|
            items = group["items"]? || group["links"]?
            if rows = items.as?(Array(Data::LeafRow))
              append_rows(rows, title_by_url, links)
            end
          end
        elsif rows = raw.as?(Array(Data::LeafRow))
          append_rows(rows, title_by_url, links)
        end
        links
      end

      private def self.append_rows(rows : Array(Data::LeafRow), title_by_url : Hash(String, String), links : Array(Link)) : Nil
        rows.each do |row|
          raw_url = row["url"]?.try(&.strip) || ""
          next if raw_url.empty?
          url = normalize_url(raw_url)
          title = row["title"]?.try(&.strip)
          title = row["name"]?.try(&.strip) if title.nil? || title.empty?
          title = title_by_url[url]? || url if title.nil? || title.empty?
          links << Link.new(title, url)
        end
      end

      private def self.collection_neighbors(url : String, rows : Array(Hash(String, String))?) : Neighbors?
        return nil if rows.nil? || rows.empty?
        idx = rows.index { |row| normalize_url(row["url"]? || "") == url }
        return nil if idx.nil?
        prev_link = idx > 0 ? row_link(rows[idx - 1]) : nil
        next_link = idx + 1 < rows.size ? row_link(rows[idx + 1]) : nil
        Neighbors.new(prev_link, next_link)
      end

      private def self.row_link(row : Hash(String, String)) : Link?
        url = row["url"]?.try(&.strip) || ""
        return nil if url.empty?
        title = row["title"]?.try(&.strip) || url
        Link.new(title, normalize_url(url))
      end

      private def self.apply_overrides(neighbors : Neighbors, page : PageRef, title_by_url : Hash(String, String)) : Neighbors
        prev_link = resolve_override(page.prev_override, neighbors.prev, title_by_url)
        next_link = resolve_override(page.next_override, neighbors.next, title_by_url)
        Neighbors.new(prev_link, next_link)
      end

      private def self.resolve_override(override : String | Bool | Nil, fallback : Link?, title_by_url : Hash(String, String)) : Link?
        case override
        when Nil
          fallback
        when Bool
          override ? fallback : nil
        when String
          url = normalize_url(override)
          Link.new(title_by_url[url]? || url, url)
        end
      end

      private def self.normalize_url(url : String) : String
        trimmed = url.strip
        return "/" if trimmed.empty? || trimmed == "/"
        return trimmed if trimmed.matches?(/\Ahttps?:\/\//i)
        "/" + trimmed.strip("/") + "/"
      end
    end
  end
end
