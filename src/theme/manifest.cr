require "yaml"

module Plombir
  module Theme
    # Reads an optional `theme.yml` manifest from a theme directory and
    # deep-merges its `config:` defaults with `plombir.yml`'s `theme_config:`,
    # producing flat `theme.*` template variables (ADR-022).
    struct Manifest
      MANIFEST_FILE = "theme.yml"

      getter name : String
      getter version : String
      getter description : String
      getter author : String
      getter license : String
      getter homepage : String
      getter config : Hash(YAML::Any, YAML::Any)

      def initialize(
        @name : String = "",
        @version : String = "",
        @description : String = "",
        @author : String = "",
        @license : String = "",
        @homepage : String = "",
        @config : Hash(YAML::Any, YAML::Any) = {} of YAML::Any => YAML::Any,
      )
      end

      # Loads `<theme_dir>/theme.yml`, or returns an empty manifest using
      # the directory basename when `theme.yml` is absent.
      def self.load(theme_dir : String) : Manifest
        path = File.join(theme_dir, MANIFEST_FILE)
        fallback_name = File.basename(theme_dir)
        return Manifest.new(name: fallback_name) unless File.file?(path)

        parse(File.read(path), path, fallback_name)
      rescue ex : IO::Error
        raise Error.new("✖ Could not read theme manifest\n\n#{path}\n\n#{ex.message}\n\nCheck file permissions on theme.yml.")
      end

      # Parses an already-read `theme.yml` *source*.
      def self.parse(source : String, file : String = MANIFEST_FILE, fallback_name : String = "") : Manifest
        raw = YAML.parse(source)
        return Manifest.new(name: fallback_name) if raw.raw.nil?
        unless hash = raw.as_h?
          raise Error.new("✖ Invalid theme manifest\n\n#{file}\n\ntheme.yml must be a YAML mapping.\n\nExample:\nname: vitepress\nconfig:\n  branding:\n    site_title: My Docs")
        end

        name = optional_string(hash, "name", file) || fallback_name
        version = optional_string(hash, "version", file) || ""
        description = optional_string(hash, "description", file) || ""
        author = optional_string(hash, "author", file) || ""
        license = optional_string(hash, "license", file) || ""
        homepage = optional_string(hash, "homepage", file) || ""
        config = parse_config_mapping(hash, file)

        Manifest.new(name, version, description, author, license, homepage, config)
      rescue ex : YAML::ParseException
        raise Error.new("✖ Invalid theme manifest\n\n#{file}\n\n#{ex.message}\n\nFix the YAML syntax in theme.yml and rebuild.")
      end

      # Deep-merges *override* over *base*. Nested YAML mappings merge
      # recursively so a site can override one leaf key while inheriting
      # sibling defaults; scalars, booleans, lists, and `nil` replace.
      def self.deep_merge(
        base : Hash(YAML::Any, YAML::Any),
        override : Hash(YAML::Any, YAML::Any),
      ) : Hash(YAML::Any, YAML::Any)
        merged = base.dup
        override.each do |key, value|
          if (base_val = merged[key]?) && (base_map = base_val.as_h?) && (override_map = value.as_h?)
            merged[key] = YAML::Any.new(deep_merge(base_map, override_map))
          else
            merged[key] = value
          end
        end
        merged
      end

      # Loads `<theme_dir>/theme.yml` defaults (if *theme_dir* is set),
      # deep-merges *user_config* (`plombir.yml` `theme_config:`), and
      # flattens the result into `theme.*` template variables.
      def self.load_vars(
        theme_dir : String?,
        user_config : Hash(YAML::Any, YAML::Any),
        config_file : String = "plombir.yml",
      ) : Hash(String, Content::Data::Value)
        base = theme_dir ? load(theme_dir).config : {} of YAML::Any => YAML::Any
        merged = deep_merge(base, user_config)
        return {} of String => Content::Data::Value if merged.empty?

        source_label = theme_dir && user_config.empty? ? File.join(theme_dir, MANIFEST_FILE) : config_file
        Content::Data.flatten_yaml_mapping(merged, "theme", source_label)
      rescue ex : Content::Data::Error
        raise Error.new(ex.message.to_s.sub("✖ Invalid data file", "✖ Invalid theme configuration"))
      end

      private def self.optional_string(hash : Hash(YAML::Any, YAML::Any), key : String, file : String) : String?
        raw = hash[YAML::Any.new(key)]?
        return nil if raw.nil? || raw.raw.nil?
        raw.as_s? || raw.as_i?.try(&.to_s) || raw.as_f?.try(&.to_s) || raise Error.new("✖ Invalid theme manifest\n\n#{file}\n\n`#{key}` must be a string.")
      end

      private def self.parse_config_mapping(hash : Hash(YAML::Any, YAML::Any), file : String) : Hash(YAML::Any, YAML::Any)
        raw = hash[YAML::Any.new("config")]?
        return {} of YAML::Any => YAML::Any if raw.nil? || raw.raw.nil?
        raw.as_h? || raise Error.new("✖ Invalid theme manifest\n\n#{file}\n\n`config` must be a YAML mapping of default theme settings.")
      end
    end
  end
end
