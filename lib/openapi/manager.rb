# typed: true
# frozen_string_literal: true

require_relative 'manager/version'
require 'yaml'
require 'json'
require 'erb'

module OpenAPI
  # Main module of the `openapi-manager` gem
  module Manager
    class Error < StandardError; end

    OVERRIDE_KEY = '$$override'

    class << self
      #: (String) -> void
      def create_load(config_path)
        create(
          parse_yaml(
            parse_erb(
              load_file(config_path),
            ),
            symbolize: true,
          ),
        )
      end

      #: (Hash[Symbol, untyped]) -> void
      def create(config)
        config[:output].each do |output_config|
          outpath = output_config[:path]

          if (locales = output_config[:locale])
            locales.each do |locale|
              i = I18n #: untyped
              i.locale = locale

              content = merge_fragments(output_config[:merge])
              write_file_with_locale(outpath, content, locale: locale)
            end
          else
            content = merge_fragments(output_config[:merge])
            write_file(outpath, content)
          end
        end
      end

      #: (String) -> untyped
      def parse_file(path)
        content = load_file(path) #: untyped

        current_name = path
        while true
          extension = File.extname(current_name)
          current_name = current_name.delete_suffix(extension)

          case extension
          when '.erb'
            content = parse_erb(content)
          when '.rb'
            content = parse_ruby(content, path)
          when '.yml', '.yaml'
            content = parse_yaml(content)
          when '.json'
            content = parse_json(content)
          else
            break
          end
        end

        content
      end

      private

      #: (String, locale: String) -> String
      def path_with_locale(path, locale:)
        extension = File.extname(path)
        path = path.delete_suffix(extension)

        "#{path}.#{locale}#{extension}"
      end

      #: (String, untyped, locale: String) -> void
      def write_file_with_locale(path, content, locale:)
        write_file(
          path_with_locale(path, locale: locale),
          content,
        )
      end

      #: (String, untyped) -> void
      def write_file(path, content)
        extension = File.extname(path)
        case extension
        when '.yml', '.yaml'
          File.write(path, YAML.dump(content))
        when '.json'
          File.write(path, JSON.dump(content))
        when '.rb'
          File.write(path, content.inspect)
        else
          raise "unknown out extension: `#{extension}` for `#{path}`"
        end
      end

      #: (Array[String]) -> String
      def merge_fragments(fragment_paths)
        content = nil #: untyped
        fragment_paths.each do |fragment_path|
          fragment = parse_file(fragment_path)
          content = merge(content, fragment)
        end

        content
      end

      #: (String, String) -> untyped
      def parse_ruby(content, path)
        stringify(
          Kernel.instance_eval(content, path, 1),
        )
      end

      #: (untyped) -> untyped
      def stringify(obj)
        case obj
        when Hash  then obj.to_h { |k, v| [stringify(k), stringify(v)] }
        when Array then obj.map { stringify(it) }
        when Set then obj.to_set { stringify(it) }
        when Symbol then obj.to_s
        else obj
        end
      end

      #: (String, ?symbolize: bool) -> untyped
      def parse_json(content, symbolize: false)
        JSON.parse(content, symbolize_names: symbolize)
      end

      #: (String, ?symbolize: bool) -> untyped
      def parse_yaml(content, symbolize: false)
        YAML.load(content, symbolize_names: symbolize)
      end

      #: (String) -> String
      def parse_erb(content)
        ERB.new(content).result
      end

      #: (String) -> String
      def load_file(path)
        File.read(path)
      end

      #: (Object, Object) -> Object
      def merge(base, other)
        return other if base.nil?

        if (override_value = extract_override_value(other))
          return override_value
        end

        case base
        when Hash
          merge_hash(base, other)
        when Array
          merge_array(base, other)
        when String
          merge_string(base, other)
        else
          other
        end
      end

      #: (Hash[String, untyped], Object) -> Object
      def merge_hash(base, other)
        case other
        when Hash
          result = base.dup
          other.each do |key, val|
            result[key] = merge(result[key], val)
          end
          result
        else
          other
        end
      end

      #: (Array[untyped], Object) -> Object
      def merge_array(base, other)
        case other
        when Array
          base + other
        else
          other
        end
      end

      #: (String, Object) -> Object
      def merge_string(base, other)
        case other
        when String
          "#{base}\n\n#{other}"
        else
          other
        end
      end

      #: (Object) -> Object
      def extract_override_value(val)
        case val
        when Hash
          val[OVERRIDE_KEY] if val.length == 1 && val.key?(OVERRIDE_KEY)
        end
      end

    end
  end
end
