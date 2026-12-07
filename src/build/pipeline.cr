# Plombir::Build turns a site directory into static HTML under `dist/`.
#
# The pipeline is a fixed sequence of small stages (see `Pipeline.run`):
# discover content, parse frontmatter, filter drafts, resolve routes,
# render pages, fingerprint `assets/`, copy `public/`, write files.
# Stages share only `Build::Context`, so a future plugin hook can wrap them without
# refactor (see roadmap Phase 7).
#
# Collections and `check` arrived in earlier phases; SEO/feeds (Phase 5,
# items 3–4) and the `asset_url` HTML rewrite (item 2) are still ahead.
require "file_utils"

module Plombir
  module Build
    # Raised when the build cannot proceed safely (e.g. `--output`
    # points at the site sources and would delete them).
    class Error < Exception
    end

    # Inputs for one build: site *root*, *output* directory (relative
    # to *root* unless absolute), whether *drafts* are included
    # (`plombir build --drafts`), optional per-collection schema rules
    # (empty means no validation), optional collection permalink
    # patterns (empty means conventional URLs), the *site* metadata
    # (`site.*` vars, canonical base, feed identity), whether
    # *minify* collapses safe HTML whitespace, and whether dated
    # -*future* posts are included (`plombir build --future`). The
    # config loader fills all of these from `plombir.yml`.
    struct Context
      getter root : String
      getter output : String
      getter drafts : Bool
      getter schemas : Hash(String, Content::Schema::CollectionRules)
      getter patterns : Hash(String, String)
      getter site : Config::Site
      getter minify : Bool
      getter future : Bool
      getter sorts : Hash(String, String)
      getter redirects : Hash(String, String)
      getter theme_dir : String?
      getter theme_config : Hash(YAML::Any, YAML::Any)

      def initialize(
        @root : String = Dir.current,
        @output : String = "dist",
        @drafts : Bool = false,
        @schemas : Hash(String, Content::Schema::CollectionRules) = {} of String => Content::Schema::CollectionRules,
        @patterns : Hash(String, String) = {} of String => String,
        @site : Config::Site = Config::Site.new,
        @minify : Bool = false,
        @future : Bool = false,
        @sorts : Hash(String, String) = {} of String => String,
        @redirects : Hash(String, String) = {} of String => String,
        @theme_dir : String? = nil,
        @theme_config : Hash(YAML::Any, YAML::Any) = {} of YAML::Any => YAML::Any,
      )
      end

      def content_dir : String
        File.join(@root, "content")
      end

      def layouts_dir : String
        File.join(@root, "layouts")
      end

      def components_dir : String
        File.join(@root, "components")
      end

      def public_dir : String
        File.join(@root, "public")
      end

      def assets_dir : String
        File.join(@root, "assets")
      end

      def theme_layouts_dir : String?
        @theme_dir.try { |dir| File.join(dir, "layouts") }
      end

      def theme_components_dir : String?
        @theme_dir.try { |dir| File.join(dir, "components") }
      end

      def theme_public_dir : String?
        @theme_dir.try { |dir| File.join(dir, "public") }
      end

      def public_dirs : Array(String)
        dirs = [public_dir]
        if theme_public = theme_public_dir
          dirs << theme_public
        end
        dirs
      end

      # Absolute path of the output directory.
      def output_dir : String
        Path[@output].absolute? ? @output : File.join(@root, @output)
      end
    end

    # Outcome of one build: page count, fingerprinted asset count,
    # non-fatal warnings (e.g. `public/` shadowing a generated asset),
    # wall-clock time, and the output directory as given (for display
    # in the CLI summary).
    struct Result
      getter pages : Int32
      getter assets : Int32
      getter warnings : Array(String)
      getter elapsed_ms : Int64
      getter output : String

      def initialize(@pages : Int32, @elapsed_ms : Int64, @output : String, @assets : Int32 = 0, @warnings : Array(String) = [] of String)
      end
    end

    # Runs every stage in order and returns the `Result`.
    #
    # ```
    # result = Plombir::Build::Pipeline.run(Plombir::Build::Context.new("/sites/blog"))
    # result.pages # => 3
    # ```
    module Pipeline
      # One generated pagination sibling: page 2..N of a listing.
      # *entry* is the source listing, *route* its generated URL,
      # *vars* the `paginator.*` template vars for that page.
      struct Extra
        getter entry : Entry
        getter page_number : Int32
        getter route : Router::Route
        getter vars : Hash(String, Renderer::Page::Value)

        def initialize(@entry : Entry, @page_number : Int32, @route : Router::Route, @vars : Hash(String, Renderer::Page::Value))
        end
      end

      # One generated taxonomy archive: a term page (`/tags/crystal/`)
      # or an index (`/tags/`). *kind* is `tags`/`categories`, *slug*
      # empty on indexes. *items* holds post rows on term pages;
      # *terms* holds `{name, slug, url, count}` rows on indexes.
      struct TaxoPage
        getter kind : String
        getter name : String
        getter slug : String
        getter route : Router::Route
        getter title : String
        getter layout : String
        getter items : Array(Hash(String, String))
        getter terms : Array(Hash(String, String))

        def initialize(@kind : String, @name : String, @slug : String, @route : Router::Route, @title : String, @layout : String, @items : Array(Hash(String, String)) = [] of Hash(String, String), @terms : Array(Hash(String, String)) = [] of Hash(String, String))
        end

        def index? : Bool
          @slug.empty?
        end
      end

      def self.run(context : Context = Context.new) : Result
        started = Time.instant
        guard_output!(context)

        entries = discover(context)
        validate_schemas!(context, entries)
        routes = resolve(entries, context.patterns)
        collections = collection_vars(entries, routes, context.sorts)
        extras = build_extras(entries, routes, collections)
        taxo = build_taxonomy(entries, routes, context, extras)
        redirects = build_redirects(entries, routes, extras, taxo, context.redirects)
        content_data = Content::Data.load(context.root)
        theme_vars = Theme::Manifest.load_vars(context.theme_dir, context.theme_config)
        navigation = build_navigation(entries, routes, collections, content_data)
        prepare_output(context)
        assets = process_assets(context)
        warnings = assets.warnings.dup
        render_all(entries, routes, context, assets.files, warnings, collections, extras, taxo, content_data, navigation, theme_vars)
        write_seo_files(entries, routes, context, extras, taxo)
        write_search_index(entries, routes, context, extras, taxo)
        Router::Redirects.write(context.output_dir, redirects, context.site.url)
        copy_public(context)

        Result.new(routes.size + extras.size + taxo.size, (Time.instant - started).total_milliseconds.to_i64, context.output, assets.files.size, warnings)
      end

      # Validates frontmatter against the context schemas, printing
      # every violation together. Empty schemas skip silently, so
      # `build` behaves exactly as before without configuration.
      private def self.validate_schemas!(context : Context, entries : Array(Entry)) : Nil
        return if context.schemas.empty?
        pairs = entries.map { |entry| {entry.page, entry.document} }
        violations = Content::Schema.validate(pairs, context.schemas)
        return if violations.empty?

        problems = violations.size == 1 ? "1 problem" : "#{violations.size} problems"
        lines = violations.map(&.message).join("\n")
        raise Error.new("✖ Schema validation failed (#{problems})\n\n#{lines}\n\nFix the frontmatter and rebuild.")
      end

      # The stages below are internal (`Incremental` reuses them per
      # affected subgraph) but not private: `dev` renders single pages
      # through `discover` + `resolve` + `render_one` without rerunning
      # the full pipeline.
      def self.discover(context : Context) : Array(Entry)
        now = Time.utc
        Content.discover(context.root, drafts: true).compact_map do |page|
          document = Frontmatter.parse(File.read(page.source_path), page.relative_path)
          next nil if (page.draft || document.draft?) && !context.drafts
          next nil if !context.future && future?(document, page.mtime, now)
          Entry.new(page, document)
        end
      end

      # Whether the page is dated after *now* (see ADR-010). Invalid
      # dates return false here so schema validation keeps reporting
      # them all-together instead of the discovery failing first.
      private def self.future?(document : Frontmatter::Document, mtime : Time, now : Time) : Bool
        date = begin
          document.date(mtime)
        rescue Frontmatter::Error
          return false
        end
        !date.nil? && date > now
      end

      # Maps every entry to its pretty URL, raising `Router::Conflict`
      # when two pages claim the same URL. Explicit frontmatter wins;
      # otherwise the collection *patterns* expand (conventional URLs
      # when absent).
      def self.resolve(entries : Array(Entry), patterns : Hash(String, String) = {} of String => String) : Hash(String, Router::Route)
        Router.routes(entries.map do |entry|
          permalink = Config::Permalinks.effective(entry.page.relative_path, entry.document, entry.page.mtime, patterns)
          {entry.page.relative_path, permalink}
        end)
      end

      # Wipes and recreates the output directory. Runs before any stage
      # writes, so fingerprinting, rendering, and `public/` all land in
      # a fresh tree.
      private def self.prepare_output(context : Context) : Nil
        FileUtils.rm_rf(context.output_dir)
        Dir.mkdir_p(context.output_dir)
      end

      # Builds pagination siblings for entries with `paginate:`.
      # Page 1 renders in place; pages 2..N generate extra routes.
      # Invalid `paginate:` values raise `Frontmatter::Error` with
      # `file:line`; URL clashes raise `Router::Conflict`.
      def self.build_extras(entries : Array(Entry), routes : Hash(String, Router::Route), collections : Hash(String, Renderer::Page::Value)) : Array(Extra)
        seen = Set(String).new(routes.values.map(&.url))
        extras = [] of Extra
        entries.each do |entry|
          per_page = entry.document.paginate_per_page
          next if per_page.nil?
          collection = entry.document.paginate_collection
          pattern = entry.document.paginate_path
          base = routes[entry.page.relative_path]
          rows = collections["collections.#{collection}"]?.try(&.as(Array(Hash(String, String)))) || [] of Hash(String, String)
          total = Content::Pagination.total_pages(rows.size, per_page)
          next if total <= 1
          (2..total).each do |number|
            url = Content::Pagination.page_url(base.url, pattern, number)
            if seen.includes?(url)
              owner = routes.find { |_, route| route.url == url }.try(&.[0]) || "pagination"
              raise Router::Conflict.new(url, [entry.page.relative_path, owner].sort)
            end
            seen << url
            route = Router.route(entry.page.relative_path, url)
            items = Content::Pagination.page_items(rows, number, per_page)
            vars = Content::Pagination.vars(collection, per_page, number, total, rows.size, items, base.url, pattern)
            extras << Extra.new(entry, number, route, vars)
          end
        end
        extras
      end

      # Builds taxonomy archives gated on layout presence (see ADR-008):
      # term pages need `layouts/tag.html` / `category.html`, indexes
      # need `layouts/tags.html` / `categories.html`. No layouts or no
      # terms emit nothing, so existing builds stay byte-identical.
      # URL clashes with content, pagination, or taxonomy raise
      # `Router::Conflict`.
      def self.build_taxonomy(entries : Array(Entry), routes : Hash(String, Router::Route), context : Context, extras : Array(Extra) = [] of Extra) : Array(TaxoPage)
        layouts = context.layouts_dir
        theme_layouts = context.theme_layouts_dir
        wants = {
          "tags"       => {!Renderer::Page.find_layout_path("tag", layouts, theme_layouts).nil?, !Renderer::Page.find_layout_path("tags", layouts, theme_layouts).nil?},
          "categories" => {!Renderer::Page.find_layout_path("category", layouts, theme_layouts).nil?, !Renderer::Page.find_layout_path("categories", layouts, theme_layouts).nil?},
        }
        return [] of TaxoPage unless wants.values.any? { |(term, index)| term || index }

        seen = Set(String).new(routes.values.map(&.url))
        extras.each { |extra| seen << extra.route.url }
        owners = {} of String => String
        routes.each { |relative, route| owners[route.url] = relative }

        pages = entries.map { |entry| {entry.page, entry.document} }
        taxo = [] of TaxoPage
        %w[tags categories].each do |kind|
          term_wanted, index_wanted = wants[kind]
          next unless term_wanted || index_wanted
          singular = kind == "tags" ? "tag" : "category"
          plural = kind
          terms = Content::Taxonomy.terms(pages, routes, kind)
          next if terms.empty?
          if term_wanted
            terms.each do |term|
              url = Content::Taxonomy.url_for(kind, term.slug)
              if seen.includes?(url)
                raise Router::Conflict.new(url, ["taxonomy:#{url}", owners[url]? || "pagination"].sort)
              end
              seen << url
              owners[url] = "taxonomy:#{url}"
              route = Router.route("taxonomy-#{kind}-#{term.slug}.md", url)
              taxo << TaxoPage.new(kind, term.name, term.slug, route, term.name, singular, term.items)
            end
          end
          if index_wanted
            url = Content::Taxonomy.index_url(kind)
            if seen.includes?(url)
              raise Router::Conflict.new(url, ["taxonomy:#{url}", owners[url]? || "pagination"].sort)
            end
            seen << url
            owners[url] = "taxonomy:#{url}"
            route = Router.route("taxonomy-#{kind}-index.md", url)
            rows = terms.map do |term|
              {"name" => term.name, "slug" => term.slug, "url" => term.url(kind), "count" => term.items.size.to_s}
            end
            taxo << TaxoPage.new(kind, "", "", route, plural.capitalize, plural, [] of Hash(String, String), rows)
          end
        end
        taxo
      end

      # Resolves all declared redirects (per-page `redirect_from:` and
      # `plombir.yml` `redirects:`) against existing routes. Collisions
      # raise `Router::Conflict`; self-redirects raise `Router::InvalidRedirect`.
      def self.build_redirects(
        entries : Array(Entry),
        routes : Hash(String, Router::Route),
        extras : Array(Extra),
        taxo : Array(TaxoPage),
        config_redirects : Hash(String, String),
      ) : Array(Router::Redirects::Rule)
        occupied = {} of String => String
        routes.each { |relative, route| occupied[route.url] = relative }
        extras.each { |extra| occupied[extra.route.url] = "pagination:#{extra.entry.page.relative_path}" }
        taxo.each { |page| occupied[page.route.url] = "taxonomy:#{page.route.url}" }

        declared = [] of Tuple(String, String, String)
        entries.each do |entry|
          target = routes[entry.page.relative_path].url
          entry.document.redirect_from.each do |from|
            declared << {from, target, entry.page.relative_path}
          end
        end
        config_redirects.each do |from, to|
          declared << {from, to, "plombir.yml"}
        end

        Router::Redirects.resolve(declared, occupied)
      end

      # Renders every entry into the prepared output directory,
      # rewriting `/assets/…` references through *manifest*. References
      # backed by neither `assets/` nor `public/` append a warning
      # naming the content file.
      private def self.render_all(
        entries : Array(Entry),
        routes : Hash(String, Router::Route),
        context : Context,
        manifest : Hash(String, String),
        warnings : Array(String),
        collections : Hash(String, Renderer::Page::Value),
        extras : Array(Extra),
        taxo : Array(TaxoPage) = [] of TaxoPage,
        content_data : Hash(String, Content::Data::Value) = {} of String => Content::Data::Value,
        navigation : Hash(String, Content::Navigation::Neighbors) = {} of String => Content::Navigation::Neighbors,
        theme_vars : Hash(String, Content::Data::Value) = {} of String => Content::Data::Value,
      ) : Nil
        partials = Renderer::Page.partial_sources(context.layouts_dir, context.theme_layouts_dir)
        components = Renderer::Page.component_sources(context.components_dir, context.theme_components_dir)
        first_vars = page_one_vars(entries, routes, collections)
        entries.each do |entry|
          route = routes[entry.page.relative_path]
          missing = [] of String
          paginator = first_vars[entry.page.relative_path]? || {} of String => Renderer::Page::Value
          html = render_one(entry, route, context, collections, partials, components, manifest, missing, paginator, content_data, navigation[route.url]?, theme_vars)
          missing.each do |reference|
            warnings << "#{entry.page.relative_path} references missing asset #{reference.inspect} — add it under assets/ (fingerprinted) or public/ (as-is)."
          end
          html = Utils::Html.minify(html) if context.minify
          destination = File.join(context.output_dir, route.output_path)
          Dir.mkdir_p(File.dirname(destination))
          File.write(destination, html)
        end
        extras.each do |extra|
          missing = [] of String
          html = render_one(extra.entry, extra.route, context, collections, partials, components, manifest, missing, extra.vars, content_data, nil, theme_vars)
          missing.each do |reference|
            warnings << "#{extra.entry.page.relative_path} references missing asset #{reference.inspect} — add it under assets/ (fingerprinted) or public/ (as-is)."
          end
          html = Utils::Html.minify(html) if context.minify
          destination = File.join(context.output_dir, extra.route.output_path)
          Dir.mkdir_p(File.dirname(destination))
          File.write(destination, html)
        end
        taxo.each do |page|
          missing = [] of String
          html = render_taxonomy(page, context, partials, components, manifest, missing, content_data, theme_vars)
          missing.each do |reference|
            warnings << "taxonomy:#{page.route.url} references missing asset #{reference.inspect} — add it under assets/ (fingerprinted) or public/ (as-is)."
          end
          html = Utils::Html.minify(html) if context.minify
          destination = File.join(context.output_dir, page.route.output_path)
          Dir.mkdir_p(File.dirname(destination))
          File.write(destination, html)
        end
      end

      # Renders one taxonomy archive (term or index) inside its dedicated
      # layout with `taxonomy.*` vars plus standard `title/url/site.*/seo_head`.
      # *content_data* carries `data.*` vars like content pages get.
      private def self.render_taxonomy(page : TaxoPage, context : Context, partials : Renderer::Page::Partials, components : Renderer::Page::Components, manifest : Hash(String, String), missing : Array(String) = [] of String, content_data : Hash(String, Content::Data::Value) = {} of String => Content::Data::Value, theme_vars : Hash(String, Content::Data::Value) = {} of String => Content::Data::Value) : String
        vars = Renderer::Page::Context.new
        vars["title"] = page.title
        vars["description"] = ""
        vars["date"] = ""
        vars["tags"] = [] of String
        vars["url"] = page.route.url
        vars["site.title"] = context.site.title
        vars["site.description"] = context.site.description
        vars["site.url"] = context.site.url
        vars["site.image"] = context.site.image
        site_image = context.site.image.strip
        resolved_image = site_image.empty? ? nil : Assets::Rewrite.asset_url(site_image, manifest)
        vars["seo_head"] = Seo::Head.build(title: page.title, description: "", excerpt: "", image: resolved_image, date: nil, collection: "", url: page.route.url, site: context.site)
        vars["taxonomy.type"] = page.kind
        vars["taxonomy.name"] = page.name
        vars["taxonomy.slug"] = page.slug
        vars["taxonomy.items"] = page.items
        vars["taxonomy.terms"] = page.terms
        vars["toc"] = [] of Hash(String, String)
        theme_vars.each { |key, value| vars[key] = value }
        content_data.each { |key, value| vars[key] = value }
        file = "taxonomy:#{page.route.url}"
        rendered = Renderer::Page.render_file("", page.layout, context.layouts_dir, vars, file, nil, partials, components, manifest, context.theme_layouts_dir, context.theme_components_dir)
        rewritten = Assets::Rewrite.rewrite(rendered, manifest, context.public_dirs)
        missing.concat(rewritten.missing)
        rewritten.html
      end

      # Builds page-1 `paginator.*` vars for paginated entries.
      private def self.page_one_vars(entries : Array(Entry), routes : Hash(String, Router::Route), collections : Hash(String, Renderer::Page::Value)) : Hash(String, Hash(String, Renderer::Page::Value))
        vars = {} of String => Hash(String, Renderer::Page::Value)
        entries.each do |entry|
          per_page = entry.document.paginate_per_page
          next if per_page.nil?
          collection = entry.document.paginate_collection
          pattern = entry.document.paginate_path
          base = routes[entry.page.relative_path]
          rows = collections["collections.#{collection}"]?.try(&.as(Array(Hash(String, String)))) || [] of Hash(String, String)
          total = Content::Pagination.total_pages(rows.size, per_page)
          items = Content::Pagination.page_items(rows, 1, per_page)
          vars[entry.page.relative_path] = Content::Pagination.vars(collection, per_page, 1, total, rows.size, items, base.url, pattern)
        end
        vars
      end

      # Builds the `collections.<name>` template vars sorted by each
      # collection's configured `sort:` (`date-desc` default, `date-asc`,
      # `order`, or `title`). Each row includes `title`, `url`, `excerpt`,
      # `date`, plus any custom scalar frontmatter fields.
      def self.collection_vars(entries : Array(Entry), routes : Hash(String, Router::Route), sorts : Hash(String, String) = {} of String => String) : Hash(String, Renderer::Page::Value)
        grouped = Hash(String, Array(Tuple(Time?, Float64?, String, String, Hash(String, String)))).new do |hash, key|
          hash[key] = [] of Tuple(Time?, Float64?, String, String, Hash(String, String))
        end
        entries.each do |entry|
          relative = entry.page.relative_path
          next if routes[relative].not_found?
          slug = Router.slugify(File.basename(relative, ".md"))
          title = entry.document.title(slug)
          date = entry.document.date(entry.page.mtime)
          row = entry.document.scalar_fields
          row["title"] = title
          row["url"] = routes[relative].url
          row["excerpt"] = Content::Document.excerpt(entry.document)
          row["date"] = date ? date.to_s("%Y-%m-%d") : ""
          grouped[Content::Collection.collection_name(relative)] << {date, entry.document.order, title, relative, row}
        end

        vars = {} of String => Renderer::Page::Value
        grouped.each do |name, list|
          mode = sorts[name]? || "date-desc"
          list.sort! do |(date_a, order_a, title_a, relative_a, _), (date_b, order_b, title_b, relative_b, _)|
            cmp = case mode
                  when "order"
                    ordered = (order_a.nil? ? 1 : 0) <=> (order_b.nil? ? 1 : 0)
                    ordered != 0 ? ordered : ((order_a || 0.0) <=> (order_b || 0.0))
                  when "title"
                    title_a.downcase <=> title_b.downcase
                  when "date-asc"
                    dated = (date_a.nil? ? 1 : 0) <=> (date_b.nil? ? 1 : 0)
                    dated != 0 ? dated : ((date_a.try(&.to_unix) || 0_i64) <=> (date_b.try(&.to_unix) || 0_i64))
                  else
                    dated = (date_a.nil? ? 1 : 0) <=> (date_b.nil? ? 1 : 0)
                    dated != 0 ? dated : ((date_b.try(&.to_unix) || 0_i64) <=> (date_a.try(&.to_unix) || 0_i64))
                  end
            cmp != 0 ? cmp : (relative_a <=> relative_b)
          end
          vars["collections.#{name}"] = list.map { |(_, _, _, _, row)| row }
        end
        vars
      end

      # Builds sequential `prev.*` / `next.*` navigation neighbors for every page.
      def self.build_navigation(
        entries : Array(Entry),
        routes : Hash(String, Router::Route),
        collections : Hash(String, Renderer::Page::Value),
        content_data : Hash(String, Content::Data::Value),
      ) : Hash(String, Content::Navigation::Neighbors)
        pages = entries.map do |entry|
          relative = entry.page.relative_path
          slug = Router.slugify(File.basename(relative, ".md"))
          Content::Navigation::PageRef.new(
            collection: Content::Collection.collection_name(relative),
            title: entry.document.title(slug),
            url: routes[relative].url,
            prev_override: entry.document.nav_override("prev"),
            next_override: entry.document.nav_override("next")
          )
        end
        rows_by_collection = {} of String => Array(Hash(String, String))
        collections.each do |key, value|
          if rows = value.as?(Array(Hash(String, String)))
            rows_by_collection[key] = rows
          end
        end
        Content::Navigation.build(pages, rows_by_collection, content_data)
      end

      # Renders one page: Markdown body plus layout with page fields.
      # *collections* carries the `collections.*` template vars, so
      # index pages list their siblings with no custom code. It
      # defaults to empty so single-page callers stay simple.
      # *partials* and *components* default to loading from the
      # context directories on demand; the full pipeline passes
      # prebuilt maps instead. *assets* is the fingerprinted-asset
      # manifest for `| asset_url` and the `/assets/…` rewrite; refs
      # backed by neither `assets/` nor `public/` are collected into
      # *missing* for the caller to warn about. *paginator* carries
      # `paginator.*` vars for paginated listings (empty otherwise);
      # *content_data* carries `data.*` + `site.data.*` vars (empty
      # without `_data/`).
      def self.render_one(entry : Entry, route : Router::Route, context : Context, collections : Hash(String, Renderer::Page::Value) = {} of String => Renderer::Page::Value, partials : Renderer::Page::Partials? = nil, components : Renderer::Page::Components? = nil, assets : Hash(String, String) = {} of String => String, missing : Array(String) = [] of String, paginator : Hash(String, Renderer::Page::Value) = {} of String => Renderer::Page::Value, content_data : Hash(String, Content::Data::Value) = {} of String => Content::Data::Value, neighbors : Content::Navigation::Neighbors? = nil, theme_vars : Hash(String, Content::Data::Value)? = nil) : String
        rendered_md = Markdown.render_with_toc(entry.document.body)
        body = rendered_md.html
        vars = Renderer::Page::Context.new
        entry.document.custom_vars.each { |key, value| vars[key] = value }
        slug = Router.slugify(File.basename(entry.page.relative_path, ".md"))
        vars["title"] = entry.document.title(slug)
        vars["description"] = entry.document.string?("description") || ""
        vars["date"] = format_date(entry.document.date(entry.page.mtime))
        vars["tags"] = entry.document.tags
        vars["url"] = route.url
        vars["toc"] = rendered_md.toc_rows
        vars["prev.title"] = neighbors.try(&.prev).try(&.title) || ""
        vars["prev.url"] = neighbors.try(&.prev).try(&.url) || ""
        vars["next.title"] = neighbors.try(&.next).try(&.title) || ""
        vars["next.url"] = neighbors.try(&.next).try(&.url) || ""
        vars["site.title"] = context.site.title
        vars["site.description"] = context.site.description
        vars["site.url"] = context.site.url
        vars["site.image"] = context.site.image
        vars["seo_head"] = seo_head(entry, route, slug, context.site, assets)
        effective_theme = theme_vars || Theme::Manifest.load_vars(context.theme_dir, context.theme_config)
        effective_theme.each { |key, value| vars[key] = value }
        collections.each { |key, value| vars[key] = value }
        content_data.each { |key, value| vars[key] = value }
        paginator.each { |key, value| vars[key] = value }
        layout_line = entry.document.data.has_key?("layout") ? entry.document.line_of("layout") : nil
        rendered = Renderer::Page.render_file(body, entry.document.layout, context.layouts_dir, vars, entry.page.relative_path, layout_line, partials, components, assets, context.theme_layouts_dir, context.theme_components_dir)
        rewritten = Assets::Rewrite.rewrite(rendered, assets, context.public_dirs)
        missing.concat(rewritten.missing)
        rewritten.html
      end

      # Builds the `{{ seo_head }}` block from frontmatter (title,
      # description, image), the excerpt fallback, and the site
      # metadata — the same values as the `site.*` template vars. The
      # image resolves through *manifest* first, so fingerprinted
      # images keep working in `og:image`.
      private def self.seo_head(entry : Entry, route : Router::Route, slug : String, site : Config::Site, manifest : Hash(String, String)) : String
        image = entry.document.string?("image").try(&.strip)
        image = nil if image.try(&.empty?)
        if image.nil? && !site.image.strip.empty?
          image = site.image.strip
        end
        image = Assets::Rewrite.asset_url(image, manifest) if image
        Seo::Head.build(
          title: entry.document.title(slug),
          description: entry.document.string?("description") || "",
          excerpt: Content::Document.excerpt(entry.document),
          image: image,
          date: entry.document.date(entry.page.mtime),
          collection: Content::Collection.collection_name(entry.page.relative_path),
          url: route.url,
          site: site
        )
      end

      private def self.format_date(date : Time?) : String
        date ? date.to_s("%Y-%m-%d") : ""
      end

      # Writes `sitemap.xml`, `robots.txt`, and `rss.xml` (the last
      # only when `posts` has entries). Root files by design, so a
      # matching `public/` file cleanly overrides them later — the
      # documented seam for staging rules and hand-written maps.
      # *extras* are pagination siblings (same date as their listing);
      # *taxo* are taxonomy archives (undated).
      private def self.write_seo_files(entries : Array(Entry), routes : Hash(String, Router::Route), context : Context, extras : Array(Extra) = [] of Extra, taxo : Array(TaxoPage) = [] of TaxoPage) : Nil
        pages = entries.compact_map do |entry|
          route = routes[entry.page.relative_path]
          next nil if route.not_found?
          date = entry.document.date(entry.page.mtime)
          Seo::Sitemap::Page.new(route.url, date.try(&.to_s("%Y-%m-%d")))
        end
        extras.each do |extra|
          date = extra.entry.document.date(extra.entry.page.mtime)
          pages << Seo::Sitemap::Page.new(extra.route.url, date.try(&.to_s("%Y-%m-%d")))
        end
        taxo.each do |page|
          pages << Seo::Sitemap::Page.new(page.route.url, nil)
        end
        Seo::Sitemap.write(context.output_dir, pages, context.site.url)
        Seo::Robots.write(context.output_dir, context.site.url)
        items = feed_items(entries, routes)
        Feeds::Rss.write(context.output_dir, items, context.site) unless items.empty?
      end

      # Writes `search.json` covering every HTML route (content,
      # pagination siblings, taxonomy archives — the sitemap set).
      # Root file by design, so `public/search.json` overrides it
      # later (see ADR-011). An index, not a page: excluded from
      # `Result.pages`.
      private def self.write_search_index(entries : Array(Entry), routes : Hash(String, Router::Route), context : Context, extras : Array(Extra) = [] of Extra, taxo : Array(TaxoPage) = [] of TaxoPage) : Nil
        Search::Index.write(context.output_dir, Search::Index.rows(entries, routes, extras, taxo))
      end

      # `posts` entries newest-first (same ordering as
      # `collection_vars`: dated first, most recent first, ties by
      # path), capped at `Feeds::Rss::LIMIT`, with rendered bodies for
      # `content:encoded`.
      private def self.feed_items(entries : Array(Entry), routes : Hash(String, Router::Route)) : Array(Feeds::Rss::Item)
        posts = entries.select do |entry|
          Content::Collection.collection_name(entry.page.relative_path) == Feeds::Rss::COLLECTION
        end
        posts.sort! do |a, b|
          date_a = a.document.date(a.page.mtime)
          date_b = b.document.date(b.page.mtime)
          dated = (date_a.nil? ? 1 : 0) <=> (date_b.nil? ? 1 : 0)
          next dated unless dated == 0
          recent = (date_b.try(&.to_unix) || 0_i64) <=> (date_a.try(&.to_unix) || 0_i64)
          next recent unless recent == 0
          a.page.relative_path <=> b.page.relative_path
        end
        posts.first(Feeds::Rss::LIMIT).map do |entry|
          slug = Router.slugify(File.basename(entry.page.relative_path, ".md"))
          Feeds::Rss::Item.new(
            entry.document.title(slug),
            routes[entry.page.relative_path].url,
            entry.document.date(entry.page.mtime),
            Content::Document.excerpt(entry.document),
            Markdown.render(entry.document.body)
          )
        end
      end

      # Fingerprints `assets/` into the output directory and writes
      # the manifest. Runs before rendering so `| asset_url` and the
      # rewrite pass resolve against it, and before `copy_public` so
      # `public/` wins collisions (with a warning carried on the
      # `Result`).
      def self.process_assets(context : Context) : Assets::Pipeline::Result
        Assets::Pipeline.run(context.root, context.output_dir, context.theme_dir)
      end

      # Copies `public/` as-is, last, merging file-by-file so it wins
      # over generated files (fingerprinted assets, HTML) on collision.
      # When a theme is active, its `public/` copies first so site
      # `public/` files override theme files cleanly.
      def self.copy_public(context : Context) : Nil
        if theme_public = context.theme_public_dir
          copy_tree(theme_public, context.output_dir) if Dir.exists?(theme_public)
        end
        public = context.public_dir
        return unless Dir.exists?(public)
        copy_tree(public, context.output_dir)
      end

      # Recursively merges the *source* tree into *destination*,
      # overwriting files (public wins) and preserving empty dirs.
      private def self.copy_tree(source : String, destination : String) : Nil
        Dir.mkdir_p(destination)
        Dir.each_child(source) do |name|
          from = File.join(source, name)
          to = File.join(destination, name)
          if File.directory?(from) && !File.symlink?(from)
            copy_tree(from, to)
          elsif File.file?(from)
            FileUtils.cp(from, to)
          end
        end
      end

      # Refuses outputs that would delete the site itself: the root, or
      # anything containing the sources (including `/` or `--output .`).
      def self.guard_output!(context : Context) : Nil
        expanded = File.expand_path(context.output_dir)
        watched = {
          "site root" => context.root,
          "content"   => context.content_dir,
          "layouts"   => context.layouts_dir,
          "assets"    => context.assets_dir,
          "public"    => context.public_dir,
        }
        if theme_dir = context.theme_dir
          watched["theme"] = theme_dir
        end
        watched.each do |label, dir|
          target = File.expand_path(dir)
          next unless target == expanded || target.starts_with?(expanded + File::SEPARATOR)
          raise Error.new(String.build do |io|
            io << "✖ Invalid output directory\n\n"
            io << "--output " << context.output.inspect << "\n\n"
            io << "It would delete the " << label << ". Pick a generated directory like `dist/`."
          end)
        end
      end

      # One discovered page plus its parsed frontmatter.
      struct Entry
        getter page : Content::Page
        getter document : Frontmatter::Document

        def initialize(@page : Content::Page, @document : Frontmatter::Document)
        end
      end
    end
  end
end
