# frozen_string_literal: true

require 'digest'
require 'json'

module Jenkins
  class PluginLock
    def initialize(directory, core_version)
      @directory = directory
      @core_version = PluginSet.plugin_version(core_version)
      comparable(@core_version)
    end

    # Record every archive, including dependencies which the Update Center installed.
    def snapshot
      ids = Dir.children(@directory).grep(/\.(jpi|hpi)\z/).map { |filename| File.basename(filename, '.*') }.sort
      raise ArgumentError, 'No plugins to lock' if ids.empty?

      inspect_archives(ids).first
    end

    def verify(lock)
      raise ArgumentError, 'Expected a non-empty plugin lock' unless lock.is_a?(Hash) && !lock.empty?

      inspect_archives(lock.keys, lock).last
    end

    private

    def inspect_archives(ids, lock = nil)
      records = {}
      paths = {}
      manifests = {}
      ids.each do |id|
        PluginSet.plugin_id(id)
        candidates = %w(jpi hpi).map { |ext| File.join(@directory, "#{id}.#{ext}") }.select { |path| File.file?(path) }
        raise ArgumentError, "Expected exactly one archive for #{id}" unless candidates.size == 1

        paths[id] = candidates.first
        digest = Digest::SHA256.file(paths[id]).hexdigest
        if lock && (!lock[id].is_a?(Hash) || lock[id]['sha256'] != digest)
          raise ArgumentError, "Invalid checksum for #{id}"
        end

        manifest = read_manifest(paths[id])
        raise ArgumentError, "Plugin Short-Name must match #{id}" unless manifest['short-name'] == id

        version = PluginSet.plugin_version(manifest['plugin-version'])
        raise ArgumentError, "Unexpected version for #{id}" if lock && lock[id]['version'] != version

        records[id] = { 'version' => version, 'sha256' => digest }
        manifests[id] = manifest
      end

      manifests.each do |id, manifest|
        minimum = manifest['jenkins-version'] || manifest['hudson-version']
        check_minimum(id, 'Jenkins', @core_version, minimum) if minimum
        manifest.fetch('plugin-dependencies', '').split(',').each do |dependency|
          requirement, *flags = dependency.strip.split(';')
          dep_id, minimum_version = requirement.to_s.split(':', 2)
          PluginSet.plugin_id(dep_id)
          PluginSet.plugin_version(minimum_version)
          next if flags.include?('resolution:=optional') && !records.key?(dep_id)

          check_minimum(id, dep_id, records.dig(dep_id, 'version'), minimum_version)
        end
      end
      [records, paths]
    end

    def read_manifest(path)
      require 'zip'
      Zip::File.open(path) do |archive|
        entry = archive.get_entry('META-INF/MANIFEST.MF')
        # Read the main attributes only. JAR manifests wrap long values onto lines starting with a space.
        data = entry.get_input_stream { |stream| stream.read(1_048_577) }
        raise ArgumentError, "Invalid manifest in #{path}" if data.nil? || data.bytesize > 1_048_576

        data.gsub("\r\n", "\n").split("\n\n", 2).first.gsub("\n ", '').each_line.with_object({}) do |line, fields|
          key, value = line.chomp.split(': ', 2)
          fields[key.downcase] = value if value
        end
      end
    end

    def check_minimum(id, component, installed, required)
      return if installed == required
      return if installed && comparable(installed) >= comparable(required)

      raise ArgumentError, "#{id} requires #{component} >= #{required}, found #{installed || 'none'}"
    end

    # Jenkins incremental releases encode the build number before the SCM revision.
    def comparable(version)
      Gem::Version.new(version.sub(/\.v[\da-fA-F_]+\z/, ''))
    end
  end
end
