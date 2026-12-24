# frozen_string_literal: true

unified_mode true
provides :jenkins_plugin_set

property :plugins, Hash
property :manifest, String, regex: %r{\A/}
property :lockfile, String, regex: %r{\A/}, required: %i(lock validate)
property :offline_dir, String, regex: %r{\A/}
property :core_version, String, required: %i(lock validate)

action :install do
  if new_resource.lockfile || new_resource.offline_dir || new_resource.core_version
    install_offline
  else
    Jenkins::PluginSet.requested(new_resource.plugins, new_resource.manifest).each do |id, requested_version|
      jenkins_plugin id do
        version requested_version
      end
    end
  end
end

action :lock do
  records = plugin_lock.snapshot
  file new_resource.lockfile do
    content JSON.pretty_generate(records) + "\n"
    owner 'root'
    group 'root'
    mode '0644'
    atomic_update true
  end
end

action :validate do
  plugin_lock.verify(JSON.parse(::File.read(new_resource.lockfile)))
end

action_class do
  include Jenkins::Helper

  def plugin_lock
    if new_resource.plugins || new_resource.manifest
      raise ArgumentError, 'Do not combine plugins or manifest with a plugin lock'
    end

    directory = new_resource.offline_dir || ::File.join(controller_home, 'plugins')
    Jenkins::PluginLock.new(directory, new_resource.core_version)
  end

  def install_offline
    require 'cgi'
    unless new_resource.offline_dir && new_resource.lockfile && new_resource.core_version
      raise ArgumentError, 'Offline installation requires offline_dir, lockfile and core_version'
    end

    lock = JSON.parse(::File.read(new_resource.lockfile))
    sources = plugin_lock.verify(lock)
    target = ::File.join(controller_home, 'plugins')
    destinations = sources.keys.to_h do |id|
      current = %w(jpi hpi).map { |ext| ::File.join(target, "#{id}.#{ext}") }.select { |path| ::File.exist?(path) }
      raise ArgumentError, "Ambiguous installed archives for #{id}" if current.size > 1

      [id, current.first || ::File.join(target, "#{id}.jpi")]
    end

    plugin_owner = controller_user
    plugin_group = controller_group
    directory target do
      owner plugin_owner
      group plugin_group
      mode '0755'
      not_if { ::File.directory?(target) }
    end

    sources.each do |id, path|
      remote_file destinations.fetch(id) do
        source "file://#{CGI.escape(path).gsub('%2F', '/').gsub('+', '%20')}"
        checksum lock.fetch(id).fetch('sha256')
        owner plugin_owner
        group plugin_group
        mode '0644'
        atomic_update true
        backup false
      end
    end
  end
end
