# Plombir::Assets::Pipeline fingerprints `assets/` into the output
# directory (roadmap Phase 5, item 1, extended in ADR-020).
#
# `assets/style.css` is copied to `dist/assets/style.<hash8>.css` and
# recorded in `dist/.plombir/manifest.json` as
# `{"style.css": "assets/style.<hash8>.css"}`. Non-CSS files are
# fingerprinted first so CSS `url(/assets/...)` references resolve to
# fingerprinted URLs before the CSS itself is hashed and emitted.
# `public/` is copied *after* this stage by `Build::Pipeline`, so
# `public/` wins on collision (with a warning).
require "file_utils"

module Plombir
  module Assets
    # Fingerprinted-asset emission (non-CSS assets first, then CSS with
    # `url(/assets/...)` rewriting against the manifest).
    #
    # ```
    # result = Plombir::Assets::Pipeline.run("/sites/blog", "/sites/blog/dist")
    # result.files # => {"style.css" => "assets/style.a1b2c3d4.css"}
    # ```
    module Pipeline
      # Outcome of one run: fingerprinted files (source-relative under
      # `assets/` → output-relative under `dist/`) plus non-fatal
      # warnings (e.g. a `public/` file shadowing a generated asset).
      struct Result
        getter files : Hash(String, String)
        getter warnings : Array(String)

        def initialize(@files : Hash(String, String) = {} of String => String, @warnings : Array(String) = [] of String)
        end
      end

      # Fingerprints every file under `<theme_dir>/assets/` (when set)
      # layered beneath `<root>/assets/` into `<output_dir>/assets/` and
      # writes the manifest. Site files replace theme files with the same
      # relative path. Missing `assets/` directories are fine (empty
      # result, no manifest). Dotfiles (`.gitkeep`) are skipped.
      def self.run(root : String, output_dir : String, theme_dir : String? = nil) : Result
        layered = {} of String => String
        if theme_dir
          collect_assets(File.join(theme_dir, "assets"), layered)
        end
        collect_assets(File.join(root, "assets"), layered)
        return Result.new if layered.empty?

        discovered = layered.keys.sort.map { |relative| {layered[relative], relative} }
        non_css, css_files = discovered.partition { |(_, rel)| !rel.downcase.ends_with?(".css") }

        files = {} of String => String
        warnings = [] of String
        public_roots = [File.join(root, "public")]
        public_roots << File.join(theme_dir, "public") if theme_dir

        non_css.each do |(path, relative)|
          stamped = Fingerprint.stamped(relative, Fingerprint.hash_file(path))
          destination = File.join(output_dir, "assets", stamped)
          Dir.mkdir_p(File.dirname(destination))
          FileUtils.cp(path, destination)
          record_asset(public_roots, relative, stamped, files, warnings)
        end

        css_files.each do |(path, relative)|
          rewritten = Rewrite.rewrite_css(File.read(path), files)
          stamped = Fingerprint.stamped(relative, Fingerprint.hash8(rewritten))
          destination = File.join(output_dir, "assets", stamped)
          Dir.mkdir_p(File.dirname(destination))
          File.write(destination, rewritten)
          record_asset(public_roots, relative, stamped, files, warnings)
        end

        Manifest.write(output_dir, files) unless files.empty?
        Result.new(files, warnings)
      end

      private def self.collect_assets(source : String, target : Hash(String, String)) : Nil
        return unless Dir.exists?(source)
        Dir.glob(File.join(source, "**", "*")).sort.each do |path|
          next unless File.file?(path)
          relative = Path[path].relative_to(source).to_s
          next if File.basename(relative).starts_with?(".")
          target[relative] = path
        end
      end

      private def self.record_asset(
        public_roots : Array(String),
        relative : String,
        stamped : String,
        files : Hash(String, String),
        warnings : Array(String),
      ) : Nil
        files[relative] = File.join("assets", stamped)
        if public_roots.any? { |pub| File.exists?(File.join(pub, "assets", stamped)) }
          warnings << "public/assets/#{stamped} shadows the fingerprinted asset #{relative.inspect} — public/ wins. Rename one of them."
        end
      end
    end
  end
end
