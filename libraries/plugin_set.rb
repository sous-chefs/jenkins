# frozen_string_literal: true

module Jenkins
  module PluginSet
    module_function

    def requested(plugins, manifest)
      raise ArgumentError, 'Specify exactly one of plugins or manifest' unless [plugins, manifest].compact.size == 1

      pairs = plugins || File.read(manifest).each_line.filter_map do |line|
        line = line.strip
        next if line.empty? || line.start_with?('#')

        id, version = line.split(':', 2)
        [id, version || :latest]
      end

      raise ArgumentError, 'Expected at least one plugin' if pairs.empty?

      pairs.each_with_object({}) do |(key, version), result|
        id = plugin_id(key)
        raise ArgumentError, "Duplicate plugin #{id}" if result.key?(id)

        result[id] = version.to_s == 'latest' ? :latest : plugin_version(version)
      end
    end

    def plugin_id(id)
      raise ArgumentError, 'Invalid plugin ID' unless id.to_s.match?(/\A[a-zA-Z0-9][a-zA-Z0-9_.-]*\z/)

      id.to_s
    end

    def plugin_version(value)
      raise ArgumentError, 'Invalid plugin version' unless value.is_a?(String) && value.match?(/\A[a-zA-Z0-9][a-zA-Z0-9_.+-]*\z/)

      value
    end
  end
end
