unified_mode true
provides :jenkins_config_backup

property :backup_path, String, name_property: true, regex: %r{\A/}

action :create do
  copy_config(config_path, new_resource.backup_path, 'root', 'root')
end

action :restore do
  copy_config(new_resource.backup_path, config_path, controller_user, controller_group)
end

action_class do
  include Jenkins::Helper

  def config_path
    ::File.join(controller_home, 'config.xml')
  end

  def copy_config(source, destination, target_owner, target_group)
    xml = Jenkins::ControllerConfig.read(source, destination)

    file destination do
      content xml
      owner target_owner
      group target_group
      mode '0600'
      atomic_update true
      sensitive true
      backup false
    end
  end
end
