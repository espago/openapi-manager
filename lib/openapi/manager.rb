# typed: true
# frozen_string_literal: true

require_relative 'manager/version'

module OpenAPI
  module Manager
    class Error < StandardError; end

    OVERRIDE_KEY = '$$override'

    class << self
      #: (Hash[Symbol, untyped]) -> void
      def create(config)
        config[:output].each do |output_config|
          content = nil #: Object
          outpath = output_config[:path]
          output_config[:merge].each do |merge_entry_path|
            merge_entry = YAML.load_file(merge_entry_path)
            content = merge(content, merge_entry)
          end

          File.write(outpath, YAML.dump(content))
        end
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
