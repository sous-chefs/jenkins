# frozen_string_literal: true

unified_mode true

provides :jenkins_inbound_agent

path_pattern = %r{\A(?:/(?!\.{1,2}(?:/|\z))[a-zA-Z0-9_.+-]+)+\z}
account_pattern = /\A(?!root\z)[a-z_][a-z0-9_-]*\z/
property :agent_name, String, name_property: true, regex: /\A[a-zA-Z0-9][a-zA-Z0-9_.-]*\z/
property :controller_url, String, required: [:create],
                                  regex: %r{\A(?:https://[a-zA-Z0-9.-]+|http://(?:localhost|127\.0\.0\.1))(?::\d+)?(?:/[a-zA-Z0-9._~/-]*)?\z}
property :secret_file, String, required: [:create], regex: path_pattern
property :agent_jar, String, default: '/opt/jenkins/agent.jar', regex: path_pattern
property :java_path, String, default: '/usr/bin/java', regex: path_pattern
property :work_dir, String, default: lazy { "/var/lib/jenkins-agent/#{agent_name}" }, regex: path_pattern
property :user, String, default: 'jenkins', regex: account_pattern
property :group, String, default: 'jenkins', regex: account_pattern
property :web_socket, [true, false], default: false

action :create do
  directory new_resource.work_dir do
    owner new_resource.user
    group new_resource.group
    mode '0750'
    recursive true
  end

  args = [new_resource.java_path, '-jar', new_resource.agent_jar, '-url', new_resource.controller_url,
          '-name', new_resource.agent_name, '-secret', "@#{new_resource.secret_file}", '-workDir', new_resource.work_dir]
  args << '-webSocket' if new_resource.web_socket

  systemd_unit unit_name do
    content <<~UNIT
      [Unit]
      Description=Jenkins inbound agent #{new_resource.agent_name}
      Wants=network-online.target
      After=network-online.target

      [Service]
      User=#{new_resource.user}
      Group=#{new_resource.group}
      WorkingDirectory=#{new_resource.work_dir}
      ExecStart=#{args.join(' ')}
      Restart=on-failure
      RestartSec=10

      [Install]
      WantedBy=multi-user.target
    UNIT
    action :create
  end
end

%i(enable start stop disable restart).each do |operation|
  action operation do
    systemd_unit unit_name do
      action operation
    end
  end
end

action :delete do
  path = "/etc/systemd/system/#{unit_name}"
  systemd_unit unit_name do
    action [:stop, :disable, :delete]
    only_if { ::File.exist?(path) }
  end
end

action_class do
  def unit_name
    "jenkins-agent-#{new_resource.agent_name}.service"
  end
end
