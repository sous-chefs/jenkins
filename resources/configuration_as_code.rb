require 'yaml'

unified_mode true
provides :jenkins_configuration_as_code

property :content, String, sensitive: true
property :reload_on_change, [true, false], default: false

action :create do
  validate_document!
  config_owner = controller_user
  config_group = controller_group
  config = file configuration_path do
    content new_resource.content
    owner config_owner
    group config_group
    mode '0600'
    sensitive true
    backup false
    atomic_update true
  end

  reload_configuration if new_resource.reload_on_change && config.updated_by_last_action?
end

action :reload do
  reload_configuration
end

action :delete do
  file configuration_path do
    sensitive true
    backup false
    action :delete
  end
end

action_class do
  include Jenkins::Helper

  def configuration_path
    ::File.join(controller_home, 'jenkins.yaml')
  end

  def validate_document!
    document = YAML.safe_load(new_resource.content.to_s, aliases: true)
    raise ArgumentError, 'Jenkins configuration must be a non-empty YAML mapping' unless document.is_a?(Hash) && !document.empty?
  rescue Psych::Exception
    raise ArgumentError, 'Invalid Jenkins configuration YAML', cause: nil
  end

  def reload_configuration
    converge_by('Reload Jenkins Configuration as Code') do
      authenticated_executor.groovy!('io.jenkins.plugins.casc.ConfigurationAsCode.get().configure()')
    end
  end
end
