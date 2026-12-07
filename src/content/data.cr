# Plombir::Content::Data loads `_data/` files into template vars.
#
# `_data/<name>.{yml,yaml,json}` becomes `data.<name>.*` plus a
# `site.data.<name>.*` alias (see ADR-009, ADR-014, ADR-021). Mappings
# flatten with dots (`author.name`), sequences bind whole for loops
# (scalars, flat/nested-object maps, or grouped rows containing string
# lists or nested flat-map lists), and scalars stringify. The directory
# is optional; absent means no vars and byte-identical builds.
#
# ```
# Data.load("/sites/blog") # => {"data.nav.links" => [...], ...}
# ```
module Plombir
  module Content
    module Data
      # Template-ready values (same members as the engine's `Value`,
      # spelled locally so `content/` never imports the renderer).
      alias LeafRow = Hash(String, String)
      alias GroupValue = String | Array(String) | Array(LeafRow)
      alias GroupRow = Hash(String, GroupValue)
      alias Value = String | Array(String) | Array(LeafRow) | Array(GroupRow) | Bool | Nil

      # Raised when a data file cannot be parsed or holds shapes the
      # engine cannot render (e.g. deeply nested arrays).
      class Error < Exception
        getter file : String

        def initialize(@file : String, message : String)
          super(message)
        end
      end

      # Loads every `_data/*.{yml,yaml,json}` file under *root*.
      # Files sort by path; basename collisions (`nav.yml` +
      # `nav.json`) raise. Subdirectories and other extensions are
      # ignored.
      def self.load(root : String) : Hash(String, Value)
        vars = {} of String => Value
        dir = File.join(root, "_data")
        return vars unless Dir.exists?(dir)

        seen = Set(String).new
        files = Dir.glob(File.join(dir, "*.{yml,yaml,json}")).sort
        files.each do |path|
          next unless File.file?(path)
          base = File.basename(path).sub(/\.(yml|yaml|json)\z/, "")
          if seen.includes?(base)
            raise Error.new(path, collision_message(path, base))
          end
          seen << base
          begin
            if path.ends_with?(".json")
              flatten_json(JSON.parse(File.read(path)), "data.#{base}", path, vars)
            else
              flatten_yaml(YAML.parse(File.read(path)), "data.#{base}", path, vars)
            end
          rescue ex : YAML::ParseException | JSON::ParseException
            raise Error.new(path, parse_message(path, ex.message))
          end
        end
        vars
      end

      # Flattens an already-parsed YAML *mapping* under *prefix* (e.g.
      # `"theme"`), without adding `site.` aliases. Shared by
      # `Theme::Manifest` so `_data/` and `theme.*` expose identical
      # template value shapes and diagnostics.
      def self.flatten_yaml_mapping(mapping : Hash(YAML::Any, YAML::Any), prefix : String, file : String) : Hash(String, Value)
        vars = {} of String => Value
        mapping.each do |raw_key, child|
          label = raw_key.as_s? || raw_key.to_s
          flatten_yaml(child, "#{prefix}.#{label}", file, vars, alias_site: false)
        end
        vars
      end

      # Binds *value* and (when *alias_site* is true) its `site.` alias into *vars*.
      private def self.bind(key : String, value : Value, vars : Hash(String, Value), alias_site : Bool = true) : Nil
        vars[key] = value
        vars["site." + key] = value if alias_site
      end

      # Flattens one YAML node at *key*.
      private def self.flatten_yaml(node : YAML::Any, key : String, file : String, vars : Hash(String, Value), alias_site : Bool = true) : Nil
        raw = node.raw
        case raw
        when Nil
          bind(key, nil, vars, alias_site)
        when String
          bind(key, raw, vars, alias_site)
        when Bool
          bind(key, raw, vars, alias_site)
        when Int, Float
          bind(key, raw.to_s, vars, alias_site)
        when Array
          bind(key, yaml_array(node.as_a, key, file), vars, alias_site)
        when Hash
          mapping = node.as_h
          return if mapping.empty?
          mapping.each do |raw_key, child|
            label = raw_key.as_s? || raw_key.to_s
            flatten_yaml(child, "#{key}.#{label}", file, vars, alias_site)
          end
        else
          raise Error.new(file, shape_message(file, key))
        end
      end

      # Converts a YAML sequence at *key* (scalars → strings, flat/dotted
      # maps → stringified rows, rich maps with string lists or nested
      # flat-map lists → `Array(GroupRow)`).
      private def self.yaml_array(list : Array(YAML::Any), key : String, file : String) : Value
        return [] of String if list.empty?
        if list.all? { |entry| scalar_yaml?(entry) }
          return list.map { |entry| scalar_yaml_string(entry) }
        end
        if list.all? { |entry| flat_map_yaml?(entry) }
          return list.map { |entry| build_leaf_yaml(entry.as_h) }
        end
        if list.all? { |entry| group_map_yaml?(entry) }
          return list.map { |entry| build_group_yaml(entry.as_h) }
        end
        raise Error.new(file, shape_message(file, key))
      end

      private def self.build_leaf_yaml(mapping : Hash(YAML::Any, YAML::Any)) : LeafRow
        row = LeafRow.new
        flatten_leaf_yaml(mapping, "", row)
        row
      end

      private def self.flatten_leaf_yaml(mapping : Hash(YAML::Any, YAML::Any), prefix : String, target : LeafRow) : Nil
        mapping.each do |k, v|
          name = k.as_s? || k.to_s
          full = prefix.empty? ? name : "#{prefix}.#{name}"
          if sub = v.as_h?
            flatten_leaf_yaml(sub, full, target)
          else
            target[full] = scalar_yaml_string(v)
          end
        end
      end

      private def self.build_group_yaml(mapping : Hash(YAML::Any, YAML::Any)) : GroupRow
        row = GroupRow.new
        mapping.each do |k, v|
          name = k.as_s? || k.to_s
          if sub_list = v.as_a?
            if sub_list.empty? || sub_list.all? { |item| scalar_yaml?(item) }
              row[name] = sub_list.map { |item| scalar_yaml_string(item) }
            else
              row[name] = sub_list.map { |item| build_leaf_yaml(item.as_h) }
            end
          elsif sub_map = v.as_h?
            flat = LeafRow.new
            flatten_leaf_yaml(sub_map, name, flat)
            flat.each { |fk, fv| row[fk] = fv }
          else
            row[name] = scalar_yaml_string(v)
          end
        end
        row
      end

      private def self.scalar_yaml?(node : YAML::Any) : Bool
        case node.raw
        when String, Bool, Int, Float, Nil then true
        else                                    false
        end
      end

      private def self.scalar_yaml_string(node : YAML::Any) : String
        raw = node.raw
        case raw
        when Nil    then ""
        when Bool   then raw ? "true" : "false"
        when String then raw
        else             raw.to_s
        end
      end

      private def self.flat_map_yaml?(node : YAML::Any) : Bool
        mapping = node.as_h?
        return false if mapping.nil?
        mapping.values.all? { |child| scalar_yaml?(child) || flat_map_yaml?(child) }
      end

      private def self.group_map_yaml?(node : YAML::Any) : Bool
        mapping = node.as_h?
        return false if mapping.nil?
        mapping.values.all? do |child|
          scalar_yaml?(child) ||
            flat_map_yaml?(child) ||
            (child.as_a?.try { |items| items.all? { |item| scalar_yaml?(item) } || items.all? { |item| flat_map_yaml?(item) } } || false)
        end
      end

      # Flattens one JSON node at *key*.
      private def self.flatten_json(node : JSON::Any, key : String, file : String, vars : Hash(String, Value)) : Nil
        raw = node.raw
        case raw
        when Nil
          bind(key, nil, vars)
        when String
          bind(key, raw, vars)
        when Bool
          bind(key, raw, vars)
        when Int, Float
          bind(key, raw.to_s, vars)
        when Array
          bind(key, json_array(node.as_a, key, file), vars)
        when Hash
          mapping = node.as_h
          return if mapping.empty?
          mapping.each do |child_key, child|
            flatten_json(child, "#{key}.#{child_key}", file, vars)
          end
        else
          raise Error.new(file, shape_message(file, key))
        end
      end

      private def self.json_array(list : Array(JSON::Any), key : String, file : String) : Value
        return [] of String if list.empty?
        if list.all? { |entry| scalar_json?(entry) }
          return list.map { |entry| scalar_json_string(entry) }
        end
        if list.all? { |entry| flat_map_json?(entry) }
          return list.map { |entry| build_leaf_json(entry.as_h) }
        end
        if list.all? { |entry| group_map_json?(entry) }
          return list.map { |entry| build_group_json(entry.as_h) }
        end
        raise Error.new(file, shape_message(file, key))
      end

      private def self.build_leaf_json(mapping : Hash(String, JSON::Any)) : LeafRow
        row = LeafRow.new
        flatten_leaf_json(mapping, "", row)
        row
      end

      private def self.flatten_leaf_json(mapping : Hash(String, JSON::Any), prefix : String, target : LeafRow) : Nil
        mapping.each do |k, v|
          full = prefix.empty? ? k : "#{prefix}.#{k}"
          if sub = v.as_h?
            flatten_leaf_json(sub, full, target)
          else
            target[full] = scalar_json_string(v)
          end
        end
      end

      private def self.build_group_json(mapping : Hash(String, JSON::Any)) : GroupRow
        row = GroupRow.new
        mapping.each do |k, v|
          if sub_list = v.as_a?
            if sub_list.empty? || sub_list.all? { |item| scalar_json?(item) }
              row[k] = sub_list.map { |item| scalar_json_string(item) }
            else
              row[k] = sub_list.map { |item| build_leaf_json(item.as_h) }
            end
          elsif sub_map = v.as_h?
            flat = LeafRow.new
            flatten_leaf_json(sub_map, k, flat)
            flat.each { |fk, fv| row[fk] = fv }
          else
            row[k] = scalar_json_string(v)
          end
        end
        row
      end

      private def self.scalar_json?(node : JSON::Any) : Bool
        case node.raw
        when String, Bool, Int, Float, Nil then true
        else                                    false
        end
      end

      private def self.scalar_json_string(node : JSON::Any) : String
        raw = node.raw
        case raw
        when Nil    then ""
        when Bool   then raw ? "true" : "false"
        when String then raw
        else             raw.to_s
        end
      end

      private def self.flat_map_json?(node : JSON::Any) : Bool
        mapping = node.as_h?
        return false if mapping.nil?
        mapping.values.all? { |child| scalar_json?(child) || flat_map_json?(child) }
      end

      private def self.group_map_json?(node : JSON::Any) : Bool
        mapping = node.as_h?
        return false if mapping.nil?
        mapping.values.all? do |child|
          scalar_json?(child) ||
            flat_map_json?(child) ||
            (child.as_a?.try { |items| items.all? { |item| scalar_json?(item) } || items.all? { |item| flat_map_json?(item) } } || false)
        end
      end

      private def self.shape_message(file : String, key : String) : String
        String.build do |io|
          io << "✖ Invalid data file\n\n"
          io << file << "\n\n"
          io << "Key: " << key << "\n\n"
          io << "Expected a string, bool, number, list of values, or list of maps with scalar, nested-object, string-list, or flat-map-list values.\n\n"
          io << "Example:\nnav:\n  - name: Home\n    url: /\n"
        end
      end

      private def self.parse_message(file : String, detail : String?) : String
        String.build do |io|
          io << "✖ Invalid data file\n\n"
          io << file << "\n\n"
          io << detail << "\n\n" if detail
          io << "Expected valid YAML or JSON.\n\n"
          io << "Example:\nname: Home\nurl: /\n"
        end
      end

      private def self.collision_message(file : String, base : String) : String
        String.build do |io|
          io << "✖ Invalid data file\n\n"
          io << file << "\n\n"
          io << "Two data files share the `#{base}` name.\n\n"
          io << "Keep one `_data/#{base}.yml` (or `.json`) and remove the other."
        end
      end
    end
  end
end
